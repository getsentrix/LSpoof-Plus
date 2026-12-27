// LSpoof+ v2.0 — Route playback powered by the shared LSpoof motion engine.
#import "RouteSimulator.h"
#import "PersistenceManager.h"
#import "LSPlusUnits.h"
#import "LSSpeed.h"
#import "RouteGeometry.h"
#import <os/lock.h>
#include <string.h>

NSNotificationName const LSRouteSimulatorDidChangeNotification = @"LSRouteSimulatorDidChangeNotification";

@implementation LSRoutePoint
@end

@interface LSRouteSimulator () {
    os_unfair_lock _coordLock;
    LSMotionState _motionState;
    LSMotionParams _params;
}
@property (nonatomic, strong) NSArray<LSRoutePoint *> *routePoints;
@property (nonatomic, assign) double totalDistance;
@property (nonatomic, assign) double distanceCovered;
@property (nonatomic, strong, nullable) NSTimer *tickTimer;
@property (nonatomic, assign) CLLocationCoordinate2D currentCoordinate;
@property (nonatomic, assign) CLLocationDirection currentHeading;
@property (nonatomic, assign) CLLocationSpeed currentSpeedMetersPerSecond;
@property (nonatomic, assign) BOOL isSimulating;
@property (nonatomic, assign) BOOL isPaused;
@property (nonatomic, strong, nullable) LSRoutePlan *plan;
@property (nonatomic, strong, nullable) LSMotionPath *motionPath;
@property (nonatomic, assign) NSTimeInterval remainingTime;
@property (nonatomic, assign) NSTimeInterval lastCheckpointSave;
@end

@implementation LSRouteSimulator

@synthesize currentCoordinate = _currentCoordinate;
@synthesize currentHeading = _currentHeading;

+ (instancetype)shared {
    static LSRouteSimulator *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LSRouteSimulator alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _coordLock = OS_UNFAIR_LOCK_INIT;
        _transportMode = LSTransportModeWalking;
        _customSpeedKmh = 30.0;
        _currentCoordinate = kCLLocationCoordinate2DInvalid;
        _currentHeading = 0.0;
        LSMotionReset(&_motionState);
        memset(&_params, 0, sizeof(_params));
    }
    return self;
}

- (CLLocationCoordinate2D)currentCoordinate {
    os_unfair_lock_lock(&_coordLock);
    CLLocationCoordinate2D coord = _currentCoordinate;
    os_unfair_lock_unlock(&_coordLock);
    return coord;
}

- (void)setCurrentCoordinate:(CLLocationCoordinate2D)coordinate {
    os_unfair_lock_lock(&_coordLock);
    _currentCoordinate = coordinate;
    os_unfair_lock_unlock(&_coordLock);
}

- (CLLocationDirection)currentHeading {
    os_unfair_lock_lock(&_coordLock);
    CLLocationDirection heading = _currentHeading;
    os_unfair_lock_unlock(&_coordLock);
    return heading;
}

- (void)setCurrentHeading:(CLLocationDirection)heading {
    os_unfair_lock_lock(&_coordLock);
    _currentHeading = heading;
    os_unfair_lock_unlock(&_coordLock);
}

- (CLLocationCoordinate2D)startCoordinate {
    return self.plan.stops.firstObject.coordinate;
}

- (CLLocationCoordinate2D)destinationCoordinate {
    return self.plan.stops.lastObject.coordinate;
}

- (CLLocationSpeed)currentSpeedMetersPerSecond {
    os_unfair_lock_lock(&_coordLock);
    CLLocationSpeed speed = self.isPaused ? 0.0 : _currentSpeedMetersPerSecond;
    os_unfair_lock_unlock(&_coordLock);
    return speed;
}

- (BOOL)isWaiting {
    return self.isSimulating && !self.isPaused && (_motionState.dwelling || _motionState.halted);
}

