#import "OverlayWindow.h"
#import "LocationSpoofer.h"
#import "MapPickerViewController.h"
#import "PersistenceManager.h"
#import "LSHooking.h"
#import "LSUpdateChecker.h"
#import "LSFloatingButton.h"
#import "LSMiniPlayer.h"
#import "LSJoystickView.h"
#import "LSQuickSlots.h"
#import "LSScheduler.h"
#import "LSRouteRecorder.h"
#import "RouteSimulator.h"
#import "LSPlusActions.h"
#import "LSPlusUnits.h"
#import "LSCrashGuard.h"

#import <objc/runtime.h>
#import <os/log.h>

static const NSTimeInterval kLSThreeFingerHoldDuration = 0.8;
static const NSTimeInterval kLSPresentationWatchdogInterval = 5.0;
static NSString * const kLSOverlayComponent = @"overlay";
static NSHashTable *ls_sendEventSwizzledClasses = nil;
static char lsSendEventOnceKey;
static dispatch_once_t ls_sendEventTablesOnceToken;
static NSTimer *ls_threeFingerHoldTimer = nil;
static BOOL ls_threeFingerTriggered = NO;
static BOOL ls_isPresentingMapPicker = NO;
static BOOL ls_mapPickerVisible = NO;
static BOOL ls_pausedOnBackground = NO;
static os_log_t ls_overlayLog = NULL;

#if DEBUG
#define LSAssertMainThread() NSCAssert([NSThread isMainThread], @"LocationSpoofer overlay UI state must change on main thread")
#else
#define LSAssertMainThread()
#endif

@interface LSOverlayManager () <LSFloatingButtonDelegate, LSJoystickViewDelegate>
+ (instancetype)shared;
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, strong, nullable) LSFloatingButton *floatingButton;
@property (nonatomic, strong, nullable) LSMiniPlayer *miniPlayer;
@property (nonatomic, strong, nullable) LSJoystickView *joystickView;
@end

UIWindow *LSOverlayKeyWindow(void) {
    UIApplication *application = UIApplication.sharedApplication;
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *window in windowScene.windows) {
            if (window.isKeyWindow) return window;
        }
        for (UIWindow *window in windowScene.windows) {
            if (!window.hidden && window.alpha > 0.01) return window;
        }
    }
    return nil;
}

static void LSUpdateThreeFingerHoldForEvent(UIEvent *event);

@interface LSSendEventHookTemplate : NSObject
- (void)lsp_applicationSendEvent:(UIEvent *)event;
- (void)lsp_windowSendEvent:(UIEvent *)event;
@end

static void LSInitializeSendEventTables(void) {
    dispatch_once(&ls_sendEventTablesOnceToken, ^{
        ls_sendEventSwizzledClasses = [NSHashTable weakObjectsHashTable];
        ls_overlayLog = os_log_create("com.locationspoofer.dylib", "overlay");
    });
}

static NSInteger LSActiveTouchCountForEvent(UIEvent * _Nullable event) {
    if (!event) {
        return 0;
    }

    NSSet *touches = event.allTouches;
    // Fast path: the vast majority of touch events are single-touch moves.
    if (touches.count < 3) {
        return 0;
    }

    NSInteger activeTouches = 0;
    for (UITouch *touch in touches) {
        switch (touch.phase) {
            case UITouchPhaseBegan:
            case UITouchPhaseMoved:
            case UITouchPhaseStationary:
                activeTouches += 1;
                break;
            default:
                break;
        }
    }
    return activeTouches;
}

static Class LSSendEventHookTargetClass(void) {
    Class targetClass = [UIApplication class];
    UIApplication *application = UIApplication.sharedApplication;
    if (application && LSClassDefinesInstanceMethodLocally([application class], @selector(sendEvent:))) {
        targetClass = [application class];
    }
    return targetClass;
}

