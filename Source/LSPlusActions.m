// LSpoof+ v2.0.5 — Shared action bridge. Every location change is tethered to the
// Spoofing switch in the Location tab.
#import "LSPlusActions.h"
#import "PersistenceManager.h"
#import "RouteSimulator.h"
#import "LocationSpoofer.h"
#import "OverlayWindow.h"
#import "LSRouteRecorder.h"

NSNotificationName const LSPlusStateDidChangeNotification = @"LSPlusStateDidChangeNotification";

static BOOL LSMasterSpoofEnabled(void) {
    return [[PersistenceManager shared] isSpoofingEnabled];
}

static BOOL LSValidActiveRoute(void) {
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    if (!simulator.isSimulating) return NO;
    LSRoutePlan *plan = simulator.plan;
    if (!plan || plan.stops.count < 2) return NO;
    CLLocationCoordinate2D start = plan.stops.firstObject.coordinate;
    CLLocationCoordinate2D dest = plan.stops.lastObject.coordinate;
    return CLLocationCoordinate2DIsValid(start) && CLLocationCoordinate2DIsValid(dest) &&
           (start.latitude != 0.0 || start.longitude != 0.0) &&
           (dest.latitude != 0.0 || dest.longitude != 0.0);
}

@implementation LSPlusActions

+ (LSPlusSessionMode)currentSessionMode {
    if (!LSMasterSpoofEnabled()) return LSPlusSessionModeOff;
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    if (LSValidActiveRoute()) return simulator.isPaused ? LSPlusSessionModePaused : LSPlusSessionModeMoving;
    return LSPlusSessionModeHolding;
}

+ (void)notifyStateChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:LSPlusStateDidChangeNotification object:nil];
    });
}

+ (void)applyCoordinate:(CLLocationCoordinate2D)coordinate name:(NSString *)name {
    if (!LSMasterSpoofEnabled() || !CLLocationCoordinate2DIsValid(coordinate)) return;
    [self applyScheduledCoordinate:coordinate name:name];
}

+ (void)applyScheduledCoordinate:(CLLocationCoordinate2D)coordinate name:(NSString *)name {
    if (!CLLocationCoordinate2DIsValid(coordinate)) return;
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    BOOL wasPlaying = simulator.isSimulating;
    [simulator stop];
    LSClearSteering();
    PersistenceManager *store = [PersistenceManager shared];
    [store setSpoofCoordinate:coordinate enabled:YES];
    if (name.length > 0) [store recordRecentCoordinate:coordinate name:name];
    else if (!wasPlaying) [store recordRecentCoordinate:coordinate name:nil];
    [self notifyStateChanged];
}

+ (void)startRoutePlan:(LSRoutePlan *)plan {
    // Pressing Start Route is itself an explicit opt-in; it enables spoofing.
    if (!plan || plan.stops.count < 2) return;
    CLLocationCoordinate2D start = plan.stops.firstObject.coordinate;
    CLLocationCoordinate2D dest = plan.stops.lastObject.coordinate;
    if (!CLLocationCoordinate2DIsValid(start) || !CLLocationCoordinate2DIsValid(dest) ||
        (start.latitude == 0.0 && start.longitude == 0.0) ||
        (dest.latitude == 0.0 && dest.longitude == 0.0)) return;
    LSClearSteering();
    if ([[LSRouteSimulator shared] startWithPlan:plan]) {
        CLLocationCoordinate2D start = plan.stops.firstObject.coordinate;
        [[PersistenceManager shared] setSpoofCoordinate:start enabled:YES];
        [self notifyStateChanged];
    }
}

+ (void)stopSpoofing {
    LSClearSteering();
    [[LSRouteSimulator shared] stopAndDiscardCheckpoint];
    [[PersistenceManager shared] clearSpoof];
    [[LSRouteRecorder shared] stopRecording];
    [self notifyStateChanged];
}

+ (void)holdHere {
    if (!LSMasterSpoofEnabled() || !LSValidActiveRoute()) return;
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    if (!simulator.isSimulating) return;
    CLLocationCoordinate2D current = simulator.currentCoordinate;
    CLLocationDirection heading = simulator.currentHeading;
    [simulator stop]; // Keeps the checkpoint so the route can be resumed later.
    [[PersistenceManager shared] setSpoofCoordinate:current enabled:YES];
    [[PersistenceManager shared] setHeading:heading];
    [self notifyStateChanged];
}

+ (void)resumeSavedRoute {
    if (!LSMasterSpoofEnabled() || LSValidActiveRoute()) return;
    NSDictionary *checkpoint = [[PersistenceManager shared] lastRouteCheckpoint];
    if (!checkpoint) return;
    LSClearSteering();
    if ([[LSRouteSimulator shared] resumeFromCheckpoint:checkpoint]) {
        [[PersistenceManager shared] setSpoofCoordinate:[LSRouteSimulator shared].currentCoordinate enabled:YES];
        [self notifyStateChanged];
    }
}

+ (void)nudgeSpeed:(NSInteger)direction {
    if (!LSMasterSpoofEnabled() || !LSValidActiveRoute()) return;
    [[LSRouteSimulator shared] nudgeSpeed:direction];
    [self notifyStateChanged];
}

+ (void)togglePauseRoute {
    if (!LSMasterSpoofEnabled() || !LSValidActiveRoute()) return;
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    if (!simulator.isSimulating) return;
    if (simulator.isPaused) [simulator resume]; else [simulator pause];
    [self notifyStateChanged];
}

+ (void)applyLastLocation {
    if (!LSMasterSpoofEnabled()) return;
    NSArray *recents = [[PersistenceManager shared] recentLocations];
    NSDictionary *latest = recents.firstObject;
    if (![latest isKindOfClass:[NSDictionary class]]) return;
    CLLocationCoordinate2D coord = CLLocationCoordinate2DMake([latest[@"LSRecentLat"] doubleValue],
                                                               [latest[@"LSRecentLon"] doubleValue]);
    NSString *name = [latest[@"LSRecentName"] isKindOfClass:[NSString class]] ? latest[@"LSRecentName"] : nil;
    [self applyCoordinate:coord name:name];
}

+ (void)applyQuickSlot:(LSQuickSlot *)slot {
    if (!LSMasterSpoofEnabled() || !slot || !CLLocationCoordinate2DIsValid(slot.coordinate)) return;
    [self applyCoordinate:slot.coordinate name:slot.name];
}

+ (void)presentPicker {
    [LSOverlayManager presentMapPicker];
}

@end
