// LSpoof+ v2.0 — Draggable neumorphic floating status button.
#import "LSFloatingButton.h"
#import "PersistenceManager.h"
#import "LSQuickSlots.h"
#import "LSRouteRecorder.h"
#import "LSPlusUnits.h"
#import "LSPlusMotion.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static const CGFloat kLSButtonSize = 56.0;
static const CGFloat kLSTuckedWidth = 14.0;
static const CGFloat kLSTuckedHeight = 76.0;
static const CGFloat kLSMenuWidth = 236.0;

@interface LSPlusMenuButton : UIButton
@property (nonatomic, copy) NSString *actionIdentifier;
@end
@implementation LSPlusMenuButton
@end

@interface LSFloatingButton ()
@property (nonatomic, strong) UIView *discView;
@property (nonatomic, strong) UIImageView *glyphView;
@property (nonatomic, strong) CAShapeLayer *progressLayer;
@property (nonatomic, strong) UIView *recordDot;
@property (nonatomic, strong) UILabel *waitingLabel;
@property (nonatomic, strong) UIView *menuContainer;
@property (nonatomic, strong) UIButton *dismissButton;
@property (nonatomic, strong) UIPanGestureRecognizer *panGesture;
@property (nonatomic, assign) CGPoint dragStartCenter;
@property (nonatomic, assign) LSPlusSessionMode mode;
@property (nonatomic, assign) double progress;
@property (nonatomic, assign) BOOL isRecording;
@property (nonatomic, copy, nullable) NSString *waitingText;
@property (nonatomic, assign) BOOL isTucked;
@property (nonatomic, assign) BOOL isMenuOpen;
@property (nonatomic, assign) BOOL isLifted;
@property (nonatomic, assign) BOOL isPressed;
@property (nonatomic, assign) BOOL isGhost;
@property (nonatomic, assign) BOOL isLeaving;
@property (nonatomic, strong) NSTimer *dimTimer;
@property (nonatomic, copy, nullable) NSString *lastStyleSignature;
@property (nonatomic, copy, nullable) NSString *lastMenuSignature;
- (void)showMenuAnimated:(BOOL)animated;
- (void)closeMenuImmediately;
- (NSString *)menuSignature;
@end