static void LSSwizzleSendEventOnClass(Class cls, SEL hookSelector) {
    if (!cls) {
        return;
    }

    if (!LSClassDefinesInstanceMethodLocally(cls, @selector(sendEvent:))) {
        return;
    }

    LSInitializeSendEventTables();
    @synchronized(ls_sendEventSwizzledClasses) {
        if ([ls_sendEventSwizzledClasses containsObject:cls] || objc_getAssociatedObject(cls, &lsSendEventOnceKey)) {
            return;
        }

        if (LSInstallInstanceHook(cls,
                                  @selector(sendEvent:),
                                  hookSelector,
                                  [LSSendEventHookTemplate class])) {
            objc_setAssociatedObject(cls, &lsSendEventOnceKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [ls_sendEventSwizzledClasses addObject:cls];
        }
    }
}

static void LSCancelThreeFingerHoldTimer(void) {
    [ls_threeFingerHoldTimer invalidate];
    ls_threeFingerHoldTimer = nil;
}

static void LSHandleThreeFingerHoldTimerFired(void) {
    [LSCrashGuard runComponent:kLSOverlayComponent block:^{
        LSCancelThreeFingerHoldTimer();
        if (ls_mapPickerVisible || ls_isPresentingMapPicker || ls_threeFingerTriggered) {
            return;
        }
        LSAssertMainThread();
        ls_threeFingerTriggered = YES;
        [LSOverlayManager presentMapPicker];
    }];
}

@implementation LSSendEventHookTemplate

- (void)lsp_applicationSendEvent:(UIEvent *)event {
    [self lsp_applicationSendEvent:event];
    [LSCrashGuard runComponent:kLSOverlayComponent block:^{
        LSUpdateThreeFingerHoldForEvent(event);
    }];
}

- (void)lsp_windowSendEvent:(UIEvent *)event {
    [self lsp_windowSendEvent:event];
    [LSCrashGuard runComponent:kLSOverlayComponent block:^{
        LSUpdateThreeFingerHoldForEvent(event);
    }];
}

@end

static void LSUpdateThreeFingerHoldForEvent(UIEvent *event) {
    if (event.type != UIEventTypeTouches || ls_mapPickerVisible || ls_isPresentingMapPicker) {
        LSCancelThreeFingerHoldTimer();
        return;
    }

    NSInteger activeTouches = LSActiveTouchCountForEvent(event);
    if (activeTouches >= 3) {
        if (ls_threeFingerHoldTimer || ls_threeFingerTriggered) {
            return;
        }

        ls_threeFingerHoldTimer = [NSTimer timerWithTimeInterval:kLSThreeFingerHoldDuration
                                                         repeats:NO
                                                           block:^(__unused NSTimer *timer) {
            [LSCrashGuard runComponent:kLSOverlayComponent block:^{
                LSHandleThreeFingerHoldTimerFired();
            }];
        }];
        [[NSRunLoop mainRunLoop] addTimer:ls_threeFingerHoldTimer forMode:NSRunLoopCommonModes];
    } else {
        ls_threeFingerTriggered = NO;
        LSCancelThreeFingerHoldTimer();
    }
}

static UIViewController *LSHostTopViewController(void) {
    UIApplication *application = UIApplication.sharedApplication;
    UIWindow *keyWindow = nil;

    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) {
            continue;
        }

        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *window in windowScene.windows) {
            if (window.isKeyWindow) {
                keyWindow = window;
                break;
            }
        }

        if (!keyWindow) {
            for (UIWindow *window in windowScene.windows) {
                if (!window.hidden && window.alpha > 0.01) {
                    keyWindow = window;
                    break;
                }
            }
        }

        if (keyWindow) {
            break;
        }
    }

    if (!keyWindow) {
        if (ls_overlayLog) {
            os_log_error(ls_overlayLog, "No key window found for map picker presentation");
        }
        return nil;
    }

    UIViewController *controller = keyWindow.rootViewController;
    while (controller.presentedViewController) {
        controller = controller.presentedViewController;
    }

    return controller;
}

@implementation LSOverlayManager

+ (instancetype)shared {
    static LSOverlayManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LSOverlayManager alloc] init];
    });
    return instance;
}

+ (void)install {
    [[self shared] installIfNeeded];
}