- (BOOL)isSignalLost {
    return self.isSimulating && self.plan.signalLossInTunnels &&
           [self.motionPath isInTunnelAtDistance:self.distanceCovered];
}

- (nullable NSString *)waitReason {
    if (!self.isWaiting) return nil;
    if (_motionState.halted) return @"Red light";
    return @"Waiting at stop";
}

+ (double)speedMetersPerSecondForMode:(LSTransportMode)mode customSpeedKmh:(double)customSpeedKmh {
    switch (mode) {
        case LSTransportModeWalking: return 1.389;
        case LSTransportModeCycling: return 4.167;
        case LSTransportModeDriving: return 13.889;
        case LSTransportModeCustom: return customSpeedKmh / 3.6;
    }
    return 1.389;
}

+ (double)horizontalAccuracyForMode:(LSTransportMode)mode {
    switch (mode) {
        case LSTransportModeWalking: return 10.0;
        case LSTransportModeCycling: return 8.0;
        case LSTransportModeDriving: return 5.0;
        case LSTransportModeCustom: return 6.0;
    }
    return 6.0;
}

- (void)startWithRoute:(MKRoute *)route {
    MKPolyline *polyline = route.polyline;
    NSUInteger pointCount = polyline.pointCount;
    if (!polyline || pointCount < 2) return;
    CLLocationCoordinate2D *raw = malloc(sizeof(CLLocationCoordinate2D) * pointCount);
    if (!raw) return;
    [polyline getCoordinates:raw range:NSMakeRange(0, pointCount)];
    NSMutableArray<CLLocation *> *locations = [NSMutableArray arrayWithCapacity:pointCount];
    for (NSUInteger i = 0; i < pointCount; i++) {
        [locations addObject:[[CLLocation alloc] initWithLatitude:raw[i].latitude longitude:raw[i].longitude]];
    }
    free(raw);

    LSRoutePlan *plan = [[LSRoutePlan alloc] initWithStart:locations.firstObject.coordinate
                                               destination:locations.lastObject.coordinate];
    plan.legCoordinates = @[[locations copy]];
    plan.name = @"Route";
    plan.routeSpeedKmh = [self speedKmhForMode:self.transportMode customSpeedKmh:self.customSpeedKmh];
    plan.smoothMotion = YES;
    plan.defaultDwell = [PersistenceManager shared].defaultDwell;
    plan.simulateTrafficLights = [PersistenceManager shared].simulateTrafficLights;
    plan.motionProfile = (LSRouteMotionProfile)[PersistenceManager shared].motionProfile;
    [self startWithPlan:plan];
}

- (double)speedKmhForMode:(LSTransportMode)mode customSpeedKmh:(double)customSpeedKmh {
    switch (mode) {
        case LSTransportModeWalking: return 5.0;
        case LSTransportModeCycling: return 15.0;
        case LSTransportModeDriving: return 50.0;
        case LSTransportModeCustom: return customSpeedKmh > 0.0 ? customSpeedKmh : 30.0;
    }
    return 50.0;
}

