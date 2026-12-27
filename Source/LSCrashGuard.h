// LSpoof+ v2.0.7 — Exception containment and diagnostics so a bad host delegate
// or optional hook can never abort the injected app.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LSCrashGuard : NSObject
+ (void)install;
+ (BOOL)shouldSkipOptionalHooks;
+ (void)markLaunchHealthy;
+ (void)markLaunchCrashed;
+ (BOOL)isComponentDisabled:(NSString *)component;
+ (void)disableComponent:(NSString *)component reason:(NSString *)reason;
+ (void)runComponent:(NSString *)component block:(void (^)(void))block;
+ (void)logException:(NSException *)exception component:(nullable NSString *)component;
@end

NS_ASSUME_NONNULL_END