+ (void)presentMapPicker {
    [[self shared] presentMapPickerIfNeeded];
}

+ (void)resetGestureTriggerState {
    LSAssertMainThread();
    ls_threeFingerTriggered = NO;
    LSCancelThreeFingerHoldTimer();
}

+ (void)setMapPickerVisible:(BOOL)visible {
    LSAssertMainThread();
    BOOL wasVisible = ls_mapPickerVisible;
    ls_mapPickerVisible = visible;
    LSCancelThreeFingerHoldTimer();
    if (wasVisible && !visible) {
        [[self shared].floatingButton reappearAfterPickerClose];
        [[self shared].miniPlayer reappearAfterPickerClose];
    }
    if (!wasVisible && visible) {
        [[self shared].miniPlayer dissolveForPickerOpen];
    }
}

+ (void)restoreMapPickerSessionState {
    LSAssertMainThread();
    LSSetHooksBypassed(NO);
    ls_isPresentingMapPicker = NO;
    [self setMapPickerVisible:NO];
    [self resetGestureTriggerState];
}

+ (void)installSendEventHooks {
    static BOOL installed = NO;
    if (installed) return;
    Class target = LSSendEventHookTargetClass();
    LSSwizzleSendEventOnClass(target, @selector(lsp_applicationSendEvent:));
    installed = (objc_getAssociatedObject(target, &lsSendEventOnceKey) != nil);
}

- (void)installIfNeeded {
    if (self.installed) {
        return;
    }

    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self installIfNeeded];
        });
        return;
    }

    [LSCrashGuard runComponent:kLSOverlayComponent block:^{
    [LSOverlayManager installSendEventHooks];

    // Singleton retains observers for process lifetime.
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleApplicationDidFinishLaunching:)
                                                 name:UIApplicationDidFinishLaunchingNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleApplicationDidBecomeActive:)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleApplicationDidEnterBackground:)
                                                 name:UIApplicationDidEnterBackgroundNotification
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                              selector:@selector(handlePlusStateChanged)
                                                  name:LSPlusStateDidChangeNotification
                                                object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                              selector:@selector(handleRouteStateChanged)
                                                  name:LSRouteSimulatorDidChangeNotification
                                                object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                              selector:@selector(handleRouteStateChanged)
                                                  name:LSRouteRecorderDidChangeNotification
                                                object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                              selector:@selector(handleAutoReturnTriggered)
                                                  name:LSAutoReturnDidTriggerNotification
                                                object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                              selector:@selector(handlePlusStateChanged)
                                                  name:LSQuickSlotsDidChangeNotification
                                                object:nil];

    [LSScheduler shared].actionHandler = ^(LSSchedule *schedule, BOOL isStart) {
        // A schedule is an explicit opt-in at its start time: it turns spoofing on
        // itself, so it must not be blocked by the master switch being off.
        if (isStart) {
            if (schedule.kind == LSScheduleKindLocation) {
                [LSPlusActions applyScheduledCoordinate:schedule.coordinate name:schedule.name];
            } else {
                LSRoutePlan *plan = [LSRoutePlan planFromArchive:schedule.routeArchive];
                if (plan) [LSPlusActions startRoutePlan:plan];
            }
        } else {
            [LSPlusActions stopSpoofing];
        }
    };
    if (![LSCrashGuard shouldSkipOptionalHooks]) {
        [[LSScheduler shared] activate];
        [[LSRouteRecorder shared] recoverInterruptedRecording];
        [[LSScheduler shared] takeNotice];
        [self installFloatingButtonIfNeeded];
    }
    self.installed = YES;
    }];
}

- (void)handleApplicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    [LSOverlayManager installSendEventHooks];
    if (![LSCrashGuard shouldSkipOptionalHooks]) [self installFloatingButtonIfNeeded];
}

