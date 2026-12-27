// LSpoof+ v2.0 — Core Location hooks with active manager delivery, one-shot
// requests, error suppression, heading callbacks and natural wander patterns.
#import "LocationSpoofer.h"
#import "PersistenceManager.h"
#import "RouteSimulator.h"
#import "LSHooking.h"
#import "LSQuickSlots.h"
#import "LSRouteRecorder.h"
#import "LSCrashGuard.h"
#import "BookmarksManager.h"

#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>
#import <os/lock.h>
#import <math.h>

static _Thread_local BOOL ls_internalCreate = NO;
static _Thread_local int ls_delegateHookDepth = 0;
static _Thread_local int ls_deliveryDepth = 0;
static NSString * const kLSLocationComponent = @"location-hooks";
static BOOL ls_hooksBypassed = NO;
static NSMutableSet<NSString *> *ls_swizzledDelegateClasses = nil;
static NSMutableSet *ls_observedDelegateClasses = nil;
static NSHashTable<CLLocationManager *> *ls_activeManagers = nil;
static dispatch_once_t ls_delegateTablesOnceToken;
static dispatch_once_t ls_hookSelectorsOnceToken;
static os_log_t ls_log = NULL;

static SEL ls_hookDidUpdateLocationsSEL = NULL;
static SEL ls_hookDidUpdateToLocationSEL = NULL;
static SEL ls_hookDidFailWithErrorSEL = NULL;
static SEL ls_hookDidUpdateHeadingSEL = NULL;

static void LSHookDidUpdateLocations(id self, SEL _cmd, CLLocationManager *manager, NSArray<CLLocation *> *locations);
static void LSHookDidUpdateToLocation(id self, SEL _cmd, CLLocationManager *manager, CLLocation *newLocation, CLLocation *oldLocation);
static void LSHookDidFailWithError(id self, SEL _cmd, CLLocationManager *manager, NSError *error);
static void LSHookDidUpdateHeading(id self, SEL _cmd, CLLocationManager *manager, CLHeading *newHeading);
static BOOL LSHooksBypassed(void);
static BOOL LSShouldSpoof(void);
static void LSDeliverSpoofToManager(CLLocationManager *manager);
static void LSStartActiveBroadcast(NSTimeInterval interval);
static NSTimer *ls_activeBroadcastTimer = nil;
static NSTimeInterval ls_activeBroadcastInterval = 0.0;

static os_unfair_lock ls_stateLock = OS_UNFAIR_LOCK_INIT;
static CLLocation *ls_lastRealLocation = nil;
static NSDate *ls_lastRealDelivery = nil;
static NSDate *ls_lastAutoReturnNotice = nil;
static NSDate *ls_lastDiagnosticSample = nil;
static CLLocationDirection ls_headingOverride = -1.0;
static struct {
    BOOL active;
    CLLocationCoordinate2D coordinate;
    CLLocationDirection heading;
    CLLocationSpeed speed;
    NSTimeInterval updatedAt;
} ls_steering;

typedef struct {
    double north;
    double east;
} LSDriftOffset;

typedef struct {
    LSDriftOffset from;
    LSDriftOffset to;
    NSTimeInterval start;
    NSTimeInterval duration;
    double ease;
} LSDriftLeg;

static os_unfair_lock ls_driftLock = OS_UNFAIR_LOCK_INIT;
static struct {
    BOOL valid;
    CLLocationCoordinate2D base;
    double radius;
    LSDriftLeg leg;
} ls_drift;

static double LSUniform(void) {
    return (double)arc4random() / 4294967296.0;
}

static LSDriftOffset LSClampOffset(LSDriftOffset offset, double limit) {
    double length = hypot(offset.north, offset.east);
    if (length <= limit || length <= 0.0) return offset;
    return (LSDriftOffset){offset.north * limit / length, offset.east * limit / length};
}

static void LSStartDriftLeg(LSDriftLeg *leg, LSDriftOffset from, LSDriftOffset to,
                            NSTimeInterval start, NSTimeInterval duration) {
    leg->from = from;
    leg->to = to;
    leg->start = start;
    leg->duration = duration;
    leg->ease = 1.2 + 1.6 * LSUniform();
}

static LSDriftOffset LSWanderTarget(LSDriftOffset from, double radius) {
    LSDriftOffset target;
    if (LSUniform() < 0.65) {
        double step = radius * (0.12 + 0.48 * LSUniform());
        double angle = LSUniform() * 2.0 * M_PI;
        target = (LSDriftOffset){from.north + step * cos(angle), from.east + step * sin(angle)};
    } else {
        target = (LSDriftOffset){(2.0 * LSUniform() - 1.0) * radius, (2.0 * LSUniform() - 1.0) * radius};
    }
    return LSClampOffset(target, radius);
}

