#import "LocationSpoofer.h"
#import "PersistenceManager.h"
#import "OverlayWindow.h"
#import "LSUpdateChecker.h"
#import "LSCrashGuard.h"

__attribute__((constructor(101)))
static void LSDylibInit(void) {
    [LSCrashGuard install];
    [PersistenceManager loadEarly];
    [LocationSpoofer installHooks];

    dispatch_async(dispatch_get_main_queue(), ^{
        [LSOverlayManager install];
        // CoreMotion activity hook is intentionally disabled in v2.0.8: swizzling
        // CMMotionActivityManager caused launch crashes on some host apps.
        // A held location still reports speed 0 and invalid course for a stationary fix.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [LSCrashGuard markLaunchHealthy];
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [LSUpdateChecker checkForUpdatesAutomatically];
        });
    });
}