- (void)handleApplicationDidBecomeActive:(NSNotification *)notification {
    (void)notification;
    [LSOverlayManager installSendEventHooks];
    if (![LSCrashGuard shouldSkipOptionalHooks]) {
        [self installFloatingButtonIfNeeded];
        [[LSScheduler shared] activate];
    }
    if (ls_pausedOnBackground) {
        ls_pausedOnBackground = NO;
        if ([[PersistenceManager shared] isSpoofingEnabled] && [LSRouteSimulator shared].isPaused) {
            [[LSRouteSimulator shared] resume];
        }
    }
    [LSOverlayManager syncFloatingButton];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [LSUpdateChecker checkForUpdatesAutomatically];
    });
}

- (void)handleApplicationDidEnterBackground:(NSNotification *)notification {
    (void)notification;
    [LSOverlayManager restoreMapPickerSessionState];
    [self.joystickView dismiss];
    LSClearSteering();
    LSQuickSlots *slots = [LSQuickSlots shared];
    if (slots.autoReturnEnabled && slots.autoReturnOnBackground &&
        ([[PersistenceManager shared] isSpoofingEnabled] || [LSRouteSimulator shared].isSimulating)) {
        [LSPlusActions stopSpoofing];
    } else if ([LSRouteSimulator shared].isSimulating && ![LSRouteSimulator shared].isPaused &&
               ![[PersistenceManager shared] keepRoutesMovingInBackground]) {
        [[LSRouteSimulator shared] pause];
        ls_pausedOnBackground = YES;
    }
}

- (void)handlePlusStateChanged {
    [LSOverlayManager syncFloatingButton];
}

- (void)handleRouteStateChanged {
    [LSOverlayManager syncFloatingButton];
}

- (void)handleAutoReturnTriggered {
    if (![LSQuickSlots shared].autoReturnEnabled) return;
    if ([[PersistenceManager shared] isSpoofingEnabled] || [LSRouteSimulator shared].isSimulating || LSIsSteering()) {
        [LSPlusActions stopSpoofing];
    }
}

- (void)installFloatingButtonIfNeeded {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self installFloatingButtonIfNeeded];
        });
        return;
    }
    UIWindow *window = LSOverlayKeyWindow();
    if (!window) return;
    if (![[PersistenceManager shared] showFloatingButton]) {
        [self.floatingButton removeFromSuperview];
        self.floatingButton = nil;
        [self.miniPlayer dismiss];
        return;
    }
    if (!self.floatingButton) {
        self.floatingButton = [[LSFloatingButton alloc] initWithFrame:CGRectZero];
        self.floatingButton.delegate = self;
        [window addSubview:self.floatingButton];
        [self.floatingButton applySavedPosition];
    } else if (self.floatingButton.superview != window) {
        [window addSubview:self.floatingButton];
        [self.floatingButton applySavedPosition];
    }
    [LSOverlayManager syncFloatingButton];
}

+ (void)syncFloatingButton {
    LSOverlayManager *manager = [self shared];
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [LSOverlayManager syncFloatingButton];
        });
        return;
    }
    if (!manager.floatingButton) {
        [manager installFloatingButtonIfNeeded];
        return;
    }
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    double progress = 0.0;
    if (simulator.isSimulating && simulator.totalDistance > 0.0) {
        progress = simulator.coveredDistance / simulator.totalDistance;
    }
    NSString *waiting = nil;
    if (simulator.isWaiting) {
        waiting = [NSString stringWithFormat:@"%@ %@", simulator.waitReason ?: @"Wait",
                   LSFormatDuration(simulator.remainingTime)];
    }
    LSRoutePlan *plan = simulator.plan;
    BOOL validRoute = simulator.isSimulating && plan.stops.count >= 2 &&
        CLLocationCoordinate2DIsValid(plan.stops.firstObject.coordinate) &&
        CLLocationCoordinate2DIsValid(plan.stops.lastObject.coordinate);
    manager.floatingButton.hasValidRoute = validRoute;
    manager.floatingButton.hasResumeCheckpoint = [[PersistenceManager shared] lastRouteCheckpoint] != nil;
    manager.floatingButton.hasLastLocation = [[PersistenceManager shared] recentLocations].count > 0;
    LSPlusSessionMode mode = [LSPlusActions currentSessionMode];
    [manager.floatingButton updateWithMode:mode
                                  progress:progress
                               isRecording:[LSRouteRecorder shared].isRecording
                               waitingText:waiting];
    [manager syncMiniPlayerWithMode:mode progress:progress waitingText:waiting];
}