static LSDriftOffset LSLegOffset(const LSDriftLeg *leg, NSTimeInterval now) {
    double t = fmax(0.0, fmin(1.0, (now - leg->start) / leg->duration));
    double a = pow(t, leg->ease), b = pow(1.0 - t, leg->ease);
    double eased = (a + b > 0.0) ? a / (a + b) : t;
    return (LSDriftOffset){leg->from.north + (leg->to.north - leg->from.north) * eased,
                           leg->from.east + (leg->to.east - leg->from.east) * eased};
}

static LSDriftOffset LSCurrentDriftOffset(CLLocationCoordinate2D base, double radius) {
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    os_unfair_lock_lock(&ls_driftLock);
    if (!ls_drift.valid || ls_drift.radius != radius ||
        fabs(ls_drift.base.latitude - base.latitude) > 1e-9 ||
        fabs(ls_drift.base.longitude - base.longitude) > 1e-9) {
        ls_drift.valid = YES;
        ls_drift.base = base;
        ls_drift.radius = radius;
        LSDriftOffset first = LSWanderTarget((LSDriftOffset){0, 0}, radius);
        LSStartDriftLeg(&ls_drift.leg, first, LSWanderTarget(first, radius), now, 3.0 + 8.0 * LSUniform());
    }
    if (now - ls_drift.leg.start > ls_drift.leg.duration + 30.0) {
        LSStartDriftLeg(&ls_drift.leg, ls_drift.leg.to, LSWanderTarget(ls_drift.leg.to, radius),
                        now, 3.0 + 8.0 * LSUniform());
    }
    while (now - ls_drift.leg.start >= ls_drift.leg.duration) {
        LSDriftLeg *leg = &ls_drift.leg;
        LSStartDriftLeg(leg, leg->to, LSWanderTarget(leg->to, radius),
                        leg->start + leg->duration, 3.0 + 8.0 * LSUniform());
    }
    LSDriftOffset result = LSLegOffset(&ls_drift.leg, now);
    os_unfair_lock_unlock(&ls_driftLock);
    return LSClampOffset(result, radius);
}

static CLLocationCoordinate2D LSApplyFluctuation(CLLocationCoordinate2D coordinate, double radiusMeters,
                                                 CLLocationDirection *outCourseDelta) {
    if (outCourseDelta) *outCourseDelta = 0.0;
    if (!isfinite(radiusMeters) || radiusMeters <= 0.0) return coordinate;
    LSWanderPattern pattern = [LSQuickSlots shared].wanderPattern;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    LSDriftOffset offset = {0.0, 0.0};
    if (pattern == LSWanderPatternOrbit) {
        double angular = ([LSQuickSlots shared].orbitSpeedKmh / 3.6) / fmax(1.0, radiusMeters);
        double angle = now * angular;
        offset = (LSDriftOffset){radiusMeters * cos(angle), radiusMeters * sin(angle)};
        if (outCourseDelta) *outCourseDelta = (angle * 180.0 / M_PI) + 90.0;
    } else if (pattern == LSWanderPatternPatrol) {
        double angular = ([LSQuickSlots shared].orbitSpeedKmh / 3.6) / fmax(1.0, radiusMeters);
        double phase = sin(now * angular);
        offset = (LSDriftOffset){radiusMeters * phase, radiusMeters * 0.15 * cos(now * angular * 2.0)};
        if (outCourseDelta) *outCourseDelta = phase >= 0.0 ? 0.0 : 180.0;
    } else if (pattern == LSWanderPatternDrift) {
        offset = LSCurrentDriftOffset(coordinate, radiusMeters);
    } else {
        return coordinate; // Still
    }

    double latitude = fmax(-90.0, fmin(90.0, coordinate.latitude + offset.north / 111320.0));
    double cosLatitude = cos(coordinate.latitude * M_PI / 180.0);
    double longitude = coordinate.longitude;
    if (fabs(cosLatitude) > 1e-6) longitude += offset.east / (111320.0 * cosLatitude);
    longitude = fmod(longitude + 180.0, 360.0);
    if (longitude < 0.0) longitude += 360.0;
    return CLLocationCoordinate2DMake(latitude, longitude - 180.0);
}

static CLLocation *LSBuildSpoofedLocation(CLLocationCoordinate2D coordinate,
                                          CLLocationDirection course,
                                          double altitude,
                                          double horizontalAccuracy,
                                          CLLocationSpeed speed,
                                          BOOL paused) {
    CLLocationSpeedAccuracy speedAccuracy = 0.3 + 0.04 * fmax(0.0, horizontalAccuracy);
    CLLocationDirectionAccuracy courseAccuracy = fmin(45.0, fmax(3.0, 25.0 / fmax(speed, 0.5)));
    BOOL previous = ls_internalCreate;
    ls_internalCreate = YES;
    CLLocation *location;
    @try {
        location = [[CLLocation alloc] initWithCoordinate:coordinate
                                                altitude:altitude
                                      horizontalAccuracy:horizontalAccuracy
                                        verticalAccuracy:6.0
                                                  course:(paused ? -1.0 : course)
                                           courseAccuracy:(paused ? -1.0 : courseAccuracy)
                                                   speed:(paused ? 0.0 : speed)
                                           speedAccuracy:speedAccuracy
                                               timestamp:[NSDate date]];
    } @finally {
        ls_internalCreate = previous;
    }
    return location;
}

