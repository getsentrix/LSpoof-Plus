// LSpoof+ v2.0.5 — Synthesizes Core Motion activity reports while spoofing is enabled
// so host apps report "Still / Walking / Driving" matching the simulated location.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LSMotionActivityHook : NSObject
+ (void)installHooks;
@end

NS_ASSUME_NONNULL_END