- (void)syncMiniPlayerWithMode:(LSPlusSessionMode)mode
                      progress:(double)progress
                   waitingText:(nullable NSString *)waitingText {
    BOOL active = (mode == LSPlusSessionModeMoving || mode == LSPlusSessionModePaused);
    UIWindow *window = LSOverlayKeyWindow();
    if (!active || !window || ![[PersistenceManager shared] showFloatingButton]) {
        [self.miniPlayer dismiss];
        return;
    }
    if (!self.miniPlayer || self.miniPlayer.superview != window) {
        if (self.miniPlayer.superview == window) return;
        [self.miniPlayer removeFromSuperview];
        self.miniPlayer = [LSMiniPlayer showInWindow:window];
        if (ls_mapPickerVisible || ls_isPresentingMapPicker) {
            [self.miniPlayer dissolveForPickerOpen];
        }
    }
    double speedKmh = [LSRouteSimulator shared].currentSpeedMetersPerSecond * 3.6;
    [self.miniPlayer updateWithMode:mode progress:progress speedKmh:speedKmh waitingText:waitingText];
}

+ (void)syncFloatingButtonProgress {
    LSOverlayManager *manager = [self shared];
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [LSOverlayManager syncFloatingButtonProgress];
        });
        return;
    }
    LSFloatingButton *button = manager.floatingButton;
    if (!button) return;
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    double progress = (simulator.isSimulating && simulator.totalDistance > 0.0)
        ? simulator.coveredDistance / simulator.totalDistance : 0.0;
    NSString *waiting = simulator.isWaiting
        ? [NSString stringWithFormat:@"%@ %@", simulator.waitReason ?: @"Wait",
           LSFormatDuration(simulator.remainingTime)] : nil;
    [button updateProgress:progress waitingText:waiting];
    if (manager.miniPlayer && manager.miniPlayer.visible) {
        double speedKmh = [LSRouteSimulator shared].currentSpeedMetersPerSecond * 3.6;
        [manager.miniPlayer updateWithMode:[LSPlusActions currentSessionMode]
                                  progress:progress
                                  speedKmh:speedKmh
                               waitingText:waiting];
    }
}

#pragma mark - LSFloatingButtonDelegate

- (void)floatingButtonDidTapOpen:(LSFloatingButton *)button {
    (void)button;
    [LSOverlayManager presentMapPicker];
}

- (void)floatingButton:(LSFloatingButton *)button didSelectAction:(NSString *)action {
    (void)button;
    if ([action isEqualToString:@"open"]) {
        [LSOverlayManager presentMapPicker];
    } else if ([action isEqualToString:@"last"]) {
        [LSPlusActions applyLastLocation];
    } else if ([action isEqualToString:@"slower"]) {
        [LSPlusActions nudgeSpeed:-1];
    } else if ([action isEqualToString:@"faster"]) {
        [LSPlusActions nudgeSpeed:1];
    } else if ([action isEqualToString:@"pause"]) {
        [LSPlusActions togglePauseRoute];
    } else if ([action isEqualToString:@"hold"]) {
        [LSPlusActions holdHere];
    } else if ([action isEqualToString:@"resumeRoute"]) {
        [LSPlusActions resumeSavedRoute];
    } else if ([action isEqualToString:@"off"]) {
        [LSPlusActions stopSpoofing];
    } else if ([action isEqualToString:@"tuck"]) {
        [self.floatingButton setTucked:!self.floatingButton.isTucked animated:YES];
    } else if ([action isEqualToString:@"joystick"]) {
        [self showJoystick];
    } else if ([action isEqualToString:@"recordStart"]) {
        if (![[LSRouteRecorder shared] startRecording]) {
            [LSOverlayManager presentMapPicker];
        }
    } else if ([action isEqualToString:@"recordStop"]) {
        [[LSRouteRecorder shared] stopRecording];
    }
    [LSOverlayManager syncFloatingButton];
}