static void LSCaptureRealLocation(CLLocation *location) {
    if (!location || !CLLocationCoordinate2DIsValid(location.coordinate)) return;
    if (location.coordinate.latitude == 0.0 && location.coordinate.longitude == 0.0) return;
    os_unfair_lock_lock(&ls_stateLock);
    ls_lastRealLocation = location;
    ls_lastRealDelivery = [NSDate date];
    BOOL shouldNotifyAutoReturn = NO;
    if (ls_lastAutoReturnNotice == nil || [[NSDate date] timeIntervalSinceDate:ls_lastAutoReturnNotice] > 5.0) {
        shouldNotifyAutoReturn = [[LSQuickSlots shared] shouldAutoReturnForRealCoordinate:location.coordinate];
        if (shouldNotifyAutoReturn) ls_lastAutoReturnNotice = [NSDate date];
    }
    os_unfair_lock_unlock(&ls_stateLock);

    [PersistenceManager shared].lastRealCoordinate = location.coordinate;
    [PersistenceManager shared].hasRealCoordinate = YES;
    [[LSRouteRecorder shared] addRealLocation:location];
    if (shouldNotifyAutoReturn) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:LSAutoReturnDidTriggerNotification object:nil];
        });
    }
}

CLLocation *LSLastRealLocation(void) {
    os_unfair_lock_lock(&ls_stateLock);
    CLLocation *location = ls_lastRealLocation;
    os_unfair_lock_unlock(&ls_stateLock);
    return location;
}

void LSSetSteeringCoordinate(CLLocationCoordinate2D coordinate, CLLocationDirection heading, CLLocationSpeed speedMetersPerSecond) {
    if (!CLLocationCoordinate2DIsValid(coordinate) || ![[PersistenceManager shared] isSpoofingEnabled]) {
        LSClearSteering();
        return;
    }
    os_unfair_lock_lock(&ls_stateLock);
    ls_steering.active = YES;
    ls_steering.coordinate = coordinate;
    ls_steering.heading = heading;
    ls_steering.speed = fmax(0.0, speedMetersPerSecond);
    ls_steering.updatedAt = NSProcessInfo.processInfo.systemUptime;
    os_unfair_lock_unlock(&ls_stateLock);

    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            LSStartActiveBroadcast(0.25);
        });
    } else {
        LSStartActiveBroadcast(0.25);
    }
}

void LSClearSteering(void) {
    os_unfair_lock_lock(&ls_stateLock);
    ls_steering.active = NO;
    ls_steering.speed = 0.0;
    os_unfair_lock_unlock(&ls_stateLock);
    LSStartActiveBroadcast(1.0);
}

static void LSStartActiveBroadcast(NSTimeInterval interval) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            LSStartActiveBroadcast(interval);
        });
        return;
    }
    if (ls_activeBroadcastTimer && fabs(ls_activeBroadcastInterval - interval) < 0.01) return;
    [ls_activeBroadcastTimer invalidate];
    ls_activeBroadcastInterval = interval;
    ls_activeBroadcastTimer = [NSTimer timerWithTimeInterval:interval repeats:YES block:^(NSTimer *timer) {
        (void)timer;
        [LSCrashGuard runComponent:kLSLocationComponent block:^{
            if (!LSShouldSpoof() || LSHooksBypassed()) return;
            NSArray<CLLocationManager *> *managers = nil;
            @synchronized (ls_activeManagers) {
                managers = [ls_activeManagers allObjects];
            }
            for (CLLocationManager *manager in managers) {
                LSDeliverSpoofToManager(manager);
            }
        }];
    }];
    [[NSRunLoop mainRunLoop] addTimer:ls_activeBroadcastTimer forMode:NSRunLoopCommonModes];
}

BOOL LSIsSteering(void) {
    os_unfair_lock_lock(&ls_stateLock);
    BOOL active = ls_steering.active && (NSProcessInfo.processInfo.systemUptime - ls_steering.updatedAt) < 2.0;
    os_unfair_lock_unlock(&ls_stateLock);
    return active;
}

static char ls_libraryManagerKey;