@implementation LSFloatingButton

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:CGRectMake(0, 0, kLSButtonSize, kLSButtonSize)];
    if (self) {
        _mode = LSPlusSessionModeOff;
        [self buildInterface];
        [self installGestures];
        [self applySavedPosition];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleQuickSlotsChanged)
                                                     name:LSQuickSlotsDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildInterface {
    self.backgroundColor = UIColor.clearColor;
    self.layer.cornerRadius = kLSButtonSize / 2.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = NO;

    self.progressLayer = [CAShapeLayer layer];
    self.progressLayer.fillColor = UIColor.clearColor.CGColor;
    self.progressLayer.lineWidth = 3.0;
    self.progressLayer.lineCap = kCALineCapRound;
    self.progressLayer.strokeEnd = 0.0;
    [self.layer addSublayer:self.progressLayer];

    self.discView = [[UIView alloc] initWithFrame:self.bounds];
    self.discView.translatesAutoresizingMaskIntoConstraints = NO;
    self.discView.layer.cornerRadius = (kLSButtonSize - 8.0) / 2.0;
    self.discView.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:self.discView];
    [NSLayoutConstraint activateConstraints:@[
        [self.discView.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [self.discView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [self.discView.widthAnchor constraintEqualToConstant:kLSButtonSize - 8.0],
        [self.discView.heightAnchor constraintEqualToConstant:kLSButtonSize - 8.0]
    ]];

    self.glyphView = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.glyphView.translatesAutoresizingMaskIntoConstraints = NO;
    self.glyphView.contentMode = UIViewContentModeScaleAspectFit;
    [self.discView addSubview:self.glyphView];
    [NSLayoutConstraint activateConstraints:@[
        [self.glyphView.centerXAnchor constraintEqualToAnchor:self.discView.centerXAnchor],
        [self.glyphView.centerYAnchor constraintEqualToAnchor:self.discView.centerYAnchor],
        [self.glyphView.widthAnchor constraintEqualToConstant:22.0],
        [self.glyphView.heightAnchor constraintEqualToConstant:22.0]
    ]];

    self.recordDot = [[UIView alloc] initWithFrame:CGRectZero];
    self.recordDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.recordDot.backgroundColor = UIColor.systemRedColor;
    self.recordDot.layer.cornerRadius = 4.5;
    self.recordDot.layer.borderWidth = 1.5;
    self.recordDot.layer.borderColor = UIColor.whiteColor.CGColor;
    self.recordDot.hidden = YES;
    [self addSubview:self.recordDot];
    [NSLayoutConstraint activateConstraints:@[
        [self.recordDot.topAnchor constraintEqualToAnchor:self.discView.topAnchor constant:2.0],
        [self.recordDot.trailingAnchor constraintEqualToAnchor:self.discView.trailingAnchor constant:2.0],
        [self.recordDot.widthAnchor constraintEqualToConstant:9.0],
        [self.recordDot.heightAnchor constraintEqualToConstant:9.0]
    ]];

    self.waitingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.waitingLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.waitingLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
    self.waitingLabel.textColor = UIColor.whiteColor;
    self.waitingLabel.backgroundColor = UIColor.systemOrangeColor;
    self.waitingLabel.layer.cornerRadius = 9.0;
    self.waitingLabel.clipsToBounds = YES;
    self.waitingLabel.textAlignment = NSTextAlignmentCenter;
    self.waitingLabel.hidden = YES;
    [self addSubview:self.waitingLabel];
    [NSLayoutConstraint activateConstraints:@[
        [self.waitingLabel.topAnchor constraintEqualToAnchor:self.bottomAnchor constant:2.0],
        [self.waitingLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [self.waitingLabel.heightAnchor constraintEqualToConstant:18.0]
    ]];

    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self refreshStyle];
}

- (BOOL)isDark {
    return [[PersistenceManager shared] isEffectiveDarkMode];
}

- (NSString *)styleSignatureForDark:(BOOL)dark {
    return [NSString stringWithFormat:@"%d-%ld-%d-%@", dark, (long)self.mode,
            self.isRecording, self.waitingText ?: @""];
}

- (void)refreshStyle {
    BOOL dark = [self isDark];
    NSString *signature = [self styleSignatureForDark:dark];
    if ([signature isEqualToString:self.lastStyleSignature]) return;
    self.lastStyleSignature = signature;

    UIColor *surface = dark ? [UIColor colorWithWhite:0.16 alpha:0.94] : [UIColor colorWithWhite:0.96 alpha:0.94];
    self.discView.backgroundColor = surface;
    self.discView.layer.shadowColor = (dark ? UIColor.blackColor : [UIColor colorWithWhite:0.0 alpha:0.16]).CGColor;
    self.discView.layer.shadowOpacity = dark ? 0.45 : 0.16;
    self.discView.layer.shadowRadius = 10.0;
    self.discView.layer.shadowOffset = CGSizeMake(0, 3.0);
    self.discView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.discView.bounds
                                                                cornerRadius:self.discView.layer.cornerRadius].CGPath;
    self.discView.layer.borderWidth = 0.5;
    self.discView.layer.borderColor = (dark ? [UIColor colorWithWhite:1.0 alpha:0.10]
                                            : [UIColor colorWithWhite:0.0 alpha:0.06]).CGColor;

    UIColor *tint = UIColor.systemBlueColor;
    // Keep the glyph constant so the open-menu icon never morphs when the joystick or route state changes;
    // state is conveyed by tint and the progress ring.
    NSString *symbol = @"mappin.circle.fill";
    switch (self.mode) {
        case LSPlusSessionModeHolding:
            tint = UIColor.systemIndigoColor;
            break;
        case LSPlusSessionModeMoving:
            tint = UIColor.systemGreenColor;
            break;
        case LSPlusSessionModePaused:
            tint = UIColor.systemOrangeColor;
            break;
        default:
            tint = dark ? UIColor.secondaryLabelColor : [UIColor colorWithWhite:0.45 alpha:1.0];
            break;
    }
    self.discView.backgroundColor = (self.mode == LSPlusSessionModeOff) ? surface : [tint colorWithAlphaComponent:0.20];
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIFontWeightSemibold];
    self.glyphView.image = [UIImage systemImageNamed:symbol withConfiguration:config] ?: [UIImage systemImageNamed:@"mappin"];
    self.glyphView.tintColor = tint;
    self.progressLayer.strokeColor = tint.CGColor;
    self.recordDot.hidden = !self.isRecording || self.isTucked;
    self.waitingLabel.hidden = self.waitingText.length == 0 || self.isTucked;
    self.waitingLabel.text = self.waitingText;
    self.accessibilityLabel = [self accessibilityLabelForCurrentMode];
}