+ (void)showJoystick {
    [[self shared] showJoystick];
}

- (void)showJoystick {
    UIWindow *window = LSOverlayKeyWindow();
    if (!window) return;
    [self.joystickView dismiss];
    CLLocationCoordinate2D start = LSLastSteeringCoordinate();
    if (!CLLocationCoordinate2DIsValid(start)) {
        start = [LSRouteSimulator shared].isSimulating
            ? [LSRouteSimulator shared].currentCoordinate
            : [[PersistenceManager shared] spoofCoordinate];
    }
    if (!CLLocationCoordinate2DIsValid(start)) {
        CLLocation *real = LSLastRealLocation();
        start = real ? real.coordinate : kCLLocationCoordinate2DInvalid;
    }
    if (!CLLocationCoordinate2DIsValid(start)) return;
    [LSPlusActions applyCoordinate:start name:nil];
    self.joystickView = [LSJoystickView showInWindow:window atCoordinate:start delegate:self];
}

#pragma mark - LSJoystickViewDelegate

- (void)joystickView:(LSJoystickView *)view
      didSteerToCoordinate:(CLLocationCoordinate2D)coordinate
                   heading:(CLLocationDirection)heading
                     speed:(CLLocationSpeed)speedMetersPerSecond {
    (void)view;
    if (![[PersistenceManager shared] isSpoofingEnabled]) return;
    LSSetSteeringCoordinate(coordinate, heading, speedMetersPerSecond);
    PersistenceManager *store = [PersistenceManager shared];
    store.heading = heading;
    // Keep the stored coordinate in sync so releasing the stick never snaps back.
    static NSDate *lastPersist = nil;
    NSDate *now = [NSDate date];
    if (!lastPersist || [now timeIntervalSinceDate:lastPersist] >= 0.25) {
        lastPersist = now;
        [store setSpoofCoordinate:coordinate enabled:YES];
    }
    // 20 Hz steering updates must not post state notifications or reload the picker UI.
    [LSOverlayManager syncFloatingButtonProgress];
}

- (void)joystickViewDidClose:(LSJoystickView *)view {
    (void)view;
    CLLocationCoordinate2D finalCoordinate = LSLastSteeringCoordinate();
    LSClearSteering();
    self.joystickView = nil;
    if (CLLocationCoordinate2DIsValid(finalCoordinate)) {
        [LSPlusActions applyCoordinate:finalCoordinate name:nil];
    }
    [LSPlusActions notifyStateChanged];
}

- (void)presentMapPickerIfNeeded {
    if (ls_isPresentingMapPicker || ls_mapPickerVisible) {
        return;
    }

    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self presentMapPickerIfNeeded];
        });
        return;
    }

    UIViewController *hostController = LSHostTopViewController();
    if (!hostController || hostController.presentedViewController) {
        ls_threeFingerTriggered = NO;
        return;
    }

    LSAssertMainThread();
    ls_isPresentingMapPicker = YES;

    MapPickerViewController *mapPicker = [[MapPickerViewController alloc] init];
    mapPicker.modalPresentationStyle = UIModalPresentationPageSheet;

    if (@available(iOS 13.0, *)) {
        LSAppearancePreference pref = [[PersistenceManager shared] appearancePreference];
        if (pref == LSAppearancePreferenceDark) {
            mapPicker.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        } else if (pref == LSAppearancePreferenceLight) {
            mapPicker.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        } else {
            // System preference: let UIKit track live appearance changes.
            mapPicker.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
        }
    }

    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = mapPicker.sheetPresentationController;
        if (sheet) {
            sheet.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
            sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = 24.0;
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = YES;
            sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
        }
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kLSPresentationWatchdogInterval * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        LSAssertMainThread();
        if (ls_isPresentingMapPicker) {
            ls_isPresentingMapPicker = NO;
        }
    });

    [hostController presentViewController:mapPicker animated:YES completion:^{
        LSAssertMainThread();
        ls_isPresentingMapPicker = NO;
    }];
}

@end
