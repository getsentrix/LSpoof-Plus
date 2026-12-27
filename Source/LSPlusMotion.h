// LSpoof+ v2.5 — Shared Apple-native motion & tactile feedback tokens.
// Every animation and haptic in the tweak routes through this file so the
// interface has one consistent physical feel instead of ad-hoc springs.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Honors iOS Reduce Motion in one place for every component.
FOUNDATION_EXPORT BOOL LSMotionReduceMotion(void);

typedef NS_ENUM(NSInteger, LSMotionRole) {
    LSMotionRolePressIn = 0,   ///< Touch-down: short, uniform, crisp.
    LSMotionRolePressOut,      ///< Touch-up: gentle settle.
    LSMotionRoleSelection,     ///< Segmented control, tab, picker selection.
    LSMotionRoleReveal,        ///< Inline panels, suggestions, search unfold.
    LSMotionRolePanel,         ///< Sheet-level layout / tab transitions.
    LSMotionRoleDismiss,       ///< Closing popovers and temporary chrome.
    LSMotionRoleEmphasis       ///< Pin drop, floating button entry.
};

@interface LSPlusMotion : NSObject

+ (NSTimeInterval)durationForRole:(LSMotionRole)role;
+ (UIViewAnimationOptions)optionsForRole:(LSMotionRole)role;
+ (CGFloat)scaleForRole:(LSMotionRole)role;

/// Uniform press feedback used by all tactile buttons.
+ (void)pressDown:(UIView *)view;
+ (void)pressUp:(UIView *)view;

/// Animate with a role's timing. Always interruptible and allow user interaction.
+ (void)animateRole:(LSMotionRole)role
         animations:(void (^)(void))animations
         completion:(nullable void (^)(BOOL finished))completion;

+ (void)animateRole:(LSMotionRole)role
            options:(UIViewAnimationOptions)extraOptions
         animations:(void (^)(void))animations
         completion:(nullable void (^)(BOOL finished))completion;

/// Applies a role's scale/alpha transition, honoring Reduce Motion.
+ (void)transformView:(UIView *)view
                scale:(CGFloat)scale
                alpha:(CGFloat)alpha
                 role:(LSMotionRole)role
           completion:(nullable void (^)(BOOL finished))completion;

@end

@interface LSPlusHaptics : NSObject

/// Warm up the shared generators ahead of an interaction.
+ (void)prepare;

/// Discrete value change (segmented control, tab, slider detent).
+ (void)selection;
/// Light tap / button press.
+ (void)impactLight;
/// Medium tap / drag lift / throw.
+ (void)impactMedium;
/// Soft tap for Apple-style button press-down.
+ (void)impactSoft;
/// Commit succeeded (Save Settings, Start Route, Bookmark saved).
+ (void)success;
/// Validation failure (invalid coordinate, route not found).
+ (void)error;

@end

NS_ASSUME_NONNULL_END