- (NSString *)accessibilityLabelForCurrentMode {
    switch (self.mode) {
        case LSPlusSessionModeHolding: return @"LSpoof+ holding location. Tap to open, hold for quick actions.";
        case LSPlusSessionModeMoving: return @"LSpoof+ route moving. Tap to open, hold for quick actions.";
        case LSPlusSessionModePaused: return @"LSpoof+ route paused. Tap to open, hold for quick actions.";
        default: return @"LSpoof+ off. Tap to open, hold for quick actions.";
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.isTucked) {
        // The 14pt edge bar must never show the 48pt disc, progress arc or badges.
        self.clipsToBounds = YES;
        self.progressLayer.path = NULL;
        self.progressLayer.opacity = 0.0;
        self.discView.alpha = 0.0;
        self.glyphView.alpha = 0.0;
        self.waitingLabel.alpha = 0.0;
        self.recordDot.hidden = YES;
        return;
    }
    self.clipsToBounds = NO;
    CGFloat diameter = kLSButtonSize;
    UIBezierPath *ringPath = [UIBezierPath bezierPathWithArcCenter:CGPointMake(diameter / 2.0, diameter / 2.0)
                                                           radius:(diameter - 5.0) / 2.0
                                                       startAngle:-M_PI / 2.0
                                                         endAngle:3.0 * M_PI / 2.0
                                                        clockwise:YES];
    self.progressLayer.path = ringPath.CGPath;
    self.progressLayer.frame = self.bounds;
    self.progressLayer.strokeEnd = fmax(0.0, fmin(1.0, self.progress));
    if (self.discView.bounds.size.width > 0 && self.discView.bounds.size.height > 0) {
        self.discView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.discView.bounds
                                                                    cornerRadius:self.discView.layer.cornerRadius].CGPath;
    }
}

- (void)updateWithMode:(LSPlusSessionMode)mode
              progress:(double)progress
           isRecording:(BOOL)isRecording
           waitingText:(NSString *)waitingText {
    NSString *waiting = [waitingText copy];
    BOOL stateChanged = (self.mode != mode || self.isRecording != isRecording ||
                         ![(self.waitingText ?: @"") isEqualToString:(waiting ?: @"")]);
    self.mode = mode;
    self.progress = progress;
    self.isRecording = isRecording;
    self.waitingText = waiting;
    if (stateChanged) [self refreshStyle];
    [self setNeedsLayout];
    if (self.isMenuOpen) [self buildMenu];
}

