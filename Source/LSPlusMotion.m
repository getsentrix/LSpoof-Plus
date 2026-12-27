// LSpoof+ v2.5 — Shared Apple-native motion & tactile feedback tokens.
#import "LSPlusMotion.h"

BOOL LSMotionReduceMotion(void) {
    return UIAccessibilityIsReduceMotionEnabled();
}

@implementation LSPlusMotion

+ (NSTimeInterval)durationForRole:(LSMotionRole)role {
    if (LSMotionReduceMotion()) return 0.01;
    switch (role) {
        case LSMotionRolePressIn:    return 0.14;
        case LSMotionRolePressOut:   return 0.32;
        case LSMotionRoleSelection:  return 0.20;
        case LSMotionRoleReveal:     return 0.36;
        case LSMotionRolePanel:      return 0.46;
        case LSMotionRoleDismiss:    return 0.22;
        case LSMotionRoleEmphasis:   return 0.44;
    }
    return 0.25;
}

+ (UIViewAnimationOptions)optionsForRole:(LSMotionRole)role {
    UIViewAnimationOptions base = UIViewAnimationOptionBeginFromCurrentState |
                                  UIViewAnimationOptionAllowUserInteraction;
    switch (role) {
        case LSMotionRolePressIn:
        case LSMotionRoleSelection:
        case LSMotionRoleReveal:
        case LSMotionRolePressOut:
        case LSMotionRolePanel:
        case LSMotionRoleEmphasis:
            return base | UIViewAnimationOptionCurveEaseOut;
        case LSMotionRoleDismiss:
            return base | UIViewAnimationOptionCurveEaseIn;
    }
    return base | UIViewAnimationOptionCurveEaseOut;
}

+ (CGFloat)scaleForRole:(LSMotionRole)role {
    if (LSMotionReduceMotion()) return 1.0;
    switch (role) {
        case LSMotionRolePressIn:    return 0.950;
        case LSMotionRolePressOut:   return 1.000;
        case LSMotionRoleSelection:  return 0.970;
        case LSMotionRoleReveal:     return 0.940;
        case LSMotionRolePanel:      return 0.975;
        case LSMotionRoleDismiss:    return 0.950;
        case LSMotionRoleEmphasis:   return 0.900;
    }
    return 1.0;
}

+ (void)animateRole:(LSMotionRole)role
         animations:(void (^)(void))animations
         completion:(nullable void (^)(BOOL finished))completion {
    [self animateRole:role options:0 animations:animations completion:completion];
}

+ (void)animateRole:(LSMotionRole)role
            options:(UIViewAnimationOptions)extraOptions
         animations:(void (^)(void))animations
         completion:(nullable void (^)(BOOL finished))completion {
    NSTimeInterval duration = [self durationForRole:role];
    UIViewAnimationOptions options = [self optionsForRole:role] | extraOptions;

    if (LSMotionReduceMotion()) {
        [UIView animateWithDuration:duration delay:0 options:options animations:animations completion:completion];
        return;
    }

    // One expressive Apple-like spring family: crisp press-down and dismiss,
    // fluid 0.78–0.82 damped springs for reveals, pages and settles.
    CGFloat damping = 1.0;
    CGFloat velocity = 0.0;
    switch (role) {
        case LSMotionRolePressIn:
        case LSMotionRoleDismiss:
            damping = 1.0;
            velocity = 0.0;
            break;
        case LSMotionRolePressOut:
            damping = 0.78;
            velocity = 0.50;
            break;
        case LSMotionRoleSelection:
            damping = 0.82;
            velocity = 0.40;
            break;
        case LSMotionRoleReveal:
            damping = 0.80;
            velocity = 0.45;
            break;
        case LSMotionRolePanel:
            damping = 0.82;
            velocity = 0.40;
            break;
        case LSMotionRoleEmphasis:
            damping = 0.78;
            velocity = 0.60;
            break;
    }

    if (damping >= 1.0) {
        [UIView animateWithDuration:duration delay:0 options:options animations:animations completion:completion];
    } else {
        [UIView animateWithDuration:duration delay:0
             usingSpringWithDamping:damping initialSpringVelocity:velocity
                            options:options animations:animations completion:completion];
    }
}

+ (void)pressDown:(UIView *)view {
    if (!view) return;
    CGFloat scale = [self scaleForRole:LSMotionRolePressIn];
    [self animateRole:LSMotionRolePressIn animations:^{
        view.transform = CGAffineTransformMakeScale(scale, scale);
    } completion:nil];
}