void LSMarkLibraryLocationManager(CLLocationManager *manager) {
    if (manager) objc_setAssociatedObject(manager, &ls_libraryManagerKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL LSIsLibraryLocationManager(CLLocationManager *manager) {
    return manager && [objc_getAssociatedObject(manager, &ls_libraryManagerKey) boolValue];
}

BOOL LSIsSpoofingActive(void) {
    return LSShouldSpoof();
}

CLLocationSpeed LSLastSteeringSpeed(void) {
    os_unfair_lock_lock(&ls_stateLock);
    CLLocationSpeed speed = ls_steering.active ? ls_steering.speed : 0.0;
    os_unfair_lock_unlock(&ls_stateLock);
    return speed;
}

CLLocationCoordinate2D LSLastSteeringCoordinate(void) {
    os_unfair_lock_lock(&ls_stateLock);
    CLLocationCoordinate2D coord = ls_steering.coordinate;
    BOOL active = ls_steering.active;
    os_unfair_lock_unlock(&ls_stateLock);
    return active ? coord : kCLLocationCoordinate2DInvalid;
}

void LSSetHeadingOverride(CLLocationDirection heading) {
    os_unfair_lock_lock(&ls_stateLock);
    ls_headingOverride = heading;
    os_unfair_lock_unlock(&ls_stateLock);
}

void LSSetHooksBypassed(BOOL bypassed) {
    @synchronized([LocationSpoofer class]) {
        ls_hooksBypassed = bypassed;
    }
}

static void LSRecordDiagnostic(CLLocation *location, NSString *source) {
    LSQuickSlots *slots = [LSQuickSlots shared];
    if (!slots.diagnosticsEnabled || !location) return;
    os_unfair_lock_lock(&ls_stateLock);
    BOOL due = (ls_lastDiagnosticSample == nil || [[NSDate date] timeIntervalSinceDate:ls_lastDiagnosticSample] >= 0.4);
    if (due) ls_lastDiagnosticSample = [NSDate date];
    os_unfair_lock_unlock(&ls_stateLock);
    if (due) {
        [slots recordDiagnosticCoordinate:location.coordinate
                                altitude:location.altitude
                                  course:location.course
                                   speed:location.speed
                                accuracy:location.horizontalAccuracy
                                  source:source];
    }
}

CLLocation *LSCreateSpoofedLocation(void) {
    if (ls_internalCreate) return nil;

    os_unfair_lock_lock(&ls_stateLock);
    BOOL steering = ls_steering.active && (NSProcessInfo.processInfo.systemUptime - ls_steering.updatedAt) < 2.0;
    CLLocationCoordinate2D steerCoord = ls_steering.coordinate;
    CLLocationDirection steerHeading = ls_steering.heading;
    CLLocationSpeed steerSpeed = ls_steering.speed;
    os_unfair_lock_unlock(&ls_stateLock);

    CLLocation *result = nil;
    NSString *source = @"static";
    if (steering) {
        result = LSBuildSpoofedLocation(steerCoord, steerHeading, [PersistenceManager shared].altitude,
                                        6.0, steerSpeed, NO);
        source = @"joystick";
    } else {
        LSRouteSimulator *simulator = [LSRouteSimulator shared];
        if (simulator.isSimulating) {
            LSTransportMode mode = simulator.transportMode;
            CLLocationDirection heading = simulator.currentHeading;
            double speed = simulator.currentSpeedMetersPerSecond;
            double accuracy = [LSRouteSimulator horizontalAccuracyForMode:mode];
            result = LSBuildSpoofedLocation(simulator.currentCoordinate,
                                            heading >= 0.0 ? heading : [PersistenceManager shared].heading,
                                            [PersistenceManager shared].altitude,
                                            accuracy, speed, simulator.isPaused);
            source = simulator.isPaused ? @"paused" : @"route";
        } else {
            PersistenceManager *store = [PersistenceManager shared];
            CLLocationCoordinate2D baseCoordinate = [store spoofCoordinate];
            if (!CLLocationCoordinate2DIsValid(baseCoordinate)) return nil;
            CLLocationDirection courseDelta = 0.0;
            if (store.fluctuationEnabled) {
                double radius = store.fluctuationRadius;
                LSBookmark *near = [[BookmarksManager shared] bookmarkNearCoordinate:baseCoordinate];
                if (near) {
                    if (near.wanderRadiusOverride < 0.0) radius = 0.0;
                    else if (near.wanderRadiusOverride > 0.0) radius = near.wanderRadiusOverride;
                }
                if (radius > 0.0) baseCoordinate = LSApplyFluctuation(baseCoordinate, radius, &courseDelta);
            }
            CLLocationDirection heading = store.heading + courseDelta;
            while (heading >= 360.0) heading -= 360.0;
            while (heading < 0.0) heading += 360.0;
            // A held spot is standing still: speed 0 and invalid course (like real stationary GPS).
            result = LSBuildSpoofedLocation(baseCoordinate, heading, store.altitude, 12.0, 0.0, YES);
        }
    }
    if (result) {
        LSRecordDiagnostic(result, source);
        os_unfair_lock_lock(&ls_stateLock);
        ls_headingOverride = result.course;
        os_unfair_lock_unlock(&ls_stateLock);
    }
    return result;
}

static BOOL LSHooksBypassed(void) {
    @synchronized([LocationSpoofer class]) {
        return ls_hooksBypassed;
    }
}

static BOOL LSShouldSpoof(void) {
    // Single master gate: the Spoofing switch in the Location tab controls everything.
    // In a simulated tunnel, the host loses the signal like real GPS does.
    return !ls_internalCreate &&
           !LSHooksBypassed() &&
           ![[LSRouteSimulator shared] isSignalLost] &&
           [[PersistenceManager shared] isSpoofingEnabled];
}

static BOOL LSIsSystemFrameworkBundle(NSBundle *bundle) {
    NSString *path = bundle.bundlePath;
    if (path.length == 0) return YES;
    if ([path hasPrefix:@"/System/"] || [path hasPrefix:@"/private/preboot/Cryptexes/"] || [path hasPrefix:@"/usr/"]) return YES;
    return NO;
}

static void LSInitializeDelegateTables(void) {
    dispatch_once(&ls_delegateTablesOnceToken, ^{
        ls_swizzledDelegateClasses = [NSMutableSet set];
        ls_observedDelegateClasses = [NSMutableSet set];
        ls_activeManagers = [NSHashTable weakObjectsHashTable];
    });
}

static void LSInitializeDelegateHookSelectors(void) {
    dispatch_once(&ls_hookSelectorsOnceToken, ^{
        NSString *suffix = NSUUID.UUID.UUIDString;
        ls_hookDidUpdateLocationsSEL = sel_registerName([[NSString stringWithFormat:@"lsp_locationManager_didUpdateLocations_%@:", suffix] UTF8String]);
        ls_hookDidUpdateToLocationSEL = sel_registerName([[NSString stringWithFormat:@"lsp_locationManager_didUpdateToLocation_fromLocation_%@:", suffix] UTF8String]);
        ls_hookDidFailWithErrorSEL = sel_registerName([[NSString stringWithFormat:@"lsp_locationManager_didFailWithError_%@:", suffix] UTF8String]);
        ls_hookDidUpdateHeadingSEL = sel_registerName([[NSString stringWithFormat:@"lsp_locationManager_didUpdateHeading_%@:", suffix] UTF8String]);
    });
}

static BOOL LSShouldSwizzleDelegateClass(Class delegateClass) {
    if (!delegateClass || delegateClass == [NSObject class]) return NO;
    NSString *className = NSStringFromClass(delegateClass);
    if (className.length == 0 || [className hasPrefix:@"_"]) return NO;
    if (LSIsSystemFrameworkBundle([NSBundle bundleForClass:delegateClass])) return NO;
    LSInitializeDelegateTables();
    @synchronized(ls_swizzledDelegateClasses) {
        return [ls_observedDelegateClasses containsObject:delegateClass];
    }
}

static void LSObserveDelegateClass(Class delegateClass) {
    if (!delegateClass || delegateClass == [NSObject class]) return;
    if (LSIsSystemFrameworkBundle([NSBundle bundleForClass:delegateClass])) return;
    LSInitializeDelegateTables();
    @synchronized(ls_swizzledDelegateClasses) {
        [ls_observedDelegateClasses addObject:delegateClass];
    }
}

static void LSSwizzleDelegateSEL(Class delegateClass, SEL selector, SEL hookSelector, IMP imp) {
    Class owner = LSClassDefiningInstanceMethod(delegateClass, selector);
    if (!owner) return;
    @synchronized(ls_swizzledDelegateClasses) {
        NSString *key = [NSString stringWithFormat:@"%@|%@", NSStringFromClass(owner), NSStringFromSelector(selector)];
        if ([ls_swizzledDelegateClasses containsObject:key]) return;
        if (LSInstallInstanceHookWithIMP(owner, selector, hookSelector, imp)) {
            [ls_swizzledDelegateClasses addObject:key];
        }
    }
}

static void LSSwizzleDelegateForClass(Class delegateClass) {
    if (!delegateClass || !LSShouldSwizzleDelegateClass(delegateClass)) return;
    LSInitializeDelegateHookSelectors();
    LSInitializeDelegateTables();
    LSSwizzleDelegateSEL(delegateClass, @selector(locationManager:didUpdateLocations:),
                         ls_hookDidUpdateLocationsSEL, (IMP)LSHookDidUpdateLocations);
    LSSwizzleDelegateSEL(delegateClass, @selector(locationManager:didUpdateToLocation:fromLocation:),
                         ls_hookDidUpdateToLocationSEL, (IMP)LSHookDidUpdateToLocation);
    LSSwizzleDelegateSEL(delegateClass, @selector(locationManager:didFailWithError:),
                         ls_hookDidFailWithErrorSEL, (IMP)LSHookDidFailWithError);
    LSSwizzleDelegateSEL(delegateClass, @selector(locationManager:didUpdateHeading:),
                         ls_hookDidUpdateHeadingSEL, (IMP)LSHookDidUpdateHeading);
}

static void LSSwizzleDelegateIfNeeded(id delegate) {
    if (!delegate) return;
    Class delegateClass = [delegate class];
    LSObserveDelegateClass(delegateClass);
    LSSwizzleDelegateForClass(delegateClass);
}

@interface LSFakeHeading : CLHeading
@property (nonatomic, assign) CLLocationDirection fakeMagneticHeading;
@property (nonatomic, assign) CLLocationDirection fakeTrueHeading;
@property (nonatomic, assign) CLLocationDirectionAccuracy fakeAccuracy;
@property (nonatomic, strong) NSDate *fakeTimestamp;
@end

@implementation LSFakeHeading
- (CLLocationDirection)magneticHeading { return self.fakeMagneticHeading; }
- (CLLocationDirection)trueHeading { return self.fakeTrueHeading; }
- (CLLocationDirectionAccuracy)headingAccuracy { return self.fakeAccuracy; }
- (NSDate *)timestamp { return self.fakeTimestamp ?: [NSDate date]; }
- (NSString *)description {
    return [NSString stringWithFormat:@"<LSFakeHeading true:%0.1f magnetic:%0.1f accuracy:%0.1f>",
            self.fakeTrueHeading, self.fakeMagneticHeading, self.fakeAccuracy];
}
@end

static CLHeading *LSMakeFakeHeading(void) {
    CLHeading *result = nil;
    @try {
        os_unfair_lock_lock(&ls_stateLock);
        CLLocationDirection heading = ls_headingOverride >= 0.0 ? ls_headingOverride : [PersistenceManager shared].heading;
        os_unfair_lock_unlock(&ls_stateLock);
        LSFakeHeading *fake = [[LSFakeHeading alloc] init];
        fake.fakeMagneticHeading = heading;
        fake.fakeTrueHeading = heading;
        fake.fakeAccuracy = 5.0;
        fake.fakeTimestamp = [NSDate date];
        result = fake;
    } @catch (NSException *exception) {
        [LSCrashGuard logException:exception component:kLSLocationComponent];
    }
    return result;
}

static void LSHookDidUpdateLocations(id self, SEL _cmd, CLLocationManager *manager, NSArray<CLLocation *> *locations) {
    (void)_cmd;
    void (*originalIMP)(id, SEL, CLLocationManager *, NSArray<CLLocation *> *) =
        (void (*)(id, SEL, CLLocationManager *, NSArray<CLLocation *> *))objc_msgSend;
    if (ls_delegateHookDepth > 0) {
        originalIMP(self, ls_hookDidUpdateLocationsSEL, manager, locations);
        return;
    }
    ls_delegateHookDepth += 1;
    @try {
        [LSCrashGuard runComponent:kLSLocationComponent block:^{
            if (locations.count > 0) LSCaptureRealLocation(locations.lastObject);
            NSArray<CLLocation *> *deliveredLocations = LSShouldSpoof() ? @[LSCreateSpoofedLocation()] : locations;
            if (deliveredLocations.count == 0 || deliveredLocations.firstObject == nil) deliveredLocations = locations;
            originalIMP(self, ls_hookDidUpdateLocationsSEL, manager, deliveredLocations);
        }];
    } @finally {
        ls_delegateHookDepth -= 1;
    }
}

static void LSHookDidUpdateToLocation(id self, SEL _cmd, CLLocationManager *manager, CLLocation *newLocation, CLLocation *oldLocation) {
    (void)_cmd;
    void (*originalIMP)(id, SEL, CLLocationManager *, CLLocation *, CLLocation *) =
        (void (*)(id, SEL, CLLocationManager *, CLLocation *, CLLocation *))objc_msgSend;
    if (ls_delegateHookDepth > 0) {
        originalIMP(self, ls_hookDidUpdateToLocationSEL, manager, newLocation, oldLocation);
        return;
    }
    ls_delegateHookDepth += 1;
    @try {
        [LSCrashGuard runComponent:kLSLocationComponent block:^{
            LSCaptureRealLocation(newLocation);
            __block CLLocation *deliveredLocation = newLocation;
            __block CLLocation *deliveredOld = oldLocation;
            if (LSShouldSpoof()) {
                CLLocation *fake = LSCreateSpoofedLocation();
                if (fake) {
                    deliveredLocation = fake;
                    deliveredOld = fake; // Synthetic history: never expose a real previous fix.
                }
            }
            originalIMP(self, ls_hookDidUpdateToLocationSEL, manager, deliveredLocation, deliveredOld);
        }];
    } @finally {
        ls_delegateHookDepth -= 1;
    }
}

static void LSHookDidFailWithError(id self, SEL _cmd, CLLocationManager *manager, NSError *error) {
    (void)_cmd;
    void (*originalIMP)(id, SEL, CLLocationManager *, NSError *) =
        (void (*)(id, SEL, CLLocationManager *, NSError *))objc_msgSend;
    if (ls_delegateHookDepth > 0) {
        originalIMP(self, ls_hookDidFailWithErrorSEL, manager, error);
        return;
    }
    ls_delegateHookDepth += 1;
    @try {
        [LSCrashGuard runComponent:kLSLocationComponent block:^{
        if (LSShouldSpoof() && error.code == kCLErrorLocationUnknown) {
            CLLocation *sample = LSCreateSpoofedLocation();
            if (sample && [self respondsToSelector:@selector(locationManager:didUpdateLocations:)]) {
                BOOL previousInternal = ls_internalCreate;
                BOOL previousBypass = LSHooksBypassed();
                ls_internalCreate = YES;
                LSSetHooksBypassed(YES);
                @try {
                    ((void (*)(id, SEL, CLLocationManager *, NSArray<CLLocation *> *))objc_msgSend)(
                        self, @selector(locationManager:didUpdateLocations:), manager, @[sample]);
                } @finally {
                    ls_internalCreate = previousInternal;
                    LSSetHooksBypassed(previousBypass);
                }
            }
            return;
        }
        originalIMP(self, ls_hookDidFailWithErrorSEL, manager, error);
        }];
    } @finally {
        ls_delegateHookDepth -= 1;
    }
}

static void LSHookDidUpdateHeading(id self, SEL _cmd, CLLocationManager *manager, CLHeading *newHeading) {
    (void)_cmd;
    void (*originalIMP)(id, SEL, CLLocationManager *, CLHeading *) =
        (void (*)(id, SEL, CLLocationManager *, CLHeading *))objc_msgSend;
    if (ls_delegateHookDepth > 0) {
        originalIMP(self, ls_hookDidUpdateHeadingSEL, manager, newHeading);
        return;
    }
    ls_delegateHookDepth += 1;
    @try {
        [LSCrashGuard runComponent:kLSLocationComponent block:^{
            CLHeading *delivered = LSShouldSpoof() ? LSMakeFakeHeading() : newHeading;
            originalIMP(self, ls_hookDidUpdateHeadingSEL, manager, delivered ?: newHeading);
        }];
    } @finally {
        ls_delegateHookDepth -= 1;
    }
}

static void LSDeliverSpoofToManager(CLLocationManager *manager) {
    if (!LSShouldSpoof() || !manager || ls_deliveryDepth > 0 || LSIsLibraryLocationManager(manager)) return;
    id delegate = manager.delegate;
    if (!delegate || ![delegate respondsToSelector:@selector(locationManager:didUpdateLocations:)]) return;
    ls_deliveryDepth += 1;
    @try {
        [LSCrashGuard runComponent:kLSLocationComponent block:^{
            CLLocation *location = LSCreateSpoofedLocation();
            if (!location) return;
            BOOL previousInternal = ls_internalCreate;
            BOOL previousBypass = LSHooksBypassed();
            ls_internalCreate = YES;
            LSSetHooksBypassed(YES);
            @try {
                ((void (*)(id, SEL, CLLocationManager *, NSArray<CLLocation *> *))objc_msgSend)(
                    delegate, @selector(locationManager:didUpdateLocations:), manager, @[location]);
            } @finally {
                ls_internalCreate = previousInternal;
                LSSetHooksBypassed(previousBypass);
            }
        }];
    } @finally {
        ls_deliveryDepth -= 1;
    }
}

@interface CLLocationManager (LSHooks)
- (void)lsp_setDelegate:(id<CLLocationManagerDelegate>)delegate;
- (CLLocation *)lsp_location;
- (void)lsp_startUpdatingLocation;
- (void)lsp_stopUpdatingLocation;
- (void)lsp_startMonitoringSignificantLocationChanges;
- (void)lsp_requestLocation;
+ (CLAuthorizationStatus)lsp_authorizationStatus;
+ (BOOL)lsp_locationServicesEnabled;
@end

@implementation CLLocationManager (LSHooks)

- (void)lsp_setDelegate:(id<CLLocationManagerDelegate>)delegate {
    [self lsp_setDelegate:delegate];
    if (delegate) LSSwizzleDelegateIfNeeded(delegate);
}

- (CLLocation *)lsp_location {
    if (LSShouldSpoof()) return LSCreateSpoofedLocation();
    return [self lsp_location];
}

- (void)lsp_startUpdatingLocation {
    if (LSIsLibraryLocationManager(self)) {
        [self lsp_startUpdatingLocation];
        return;
    }
    LSInitializeDelegateTables();
    @synchronized(ls_activeManagers) {
        [ls_activeManagers addObject:self];
    }
    [self lsp_startUpdatingLocation];
    if (LSShouldSpoof()) {
        __weak CLLocationManager *weakManager = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            LSDeliverSpoofToManager(weakManager);
        });
    }
}