- (void)updateProgress:(double)progress waitingText:(nullable NSString *)waitingText {
    NSString *waiting = [waitingText copy];
    BOOL waitingChanged = ![(self.waitingText ?: @"") isEqualToString:(waiting ?: @"")];
    self.progress = progress;
    if (waitingChanged) {
        self.waitingText = waiting;
        self.waitingLabel.text = waiting;
        self.waitingLabel.hidden = waiting.length == 0;
        self.lastStyleSignature = nil;
    }
    [self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    self.lastStyleSignature = nil;
    [self refreshStyle];
}

#pragma mark - Natural chrome animations

- (BOOL)reduceMotion {
    return LSMotionReduceMotion();
}

- (void)startJiggle {
    // Retired: a continuously jiggling icon reads as a toy rather than native iOS chrome.
}

- (void)stopJiggle {
    [self.discView.layer removeAnimationForKey:@"LSIconJiggle"];
}

- (void)animateChrome {
    CGFloat alpha = self.isLeaving ? 0.0 : (self.isGhost ? 0.68 : 1.0);
    LSMotionRole role = self.isLeaving ? LSMotionRoleDismiss :
                        (self.isLifted || self.isPressed ? LSMotionRolePressIn : LSMotionRolePressOut);
    if (self.isTucked) {
        // Never let chrome animations reveal the disc across the tucked edge bar.
        [LSPlusMotion animateRole:role animations:^{
            self.alpha = alpha;
        } completion:nil];
        return;
    }
    CGFloat scale = self.isLeaving ? 1.08 :
                    (self.isLifted ? 1.10 : (self.isPressed ? 0.95 : 1.0));
    BOOL dark = [self isDark];
    self.discView.layer.shadowOpacity = self.isLifted ? (dark ? 0.55 : 0.24)
                                       : (self.isGhost ? 0.08 : (dark ? 0.45 : 0.16));
    self.discView.layer.shadowRadius = self.isLifted ? 14.0 : 8.0;
    self.progressLayer.opacity = alpha;
    if (LSMotionReduceMotion()) scale = 1.0;
    [LSPlusMotion animateRole:role animations:^{
        self.transform = CGAffineTransformMakeScale(scale, scale);
        self.discView.alpha = alpha;
    } completion:nil];
}

- (void)scheduleDim {
    [self.dimTimer invalidate];
    self.dimTimer = nil;
    if (self.isMenuOpen || self.isLifted || self.isPressed || self.isLeaving || self.isTucked ||
        UIAccessibilityIsVoiceOverRunning()) return;
    __weak typeof(self) weakSelf = self;
    self.dimTimer = [NSTimer scheduledTimerWithTimeInterval:4.0 repeats:NO block:^(NSTimer *timer) {
        (void)timer;
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.isMenuOpen || strongSelf.isLifted || strongSelf.isPressed || strongSelf.isLeaving) return;
        strongSelf.isGhost = YES;
        [strongSelf animateChrome];
    }];
}

- (void)dissolveForPickerOpen {
    [self.dimTimer invalidate];
    self.dimTimer = nil;
    self.isGhost = NO;
    self.isLeaving = YES;
    [self animateChrome];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf.delegate floatingButtonDidTapOpen:weakSelf];
    });
}

- (void)reappearAfterPickerClose {
    self.isLeaving = NO;
    self.isPressed = NO;
    self.isLifted = NO;
    self.isGhost = NO;
    [self stopJiggle];
    [self animateChrome];
    [self scheduleDim];
}

#pragma mark - Gestures

- (void)installGestures {
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap)];
    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    longPress.minimumPressDuration = 0.45;
    self.panGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [tap requireGestureRecognizerToFail:longPress];
    self.exclusiveTouch = YES;

    [self addGestureRecognizer:tap];
    [self addGestureRecognizer:longPress];
    [self addGestureRecognizer:self.panGesture];
}