- (BOOL)startWithPlan:(LSRoutePlan *)plan {
    if (!plan) return NO;
    NSString *error = nil;
    LSMotionPath *path = [plan buildMotionPathWithError:&error];
    if (!path) {
        (void)error;
        return NO;
    }
    [self stop];
    self.plan = plan;
    self.motionPath = path;
    self.totalDistance = path.totalDistance;
    self.distanceCovered = 0.0;
    self.remainingTime = 0.0;
    _params = [plan motionParamsForPath:path];
    LSMotionReset(&_motionState);

    NSMutableArray<LSRoutePoint *> *points = [NSMutableArray arrayWithCapacity:path.count];
    const double *cumulative = (const double *)path.cumulativeData.bytes;
    double lastDistance = -1.0;
    for (NSUInteger i = 0; i < path.count; i++) {
        LSRoutePoint *point = [[LSRoutePoint alloc] init];
        point.coordinate = path.points[i].coordinate;
        point.cumulativeDistance = cumulative[i];
        if (point.cumulativeDistance > lastDistance + 0.01 || i == 0 || i == path.count - 1) {
            [points addObject:point];
            lastDistance = point.cumulativeDistance;
        }
    }
    self.routePoints = [points copy];
    CLLocationDirection heading = -1.0;
    self.currentCoordinate = [path coordinateAtDistance:0.0 heading:&heading];
    self.currentHeading = heading;
    os_unfair_lock_lock(&_coordLock);
    _currentSpeedMetersPerSecond = 0.0;
    os_unfair_lock_unlock(&_coordLock);
    self.isSimulating = YES;
    self.isPaused = NO;

    LSMotionRoute mr = [path motionRoute];
    self.remainingTime = LSMotionEstimateDuration(&mr, &_params, 0.2, 86400.0 * 7.0);
    [self saveCheckpointNow];
    [self scheduleTickTimer];
    [self notifyDelegateUpdate];
    [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteSimulatorDidChangeNotification object:self];
    return YES;
}

- (BOOL)resumeFromCheckpoint:(NSDictionary *)checkpoint {
    if (![checkpoint isKindOfClass:[NSDictionary class]]) return NO;
    LSRoutePlan *plan = [LSRoutePlan planFromArchive:checkpoint[@"plan"]];
    if (!plan) return NO;
    if (![self startWithPlan:plan]) return NO;
    double covered = [checkpoint[@"covered"] respondsToSelector:@selector(doubleValue)] ? [checkpoint[@"covered"] doubleValue] : 0.0;
    LSMotionPath *path = self.motionPath;
    if (path && covered > 0.0 && covered < path.totalDistance) {
        LSMotionRoute mr = [path motionRoute];
        LSMotionSeek(&mr, &_motionState, covered);
        self.distanceCovered = covered;
        CLLocationDirection heading = -1.0;
        self.currentCoordinate = [path coordinateAtDistance:covered heading:&heading];
        self.currentHeading = heading;
        [self notifyDelegateUpdate];
    }
    return YES;
}

- (nullable NSDictionary *)checkpointRepresentation {
    if (!self.plan || !self.isSimulating) return nil;
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    dict[@"plan"] = [self.plan archiveRepresentation];
    dict[@"covered"] = @(self.distanceCovered);
    dict[@"savedAt"] = @([[NSDate date] timeIntervalSince1970]);
    return [dict copy];
}

- (void)saveCheckpointNow {
    NSDictionary *checkpoint = [self checkpointRepresentation];
    if (checkpoint) [PersistenceManager shared].lastRouteCheckpoint = checkpoint;
}

- (void)nudgeSpeed:(NSInteger)direction {
    if (!self.plan || !self.isSimulating) return;
    BOOL miles = LSUsesMiles([PersistenceManager shared].unitSystem);
    double current = self.plan.routeSpeedKmh > 0.0 ? self.plan.routeSpeedKmh : 50.0;
    double next = LSNextSpeedKmh(current, (int)direction, miles);
    if (next != current) [self setPlaybackSpeedKmh:next];
}

- (void)setPlaybackSpeedKmh:(double)kmh {
    if (!self.plan || !self.motionPath) return;
    self.plan.routeSpeedKmh = fmax(1.0, fmin(500.0, kmh));
    _params = [self.plan motionParamsForPath:self.motionPath];
    LSMotionRoute mr = [self.motionPath motionRoute];
    self.remainingTime = LSMotionTimeBetween(&mr, &_params, _motionState.covered, LSMotionTotal(&mr), 86400.0 * 7.0, NULL);
    [self saveCheckpointNow];
    [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteSimulatorDidChangeNotification object:self];
}