- (void)lsp_stopUpdatingLocation {
    LSInitializeDelegateTables();
    @synchronized(ls_activeManagers) {
        [ls_activeManagers removeObject:self];
    }
    [self lsp_stopUpdatingLocation];
}

- (void)lsp_startMonitoringSignificantLocationChanges {
    LSInitializeDelegateTables();
    @synchronized(ls_activeManagers) {
        [ls_activeManagers addObject:self];
    }
    [self lsp_startMonitoringSignificantLocationChanges];
    if (LSShouldSpoof()) {
        __weak CLLocationManager *weakManager = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            LSDeliverSpoofToManager(weakManager);
        });
    }
}

- (void)lsp_requestLocation {
    if (LSShouldSpoof() && [NSThread isMainThread]) {
        LSDeliverSpoofToManager(self);
        return;
    }
    [self lsp_requestLocation];
}

+ (CLAuthorizationStatus)lsp_authorizationStatus {
    return kCLAuthorizationStatusAuthorizedWhenInUse;
}

+ (BOOL)lsp_locationServicesEnabled {
    return YES;
}

@end

@interface MKUserLocation (LSHooks)
- (CLLocation *)lsp_userLocation;
@end

@implementation MKUserLocation (LSHooks)
- (CLLocation *)lsp_userLocation {
    if (LSShouldSpoof()) return LSCreateSpoofedLocation();
    return [self lsp_userLocation];
}
@end