- (void)handleTap {
    [LSPlusHaptics impactLight];
    [self.dimTimer invalidate];
    self.dimTimer = nil;
    self.isGhost = NO;
    if (self.isMenuOpen) {
        [self closeMenu];
        return;
    }
    if (self.isTucked) {
        [self setTucked:NO animated:YES];
        [self animateChrome];
        [self scheduleDim];
        return;
    }
    [self dissolveForPickerOpen];
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [LSPlusHaptics impactMedium];
        [self.dimTimer invalidate];
        self.dimTimer = nil;
        self.isGhost = NO;
        self.isLifted = YES;
        [self animateChrome];
        if (self.isMenuOpen) [self closeMenu];
        else [self showMenu];
    }
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    UIView *superview = self.superview;
    if (!superview) return;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self.dimTimer invalidate];
        self.dimTimer = nil;
        self.isGhost = NO;
        self.isLifted = YES;
        [LSPlusHaptics impactMedium];
        [self closeMenu];
        [self animateChrome];
        self.dragStartCenter = self.center;
    } else if (gesture.state == UIGestureRecognizerStateChanged) {
        CGPoint translation = [gesture translationInView:superview];
        CGPoint center = CGPointMake(self.dragStartCenter.x + translation.x,
                                     self.dragStartCenter.y + translation.y);
        CGFloat halfW = (self.isTucked ? kLSTuckedWidth : kLSButtonSize) / 2.0 + 4.0;
        CGFloat halfH = (self.isTucked ? kLSTuckedHeight : kLSButtonSize) / 2.0 + 4.0;
        center.x = fmax(halfW, fmin(superview.bounds.size.width - halfW, center.x));
        center.y = fmax(halfH + 44.0, fmin(superview.bounds.size.height - halfH - 20.0, center.y));
        self.center = center;
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled) {
        CGPoint velocity = [gesture velocityInView:superview];
        BOOL flingLeft = velocity.x < -650.0 || (velocity.x < -150.0 && self.center.x < superview.bounds.size.width * 0.16);
        BOOL flingRight = velocity.x > 650.0 || (velocity.x > 150.0 && self.center.x > superview.bounds.size.width * 0.84);
        if (flingLeft || flingRight) {
            [self setTucked:!self.isTucked animated:YES];
        }
        self.isLifted = NO;
        // Apple-style spring snap to the safest resting spot where the finger let go.
        CGPoint rest = self.center;
        rest.x = [self clampedXForCenterX:rest.x inSuperview:superview];
        [LSPlusMotion animateRole:LSMotionRolePanel animations:^{
            self.center = rest;
        } completion:nil];
        [self animateChrome];
        [self persistPosition];
        [self scheduleDim];
    }
}

- (void)persistPosition {
    UIView *superview = self.superview;
    if (!superview || superview.bounds.size.width <= 0 || superview.bounds.size.height <= 0) return;
    PersistenceManager *store = [PersistenceManager shared];
    store.floatingButtonX = self.center.x / superview.bounds.size.width;
    store.floatingButtonY = self.center.y / superview.bounds.size.height;
}

- (void)applySavedPosition {
    UIView *superview = self.superview;
    if (!superview || superview.bounds.size.width <= 0 || superview.bounds.size.height <= 0) return;
    PersistenceManager *store = [PersistenceManager shared];
    CGFloat x = fmax(0.06, fmin(0.94, store.floatingButtonX));
    CGFloat y = fmax(0.10, fmin(0.90, store.floatingButtonY));
    CGPoint center = CGPointMake(x * superview.bounds.size.width, y * superview.bounds.size.height);
    [self setTucked:store.floatingButtonTucked animated:NO];
    center.x = [self clampedXForCenterX:center.x inSuperview:superview];
    self.center = center;
}

- (CGFloat)clampedXForCenterX:(CGFloat)x inSuperview:(UIView *)superview {
    CGFloat halfW = (self.isTucked ? kLSTuckedWidth : kLSButtonSize) / 2.0 + 4.0;
    if (self.isTucked) {
        return x < superview.bounds.size.width / 2.0 ? halfW : superview.bounds.size.width - halfW;
    }
    return fmax(halfW, fmin(superview.bounds.size.width - halfW, x));
}