- (void)pause {
    if (!self.isSimulating || self.isPaused) return;
    self.isPaused = YES;
    os_unfair_lock_lock(&_coordLock);
    _currentSpeedMetersPerSecond = 0.0;
    os_unfair_lock_unlock(&_coordLock);
    [self.tickTimer invalidate];
    self.tickTimer = nil;
    [self saveCheckpointNow];
    [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteSimulatorDidChangeNotification object:self];
}

- (void)resume {
    if (!self.isSimulating || !self.isPaused) return;
    self.isPaused = NO;
    [self scheduleTickTimer];
    [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteSimulatorDidChangeNotification object:self];
}

- (void)stop {
    [self.tickTimer invalidate];
    self.tickTimer = nil;
    BOOL wasSimulating = self.isSimulating;
    self.isSimulating = NO;
    self.isPaused = NO;
    self.distanceCovered = 0.0;
    self.routePoints = nil;
    self.totalDistance = 0.0;
    self.remainingTime = 0.0;
    self.motionPath = nil;
    os_unfair_lock_lock(&_coordLock);
    _currentSpeedMetersPerSecond = 0.0;
    os_unfair_lock_unlock(&_coordLock);
    LSMotionReset(&_motionState);
    if (wasSimulating) {
        [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteSimulatorDidChangeNotification object:self];
    }
}

- (void)stopAndDiscardCheckpoint {
    [self stop];
    self.plan = nil;
    [PersistenceManager shared].lastRouteCheckpoint = nil;
}

- (void)scheduleTickTimer {
    [self.tickTimer invalidate];
    self.tickTimer = [NSTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(handleTick) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.tickTimer forMode:NSRunLoopCommonModes];
}

- (void)handleTick {
    if (!self.isSimulating || self.isPaused || !self.motionPath) return;
    LSMotionPath *path = self.motionPath;
    LSMotionRoute mr = [path motionRoute];
    BOOL wasWaiting = self.isWaiting;
    LSMotionStep(&mr, &_params, &_motionState, 0.1);
    self.distanceCovered = _motionState.covered;
    self.remainingTime = LSMotionTimeBetween(&mr, &_params, _motionState.covered, LSMotionTotal(&mr), 86400.0 * 7.0, NULL);

    CLLocationDirection heading = -1.0;
    self.currentCoordinate = [path coordinateAtDistance:_motionState.covered heading:&heading];
    self.currentHeading = heading;
    os_unfair_lock_lock(&_coordLock);
    _currentSpeedMetersPerSecond = _motionState.speed;
    os_unfair_lock_unlock(&_coordLock);
    [self notifyDelegateUpdate];

    if (wasWaiting != self.isWaiting) {
        [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteSimulatorDidChangeNotification object:self];
    }
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (now - self.lastCheckpointSave >= 5.0) {
        self.lastCheckpointSave = now;
        [self saveCheckpointNow];
    }

    if (_motionState.finished || _motionState.covered >= path.totalDistance - 0.5) {
        self.currentCoordinate = [path coordinateAtDistance:path.totalDistance heading:&heading];
        self.currentHeading = heading;
        [self notifyDelegateUpdate];
        [self stop];
        [PersistenceManager shared].lastRouteCheckpoint = nil;
        id<LSRouteSimulatorDelegate> delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(routeSimulatorDidFinish:)]) {
            [delegate routeSimulatorDidFinish:self];
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteSimulatorDidChangeNotification object:self];
    }
}

- (CLLocationDirection)headingFromCoordinate:(CLLocationCoordinate2D)from toCoordinate:(CLLocationCoordinate2D)to {
    return LSRouteBearing((LSRouteCoordinate){from.latitude, from.longitude},
                          (LSRouteCoordinate){to.latitude, to.longitude});
}

- (void)notifyDelegateUpdate {
    id<LSRouteSimulatorDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(routeSimulator:didUpdateCoordinate:heading:)]) {
        [delegate routeSimulator:self didUpdateCoordinate:self.currentCoordinate heading:self.currentHeading];
    }
}

@end