static void LSExchangeInstanceMethods(Class cls, SEL originalSelector, SEL swizzledSelector) {
    LSExchangeInstanceMethodsOnce(cls, originalSelector, swizzledSelector);
}

static void LSInstallMKUserLocationHooks(void) {
    Class userLocationClass = NSClassFromString(@"MKUserLocation");
    if (!userLocationClass) return;
    if (class_getInstanceMethod(userLocationClass, @selector(location))) {
        LSExchangeInstanceMethods(userLocationClass, @selector(location), @selector(lsp_userLocation));
    }
}

static void LSInstallCLLocationManagerClassHook(Class managerClass, SEL originalSelector, SEL hookSelector) {
    if (!managerClass || !originalSelector || !hookSelector) return;
    static char lsClassOnceMarkerKey;
    Class meta = object_getClass(managerClass);
    @synchronized (meta) {
        if (objc_getAssociatedObject(meta, &lsClassOnceMarkerKey)) return;
        Method originalMethod = class_getClassMethod(managerClass, originalSelector);
        Method hookMethod = class_getClassMethod(managerClass, hookSelector);
        if (originalMethod && hookMethod) {
            objc_setAssociatedObject(meta, &lsClassOnceMarkerKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            method_exchangeImplementations(originalMethod, hookMethod);
        }
    }
}

static void LSSwizzleManagerMethod(Class cls, SEL original, SEL hooked) {
    LSExchangeInstanceMethodsOnce(cls, original, hooked);
}

static void LSInstallCLLocationManagerHooks(void) {
    Class managerClass = NSClassFromString(@"CLLocationManager");
    if (!managerClass) {
        if (ls_log) os_log_error(ls_log, "CLLocationManager class missing at hook install");
        return;
    }
    static char lsInstalledKey;
    @synchronized (managerClass) {
        if (objc_getAssociatedObject(managerClass, &lsInstalledKey)) return;
        objc_setAssociatedObject(managerClass, &lsInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!class_getInstanceMethod(managerClass, @selector(setDelegate:))) {
        if (ls_log) os_log_error(ls_log, "CLLocationManager setDelegate: missing at hook install");
        return;
    }
    LSSwizzleManagerMethod(managerClass, @selector(setDelegate:), @selector(lsp_setDelegate:));
    if (class_getInstanceMethod(managerClass, @selector(location))) {
        LSSwizzleManagerMethod(managerClass, @selector(location), @selector(lsp_location));
    }
    if (class_getInstanceMethod(managerClass, @selector(startUpdatingLocation))) {
        LSSwizzleManagerMethod(managerClass, @selector(startUpdatingLocation), @selector(lsp_startUpdatingLocation));
    }
    if (class_getInstanceMethod(managerClass, @selector(stopUpdatingLocation))) {
        LSSwizzleManagerMethod(managerClass, @selector(stopUpdatingLocation), @selector(lsp_stopUpdatingLocation));
    }
    if (class_getInstanceMethod(managerClass, @selector(startMonitoringSignificantLocationChanges))) {
        LSSwizzleManagerMethod(managerClass, @selector(startMonitoringSignificantLocationChanges),
                               @selector(lsp_startMonitoringSignificantLocationChanges));
    }
    if (class_getInstanceMethod(managerClass, @selector(requestLocation))) {
        LSSwizzleManagerMethod(managerClass, @selector(requestLocation), @selector(lsp_requestLocation));
    }
    LSInstallCLLocationManagerClassHook(managerClass, @selector(authorizationStatus), @selector(lsp_authorizationStatus));
    LSInstallCLLocationManagerClassHook(managerClass, @selector(locationServicesEnabled), @selector(lsp_locationServicesEnabled));
}

@implementation LocationSpoofer

+ (void)installHooks {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        ls_log = os_log_create("com.locationspoofer.dylib", "hooks");
        LSInitializeDelegateHookSelectors();
        LSInstallCLLocationManagerHooks();
        LSInstallMKUserLocationHooks();
        LSStartActiveBroadcast(1.0);
    });
}

@end