- (void)setTucked:(BOOL)tucked animated:(BOOL)animated {
    self.isTucked = tucked;
    [[PersistenceManager shared] setFloatingButtonTucked:tucked];
    CGRect targetBounds = CGRectMake(0, 0,
                                     tucked ? kLSTuckedWidth : kLSButtonSize,
                                     tucked ? kLSTuckedHeight : kLSButtonSize);
    void (^apply)(void) = ^{
        self.bounds = targetBounds;
        self.clipsToBounds = tucked;
        self.alpha = 1.0;
        self.layer.cornerRadius = targetBounds.size.width / 2.0;
        self.discView.layer.cornerRadius = tucked ? 6.0 : (kLSButtonSize - 8.0) / 2.0;
        self.discView.alpha = tucked ? 0.0 : 1.0;
        self.glyphView.alpha = tucked ? 0.0 : 1.0;
        self.waitingLabel.alpha = tucked ? 0.0 : 1.0;
        self.recordDot.hidden = !self.isRecording || tucked;
        self.progressLayer.opacity = tucked ? 0.0 : 1.0;
        self.backgroundColor = tucked ? ([self isDark] ? UIColor.systemIndigoColor : UIColor.systemBlueColor) : UIColor.clearColor;
        if (self.superview) {
            CGPoint center = self.center;
            center.x = [self clampedXForCenterX:center.x inSuperview:self.superview];
            self.center = center;
        }
        [self setNeedsLayout];
    };
    if (animated) {
        [LSPlusMotion animateRole:LSMotionRoleReveal animations:apply completion:nil];
    } else {
        apply();
    }
}

#pragma mark - Quick actions menu

- (void)showMenu {
    [self showMenuAnimated:YES];
}

