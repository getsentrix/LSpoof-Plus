// LSpoof+ v2.0.7 — Core Motion activity spoofing hook (exception-contained).
#import "LSMotionActivityHook.h"
#import "LocationSpoofer.h"
#import "PersistenceManager.h"
#import "RouteSimulator.h"
#import "LSHooking.h"
#import "LSCrashGuard.h"
#import <CoreMotion/CoreMotion.h>

static NSString * const kLSMotionComponent = @"motion-activity";

@interface LSFakeMotionActivity : CMMotionActivity
@property (nonatomic, assign) BOOL fakeStationary;
@property (nonatomic, assign) BOOL fakeWalking;
@property (nonatomic, assign) BOOL fakeRunning;
@property (nonatomic, assign) BOOL fakeAutomotive;
@property (nonatomic, assign) CMMotionActivityConfidence fakeConfidence;
@property (nonatomic, strong) NSDate *fakeStartDate;
@end

@implementation LSFakeMotionActivity
- (BOOL)stationary { return self.fakeStationary; }
- (BOOL)walking { return self.fakeWalking; }
- (BOOL)running { return self.fakeRunning; }
- (BOOL)automotive { return self.fakeAutomotive; }
- (BOOL)unknown { return !(self.fakeStationary || self.fakeWalking || self.fakeRunning || self.fakeAutomotive); }
- (CMMotionActivityConfidence)confidence { return self.fakeConfidence; }
- (NSDate *)startDate { return self.fakeStartDate ?: [NSDate date]; }
@end

typedef void (^LSMotionActivityHandler)(CMMotionActivity * _Nullable);
typedef void (^LSMotionActivityQueryHandler)(NSArray<CMMotionActivity *> * _Nullable, NSError * _Nullable);

@interface LSMotionRegistration : NSObject
@property (nonatomic, weak, nullable) CMMotionActivityManager *manager;
@property (nonatomic, weak, nullable) NSOperationQueue *queue;
@property (nonatomic, copy) LSMotionActivityHandler handler;
@end
@implementation LSMotionRegistration
@end

static NSMutableArray<LSMotionRegistration *> *ls_motionRegistrations = nil;
static NSTimer *ls_motionActivityTimer = nil;
static dispatch_once_t ls_motionOnceToken;

static void LSMotionEnsureTables(void) {
    dispatch_once(&ls_motionOnceToken, ^{
        ls_motionRegistrations = [NSMutableArray array];
    });
}

static CMMotionActivity * _Nullable LSMakeMotionActivity(void) {
    CMMotionActivity *result = nil;
    @try {
        LSFakeMotionActivity *activity = [[LSFakeMotionActivity alloc] init];
        activity.fakeConfidence = CMMotionActivityConfidenceHigh;
        activity.fakeStartDate = [NSDate date];

        BOOL stationary = YES, walking = NO, automotive = NO;
        LSRouteSimulator *simulator = [LSRouteSimulator shared];
        if (simulator.isSimulating && !simulator.isPaused) {
            double speed = simulator.currentSpeedMetersPerSecond;
            if (speed >= 2.0) { automotive = YES; stationary = NO; }
            else if (speed > 0.1) { walking = YES; stationary = NO; }
        } else if (LSIsSteering()) {
            double speed = LSLastSteeringSpeed();
            if (speed >= 2.0) { automotive = YES; stationary = NO; }
            else if (speed > 0.1) { walking = YES; stationary = NO; }
        }
        activity.fakeStationary = stationary;
        activity.fakeWalking = walking;
        activity.fakeAutomotive = automotive;
        result = activity;
    } @catch (NSException *exception) {
        [LSCrashGuard logException:exception component:kLSMotionComponent];
    }
    return result;
}

static void LSBroadcastSyntheticActivity(void) {
    [LSCrashGuard runComponent:kLSMotionComponent block:^{
        if (!LSIsSpoofingActive()) return;
        CMMotionActivity *activity = LSMakeMotionActivity();
        if (!activity) return;
        NSArray *registrations = [ls_motionRegistrations copy];
        for (LSMotionRegistration *reg in registrations) {
            LSMotionActivityHandler handler = reg.handler;
            NSOperationQueue *queue = reg.queue;
            if (queue) {
                [queue addOperationWithBlock:^{
                    [LSCrashGuard runComponent:kLSMotionComponent block:^{ handler(activity); }];
                }];
            } else {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [LSCrashGuard runComponent:kLSMotionComponent block:^{ handler(activity); }];
                });
            }
        }
    }];
}

