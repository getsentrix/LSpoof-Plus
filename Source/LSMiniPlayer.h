// LSpoof+ v2.0 — Compact route mini-player with swipe up/down speed control.
#import <UIKit/UIKit.h>
#import "LSFloatingButton.h"

NS_ASSUME_NONNULL_BEGIN

@interface LSMiniPlayer : UIView

@property (nonatomic, assign) BOOL visible;

+ (instancetype)showInWindow:(UIWindow *)window;
- (void)dismiss;
- (void)updateWithMode:(LSPlusSessionMode)mode
              progress:(double)progress
              speedKmh:(double)speedKmh
           waitingText:(nullable NSString *)waitingText;
- (void)dissolveForPickerOpen;
- (void)reappearAfterPickerClose;

@end

NS_ASSUME_NONNULL_END
