// LSpoof+ v2.0 — Overlay presentation, 3-finger shortcut and floating button host.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT UIWindow * _Nullable LSOverlayKeyWindow(void);

@interface LSOverlayManager : NSObject

+ (void)install;
+ (void)presentMapPicker;
+ (void)resetGestureTriggerState;
+ (void)setMapPickerVisible:(BOOL)visible;
+ (void)restoreMapPickerSessionState;
+ (void)syncFloatingButton;
+ (void)showJoystick;

@end

NS_ASSUME_NONNULL_END