static void LSMotionStartTimer(void) {
    if (ls_motionActivityTimer) return;
    ls_motionActivityTimer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        [LSCrashGuard runComponent:kLSMotionComponent block:^{
            // Prune dead managers and cap the registration list.
            NSMutableArray *live = [NSMutableArray array];
            for (LSMotionRegistration *reg in ls_motionRegistrations) {
                if (reg.manager != nil && reg.handler != nil) [live addObject:reg];
            }
            if (live.count > 8) {
                [live removeObjectsInRange:NSMakeRange(8, live.count - 8)];
            }
            ls_motionRegistrations = live;

            if (!LSIsSpoofingActive() || live.count == 0) {
                [timer invalidate];
                ls_motionActivityTimer = nil;
                return;
            }
            LSBroadcastSyntheticActivity();
        }];
    }];
    [[NSRunLoop mainRunLoop] addTimer:ls_motionActivityTimer forMode:NSRunLoopCommonModes];
}

@interface CMMotionActivityManager (LSHooks)
- (void)lsp_startActivityUpdatesToQueue:(NSOperationQueue *)queue withHandler:(LSMotionActivityHandler)handler;
- (void)lsp_stopActivityUpdates;
- (void)lsp_queryActivityStartingFromDate:(NSDate *)start
                                   toDate:(NSDate *)end
                                  toQueue:(NSOperationQueue *)queue
                              withHandler:(LSMotionActivityQueryHandler)handler;
@end

@implementation CMMotionActivityManager (LSHooks)

- (void)lsp_startActivityUpdatesToQueue:(NSOperationQueue *)queue withHandler:(LSMotionActivityHandler)handler {
    if ([LSCrashGuard isComponentDisabled:kLSMotionComponent] || !handler) {
        [self lsp_startActivityUpdatesToQueue:queue withHandler:handler];
        return;
    }
    [LSCrashGuard runComponent:kLSMotionComponent block:^{
        LSMotionEnsureTables();
        LSMotionRegistration *reg = [[LSMotionRegistration alloc] init];
        reg.manager = self;
        reg.queue = queue;
        reg.handler = handler;
        [ls_motionRegistrations addObject:reg];

        LSMotionActivityHandler wrapped = ^(CMMotionActivity *activity) {
            [LSCrashGuard runComponent:kLSMotionComponent block:^{
                if (LSIsSpoofingActive()) {
                    CMMotionActivity *fake = LSMakeMotionActivity();
                    handler(fake ?: activity);
                } else {
                    handler(activity);
                }
            }];
        };
        [self lsp_startActivityUpdatesToQueue:queue withHandler:wrapped];
        if (LSIsSpoofingActive()) {
            LSMotionStartTimer();
            LSBroadcastSyntheticActivity();
        }
    }];
}

- (void)lsp_stopActivityUpdates {
    [LSCrashGuard runComponent:kLSMotionComponent block:^{
        LSMotionEnsureTables();
        [ls_motionRegistrations removeAllObjects];
        [self lsp_stopActivityUpdates];
    }];
}

- (void)lsp_queryActivityStartingFromDate:(NSDate *)start
                                   toDate:(NSDate *)end
                                  toQueue:(NSOperationQueue *)queue
                              withHandler:(LSMotionActivityQueryHandler)handler {
    if ([LSCrashGuard isComponentDisabled:kLSMotionComponent] || !LSIsSpoofingActive() || !handler) {
        [self lsp_queryActivityStartingFromDate:start toDate:end toQueue:queue withHandler:handler];
        return;
    }
    [LSCrashGuard runComponent:kLSMotionComponent block:^{
        CMMotionActivity *fake = LSMakeMotionActivity();
        if (!fake) {
            [self lsp_queryActivityStartingFromDate:start toDate:end toQueue:queue withHandler:handler];
            return;
        }
        NSArray *activities = @[fake];
        if (queue) [queue addOperationWithBlock:^{
            [LSCrashGuard runComponent:kLSMotionComponent block:^{ handler(activities, nil); }];
        }];
        else handler(activities, nil);
    }];
}

@end

@implementation LSMotionActivityHook

+ (void)installHooks {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        [LSCrashGuard runComponent:kLSMotionComponent block:^{
            if (![NSThread isMainThread]) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self installHooks];
                });
                return;
            }
            Class cls = NSClassFromString(@"CMMotionActivityManager");
            if (!cls) return;
            LSExchangeInstanceMethodsOnce(cls, @selector(startActivityUpdatesToQueue:withHandler:),
                                          @selector(lsp_startActivityUpdatesToQueue:withHandler:));
            LSExchangeInstanceMethodsOnce(cls, @selector(stopActivityUpdates),
                                          @selector(lsp_stopActivityUpdates));
            LSExchangeInstanceMethodsOnce(cls, @selector(queryActivityStartingFromDate:toDate:toQueue:withHandler:),
                                          @selector(lsp_queryActivityStartingFromDate:toDate:toQueue:withHandler:));
        }];
    });
}

@end