+ (void)pressUp:(UIView *)view {
    if (!view) return;
    [self animateRole:LSMotionRolePressOut animations:^{
        view.transform = CGAffineTransformIdentity;
    } completion:nil];
}

+ (void)transformView:(UIView *)view
                scale:(CGFloat)scale
                alpha:(CGFloat)alpha
                 role:(LSMotionRole)role
           completion:(nullable void (^)(BOOL finished))completion {
    if (!view) {
        if (completion) completion(YES);
        return;
    }
    CGFloat resolvedScale = LSMotionReduceMotion() ? 1.0 : scale;
    [self animateRole:role animations:^{
        view.transform = CGAffineTransformMakeScale(resolvedScale, resolvedScale);
        view.alpha = alpha;
    } completion:completion];
}

@end

@implementation LSPlusHaptics

+ (UIImpactFeedbackGenerator *)sharedImpact:(UIImpactFeedbackStyle)style {
    static UIImpactFeedbackGenerator *light = nil;
    static UIImpactFeedbackGenerator *medium = nil;
    static UIImpactFeedbackGenerator *soft = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        light = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        medium = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        if (@available(iOS 13.0, *)) {
            soft = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft];
        } else {
            soft = light;
        }
    });
    switch (style) {
        case UIImpactFeedbackStyleMedium: return medium;
        case UIImpactFeedbackStyleSoft:   return soft;
        default:                          return light;
    }
}

+ (UISelectionFeedbackGenerator *)sharedSelection {
    static UISelectionFeedbackGenerator *generator = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        generator = [[UISelectionFeedbackGenerator alloc] init];
    });
    return generator;
}

+ (UINotificationFeedbackGenerator *)sharedNotification {
    static UINotificationFeedbackGenerator *generator = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        generator = [[UINotificationFeedbackGenerator alloc] init];
    });
    return generator;
}

+ (void)prepare {
    [[self sharedImpact:UIImpactFeedbackStyleSoft] prepare];
    [[self sharedImpact:UIImpactFeedbackStyleLight] prepare];
    [[self sharedSelection] prepare];
    [[self sharedNotification] prepare];
}

/// Avoids the double-buzz caused by firing the same style on touch-down and again in the action.
+ (BOOL)shouldFireToken:(const char *)token cooldown:(NSTimeInterval)cooldown {
    static NSMutableDictionary<NSString *, NSDate *> *lastFired = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        lastFired = [NSMutableDictionary dictionary];
    });
    NSString *key = [NSString stringWithUTF8String:token];
    NSDate *now = [NSDate date];
    @synchronized (lastFired) {
        NSDate *previous = lastFired[key];
        if (previous && [now timeIntervalSinceDate:previous] < cooldown) return NO;
        lastFired[key] = now;
    }
    return YES;
}

+ (void)selection {
    if (![self shouldFireToken:"selection" cooldown:0.04]) return;
    UISelectionFeedbackGenerator *gen = [self sharedSelection];
    [gen prepare];
    [gen selectionChanged];
}

+ (void)impactLight {
    if (![self shouldFireToken:"light" cooldown:0.07]) return;
    UIImpactFeedbackGenerator *gen = [self sharedImpact:UIImpactFeedbackStyleLight];
    [gen prepare];
    [gen impactOccurred];
}

+ (void)impactMedium {
    if (![self shouldFireToken:"medium" cooldown:0.07]) return;
    UIImpactFeedbackGenerator *gen = [self sharedImpact:UIImpactFeedbackStyleMedium];
    [gen prepare];
    [gen impactOccurred];
}

+ (void)impactSoft {
    if (![self shouldFireToken:"soft" cooldown:0.07]) return;
    UIImpactFeedbackGenerator *gen = [self sharedImpact:UIImpactFeedbackStyleSoft];
    [gen prepare];
    [gen impactOccurred];
}

+ (void)success {
    if (![self shouldFireToken:"success" cooldown:0.12]) return;
    UINotificationFeedbackGenerator *gen = [self sharedNotification];
    [gen prepare];
    [gen notificationOccurred:UINotificationFeedbackTypeSuccess];
}

+ (void)error {
    if (![self shouldFireToken:"error" cooldown:0.12]) return;
    UINotificationFeedbackGenerator *gen = [self sharedNotification];
    [gen prepare];
    [gen notificationOccurred:UINotificationFeedbackTypeError];
}

@end