- (void)showMenuAnimated:(BOOL)animated {
    UIView *window = self.superview;
    if (!window) return;
    [self closeMenuImmediately];

    UIButton *dismiss = [UIButton buttonWithType:UIButtonTypeCustom];
    dismiss.translatesAutoresizingMaskIntoConstraints = NO;
    dismiss.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.08];
    [dismiss addTarget:self action:@selector(closeMenu) forControlEvents:UIControlEventTouchUpInside];
    [window addSubview:dismiss];
    self.dismissButton = dismiss;
    [NSLayoutConstraint activateConstraints:@[
        [dismiss.topAnchor constraintEqualToAnchor:window.topAnchor],
        [dismiss.leadingAnchor constraintEqualToAnchor:window.leadingAnchor],
        [dismiss.trailingAnchor constraintEqualToAnchor:window.trailingAnchor],
        [dismiss.bottomAnchor constraintEqualToAnchor:window.bottomAnchor]
    ]];

    UIView *menu = [[UIView alloc] initWithFrame:CGRectZero];
    menu.translatesAutoresizingMaskIntoConstraints = NO;
    BOOL dark = [self isDark];
    menu.backgroundColor = dark ? [UIColor colorWithWhite:0.14 alpha:0.97] : [UIColor colorWithWhite:0.97 alpha:0.97];
    menu.layer.cornerRadius = 22.0;
    menu.layer.cornerCurve = kCACornerCurveContinuous;
    menu.layer.shadowColor = UIColor.blackColor.CGColor;
    menu.layer.shadowOpacity = dark ? 0.42 : 0.18;
    menu.layer.shadowRadius = 18.0;
    menu.layer.shadowOffset = CGSizeMake(0, 8.0);
    menu.layer.borderWidth = 0.5;
    menu.layer.borderColor = (dark ? [UIColor colorWithWhite:1.0 alpha:0.10]
                                   : [UIColor colorWithWhite:0.0 alpha:0.06]).CGColor;
    [window addSubview:menu];
    self.menuContainer = menu;

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"LSpoof+ Quick Actions";
    title.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold];
    title.textColor = UIColor.secondaryLabelColor;
    [menu addSubview:title];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 4.0;
    [menu addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:menu.topAnchor constant:16.0],
        [title.leadingAnchor constraintEqualToAnchor:menu.leadingAnchor constant:18.0],
        [stack.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:10.0],
        [stack.leadingAnchor constraintEqualToAnchor:menu.leadingAnchor constant:10.0],
        [stack.trailingAnchor constraintEqualToAnchor:menu.trailingAnchor constant:-10.0],
        [stack.bottomAnchor constraintEqualToAnchor:menu.bottomAnchor constant:-12.0]
    ]];

    NSArray<NSArray<NSString *> *> *items = [self menuItems];
    NSUInteger headerCount = 0;
    for (NSArray<NSString *> *item in items) {
        NSString *action = item[0];
        if ([action isEqualToString:@"joystick"] || [action isEqualToString:@"open"]) {
            UILabel *header = [[UILabel alloc] init];
            header.text = [action isEqualToString:@"joystick"] ? @"MOVE BY HAND" : @"PICKER";
            header.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold];
            header.textColor = UIColor.tertiaryLabelColor;
            header.translatesAutoresizingMaskIntoConstraints = NO;
            [stack addArrangedSubview:header];
            [NSLayoutConstraint activateConstraints:@[[header.heightAnchor constraintEqualToConstant:20.0]]];
            headerCount += 1;
        }
        LSPlusMenuButton *button = [LSPlusMenuButton buttonWithType:UIButtonTypeSystem];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        button.actionIdentifier = action;
        [button setTitle:item[1] forState:UIControlStateNormal];
        [button setImage:[UIImage systemImageNamed:item[2]] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        button.contentEdgeInsets = UIEdgeInsetsMake(10.0, 12.0, 10.0, 12.0);
        button.imageEdgeInsets = UIEdgeInsetsMake(0, 0, 0, 12.0);
        button.tintColor = [action isEqualToString:@"off"] ? UIColor.systemRedColor : UIColor.labelColor;
        button.tag = 8801;
        [button addTarget:self action:@selector(handleMenuButton:) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:button];
        [NSLayoutConstraint activateConstraints:@[[button.heightAnchor constraintEqualToConstant:44.0]]];
    }

    // Position menu above the button when there is room, otherwise below.
    CGFloat menuHeight = 66.0 + items.count * 48.0 + headerCount * 24.0;
    menu.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, kLSMenuWidth, menuHeight)
                                                        cornerRadius:22.0].CGPath;
    BOOL above = self.frame.origin.y > menuHeight + 70.0;
    CGFloat maxX = window.bounds.size.width - kLSMenuWidth - 12.0;
    CGFloat menuX = fmax(12.0, fmin(maxX, self.center.x - kLSMenuWidth / 2.0));
    NSLayoutConstraint *verticalConstraint = above
        ? [menu.bottomAnchor constraintEqualToAnchor:self.topAnchor constant:-10.0]
        : [menu.topAnchor constraintEqualToAnchor:self.bottomAnchor constant:10.0];
    [NSLayoutConstraint activateConstraints:@[
        [menu.widthAnchor constraintEqualToConstant:kLSMenuWidth],
        [menu.leadingAnchor constraintEqualToAnchor:window.leadingAnchor constant:menuX],
        verticalConstraint
    ]];

    self.isMenuOpen = YES;
    self.lastMenuSignature = [self menuSignature];
    if (!animated || LSMotionReduceMotion()) {
        menu.alpha = 1.0;
    } else {
        menu.alpha = 0.0;
        menu.transform = CGAffineTransformMakeScale(0.92, 0.92);
        [LSPlusMotion animateRole:LSMotionRoleReveal animations:^{
            menu.alpha = 1.0;
            menu.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
}

- (NSString *)menuSignature {
    NSMutableString *signature = [NSMutableString string];
    for (NSArray<NSString *> *item in [self menuItems]) {
        [signature appendFormat:@"%@:%@|", item[0], item[1]];
    }
    return [signature copy];
}

- (NSArray<NSArray<NSString *> *> *)menuItems {
    NSMutableArray *items = [NSMutableArray array];
    BOOL moving = (self.mode == LSPlusSessionModeMoving || self.mode == LSPlusSessionModePaused) && self.hasValidRoute;
    if (moving) {
        [items addObject:@[@"slower", @"Slower", @"tortoise.fill"]];
        [items addObject:@[@"pause", self.mode == LSPlusSessionModePaused ? @"Resume" : @"Pause",
                           self.mode == LSPlusSessionModePaused ? @"play.fill" : @"pause.fill"]];
        [items addObject:@[@"faster", @"Faster", @"hare.fill"]];
        [items addObject:@[@"hold", @"Stop and hold here", @"mappin.circle.fill"]];
    } else {
        if (self.hasResumeCheckpoint) [items addObject:@[@"resumeRoute", @"Resume saved route", @"arrow.clockwise"]];
        if (self.hasLastLocation) [items addObject:@[@"last", @"Apply last location", @"clock.arrow.circlepath"]];
    }
    [items addObject:@[@"joystick", @"Joystick", @"gamepad.fill"]];
    [items addObject:@[[LSRouteRecorder shared].isRecording ? @"recordStop" : @"recordStart",
                       [LSRouteRecorder shared].isRecording ? @"Stop recording" : @"Start recording",
                       [LSRouteRecorder shared].isRecording ? @"stop.circle.fill" : @"dot.circle.fill"]];

    [items addObject:@[@"open", @"Open LSpoof+", @"slider.horizontal.3"]];
    [items addObject:@[@"tuck", @"Tuck into edge", @"arrow.left.and.right"]];
    [items addObject:@[@"off", @"Turn off", @"power"]];
    return [items copy];
}

- (void)handleMenuButton:(LSPlusMenuButton *)sender {
    NSString *action = sender.actionIdentifier;
    if (action.length == 0) return;
    [LSPlusHaptics impactLight];
    if ([action isEqualToString:@"open"] || [action isEqualToString:@"tuck"] || [action isEqualToString:@"off"]) {
        [self closeMenu];
    }
    [self.delegate floatingButton:self didSelectAction:action];
}

- (void)buildMenu {
    if (!self.isMenuOpen) return;
    NSString *signature = [self menuSignature];
    if ([signature isEqualToString:self.lastMenuSignature]) return;
    self.lastMenuSignature = signature;
    BOOL wasTucked = self.isTucked;
    [self closeMenuImmediately];
    self.isTucked = wasTucked;
    [self showMenuAnimated:NO];
}

- (void)closeMenuImmediately {
    UIView *menu = self.menuContainer;
    UIButton *dismiss = self.dismissButton;
    self.menuContainer = nil;
    self.dismissButton = nil;
    self.isMenuOpen = NO;
    self.lastMenuSignature = nil;
    [menu.layer removeAllAnimations];
    [dismiss.layer removeAllAnimations];
    [menu removeFromSuperview];
    [dismiss removeFromSuperview];
}

- (void)closeMenu {
    UIView *menu = self.menuContainer;
    UIButton *dismiss = self.dismissButton;
    self.menuContainer = nil;
    self.dismissButton = nil;
    self.isMenuOpen = NO;
    self.lastMenuSignature = nil;
    if (!menu) {
        [self scheduleDim];
        return;
    }
    [LSPlusMotion animateRole:LSMotionRoleDismiss animations:^{
        menu.alpha = 0.0;
        if (!LSMotionReduceMotion()) menu.transform = CGAffineTransformMakeScale(0.96, 0.96);
        dismiss.alpha = 0.0;
    } completion:^(BOOL finished) {
        (void)finished;
        [menu removeFromSuperview];
        [dismiss removeFromSuperview];
    }];
    [self scheduleDim];
}

- (void)handleQuickSlotsChanged {
    if (self.isMenuOpen) [self buildMenu];
}

#pragma mark - Accessibility

- (NSArray<UIAccessibilityCustomAction *> *)accessibilityCustomActions {
    NSMutableArray *actions = [NSMutableArray array];
    NSArray<NSArray<NSString *> *> *items = [self menuItems];
    for (NSArray<NSString *> *item in items) {
        [actions addObject:[[UIAccessibilityCustomAction alloc] initWithName:item[1]
                                                                      target:self
                                                                    selector:@selector(performAccessibilityAction:)]];
    }
    return [actions copy];
}

- (BOOL)performAccessibilityAction:(UIAccessibilityCustomAction *)action {
    for (NSArray<NSString *> *item in [self menuItems]) {
        if ([item[1] isEqualToString:action.name]) {
            [self.delegate floatingButton:self didSelectAction:item[0]];
            return YES;
        }
    }
    return NO;
}

@end
