// LSpoof+ v2.0 — Compact route mini-player with swipe up/down speed control.
#import "LSMiniPlayer.h"
#import "LSFloatingButton.h"
#import "LSPlusActions.h"
#import "LSPlusMotion.h"
#import "LSPlusUnits.h"
#import "OverlayWindow.h"
#import "PersistenceManager.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kLSMiniPlayerWidth = 288.0;
static const CGFloat kLSMiniPlayerHeight = 112.0;
static const CGFloat kLSSwipeStepPoints = 42.0;

@interface LSMiniPlayer ()
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIView *progressBar;
@property (nonatomic, strong) NSLayoutConstraint *progressWidth;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *slowerButton;
@property (nonatomic, strong) UIButton *fasterButton;
@property (nonatomic, strong) UIButton *stopButton;
@property (nonatomic, strong) UIPanGestureRecognizer *swipeGesture;
@property (nonatomic, assign) BOOL hiddenForPicker;
@property (nonatomic, assign) BOOL swipeActive;
@property (nonatomic, assign) CGFloat swipeAccumulatedY;
@end

@implementation LSMiniPlayer

+ (instancetype)showInWindow:(UIWindow *)window {
    LSMiniPlayer *player = [[LSMiniPlayer alloc] initWithFrame:CGRectZero];
    [window addSubview:player];
    [player applySavedPositionInWindow:window];
    [player fadeIn];
    return player;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:CGRectMake(0, 0, kLSMiniPlayerWidth, kLSMiniPlayerHeight)];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        [self buildUI];
        [self installGesture];
    }
    return self;
}

- (void)buildUI {
    self.card = [[UIView alloc] init];
    self.card.translatesAutoresizingMaskIntoConstraints = NO;
    self.card.backgroundColor = [[UIColor secondarySystemBackgroundColor] colorWithAlphaComponent:0.94];
    self.card.layer.cornerRadius = 18.0;
    self.card.layer.cornerCurve = kCACornerCurveContinuous;
    self.card.layer.borderWidth = 0.5;
    self.card.layer.borderColor = [UIColor separatorColor].CGColor;
    self.card.clipsToBounds = YES;
    [self addSubview:self.card];

    self.progressBar = [[UIView alloc] init];
    self.progressBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.progressBar.backgroundColor = UIColor.systemTealColor;
    [self.card addSubview:self.progressBar];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    self.titleLabel.textColor = UIColor.labelColor;
    self.titleLabel.text = @"Route";
    self.titleLabel.numberOfLines = 1;
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.card addSubview:self.titleLabel];

    self.subtitleLabel = [[UILabel alloc] init];
    self.subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.subtitleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    self.subtitleLabel.textColor = UIColor.secondaryLabelColor;
    self.subtitleLabel.text = @"Swipe up/down for speed";
    self.subtitleLabel.numberOfLines = 1;
    self.subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.card addSubview:self.subtitleLabel];

    self.playButton = [self makeControlWithTitle:@"❚❚" target:self action:@selector(handlePlayTapped)];
    self.slowerButton = [self makeControlWithTitle:@"−" target:self action:@selector(handleSlowerTapped)];
    self.fasterButton = [self makeControlWithTitle:@"+" target:self action:@selector(handleFasterTapped)];
    self.stopButton = [self makeControlWithTitle:@"■" target:self action:@selector(handleStopTapped)];
    self.playButton.accessibilityLabel = @"Pause route";
    self.slowerButton.accessibilityLabel = @"Slower";
    self.fasterButton.accessibilityLabel = @"Faster";
    self.stopButton.accessibilityLabel = @"Stop route";

    UIStackView *controls = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.slowerButton, self.playButton, self.fasterButton, self.stopButton
    ]];
    controls.translatesAutoresizingMaskIntoConstraints = NO;
    controls.axis = UILayoutConstraintAxisHorizontal;
    controls.spacing = 2.0;
    controls.distribution = UIStackViewDistributionFillEqually;
    [self.card addSubview:controls];

    // Use a writable constant (NSLayoutConstraint.multiplier is readonly).
    self.progressWidth = [self.progressBar.widthAnchor constraintEqualToConstant:0.0];
    [NSLayoutConstraint activateConstraints:@[
        [self.card.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.card.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.card.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.card.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [self.progressBar.topAnchor constraintEqualToAnchor:self.card.topAnchor],
        [self.progressBar.leadingAnchor constraintEqualToAnchor:self.card.leadingAnchor],
        [self.progressBar.heightAnchor constraintEqualToConstant:2.5],
        self.progressWidth,
        // Full-width text rows above full-width 44pt controls: no cropped labels
        // and generous touch targets.
        [self.titleLabel.topAnchor constraintEqualToAnchor:self.progressBar.bottomAnchor constant:6.0],
        [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.card.leadingAnchor constant:14.0],
        [self.titleLabel.trailingAnchor constraintEqualToAnchor:self.card.trailingAnchor constant:-14.0],
        [self.subtitleLabel.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:2.0],
        [self.subtitleLabel.leadingAnchor constraintEqualToAnchor:self.titleLabel.leadingAnchor],
        [self.subtitleLabel.trailingAnchor constraintEqualToAnchor:self.titleLabel.trailingAnchor],
        [controls.topAnchor constraintEqualToAnchor:self.subtitleLabel.bottomAnchor constant:8.0],
        [controls.leadingAnchor constraintEqualToAnchor:self.card.leadingAnchor constant:14.0],
        [controls.trailingAnchor constraintEqualToAnchor:self.card.trailingAnchor constant:-14.0],
        [controls.bottomAnchor constraintEqualToAnchor:self.card.bottomAnchor constant:-12.0],
        [controls.heightAnchor constraintGreaterThanOrEqualToConstant:44.0]
    ]];
}

- (UIButton *)makeControlWithTitle:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightSemibold];
    button.tintColor = UIColor.labelColor;
    button.backgroundColor = [[UIColor tertiarySystemFillColor] colorWithAlphaComponent:0.8];
    button.layer.cornerRadius = 12.0;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.exclusiveTouch = YES;
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)installGesture {
    self.swipeGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipe:)];
    self.swipeGesture.minimumNumberOfTouches = 1;
    self.swipeGesture.maximumNumberOfTouches = 1;
    [self.card addGestureRecognizer:self.swipeGesture];
}

- (void)handleSwipe:(UIPanGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        self.swipeActive = YES;
        self.swipeAccumulatedY = 0.0;
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged && self.swipeActive) {
        self.swipeAccumulatedY += [gesture translationInView:self.card].y;
        [gesture setTranslation:CGPointZero inView:self.card];
        while (self.swipeAccumulatedY <= -kLSSwipeStepPoints) {
            self.swipeAccumulatedY += kLSSwipeStepPoints;
            [LSPlusActions nudgeSpeed:1];
            [LSPlusHaptics impactLight];
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Faster");
        }
        while (self.swipeAccumulatedY >= kLSSwipeStepPoints) {
            self.swipeAccumulatedY -= kLSSwipeStepPoints;
            [LSPlusActions nudgeSpeed:-1];
            [LSPlusHaptics impactLight];
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Slower");
        }
        return;
    }
    if (gesture.state == UIGestureRecognizerStateEnded ||
        gesture.state == UIGestureRecognizerStateCancelled) {
        self.swipeActive = NO;
        self.swipeAccumulatedY = 0.0;
    }
}

- (void)handlePlayTapped {
    [LSPlusHaptics impactLight];
    [LSPlusActions togglePauseRoute];
}

- (void)handleSlowerTapped {
    [LSPlusHaptics impactLight];
    [LSPlusActions nudgeSpeed:-1];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Slower");
}

- (void)handleFasterTapped {
    [LSPlusHaptics impactLight];
    [LSPlusActions nudgeSpeed:1];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Faster");
}

- (void)handleStopTapped {
    [LSPlusHaptics impactLight];
    [LSPlusActions stopSpoofing];
}

- (void)updateWithMode:(LSPlusSessionMode)mode
              progress:(double)progress
              speedKmh:(double)speedKmh
           waitingText:(nullable NSString *)waitingText {
    BOOL active = (mode == LSPlusSessionModeMoving || mode == LSPlusSessionModePaused);
    if (!active) {
        [self dismiss];
        return;
    }
    self.visible = YES;
    if (!self.superview) {
        UIWindow *window = LSOverlayKeyWindow();
        if (window) {
            [window addSubview:self];
            [self applySavedPositionInWindow:window];
        }
    }
    self.hidden = self.hiddenForPicker;
    CGFloat cardWidth = self.card.bounds.size.width > 0.0 ? self.card.bounds.size.width : kLSMiniPlayerWidth;
    self.progressWidth.constant = MAX(0.0, MIN(1.0, progress)) * cardWidth;
    [self.card layoutIfNeeded];

    BOOL paused = (mode == LSPlusSessionModePaused);
    [self.playButton setTitle:(paused ? @"▶" : @"❚❚") forState:UIControlStateNormal];
    self.playButton.accessibilityLabel = paused ? @"Resume route" : @"Pause route";
    self.titleLabel.text = waitingText.length > 0 ? waitingText : (paused ? @"Route paused" : @"Route playing");
    LSUnitSystem units = [[PersistenceManager shared] unitSystem];
    NSString *speed = LSFormatSpeed(speedKmh, units);
    self.subtitleLabel.text = [NSString stringWithFormat:@"%@ · swipe up/down", speed];
    self.accessibilityLabel = [NSString stringWithFormat:@"Route mini-player, %@, %@", self.titleLabel.text, speed];
}

- (void)applySavedPositionInWindow:(UIWindow *)window {
    CGRect bounds = window.bounds;
    CGFloat y = CGRectGetHeight(bounds) - kLSMiniPlayerHeight - 96.0;
    self.frame = CGRectMake(12.0, MAX(60.0, y), kLSMiniPlayerWidth, kLSMiniPlayerHeight);
    self.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
}

- (void)fadeIn {
    self.alpha = 0.0;
    [UIView animateWithDuration:0.22 animations:^{
        self.alpha = 1.0;
    }];
}

- (void)dissolveForPickerOpen {
    self.hiddenForPicker = YES;
    [UIView animateWithDuration:0.18 animations:^{
        self.alpha = 0.0;
    } completion:^(BOOL finished) {
        if (finished && self.hiddenForPicker) self.hidden = YES;
    }];
}

- (void)reappearAfterPickerClose {
    self.hiddenForPicker = NO;
    if (!self.visible) return;
    self.hidden = NO;
    [UIView animateWithDuration:0.18 animations:^{
        self.alpha = 1.0;
    }];
}

- (void)dismiss {
    self.visible = NO;
    if (!self.superview) return;
    [UIView animateWithDuration:0.18 animations:^{
        self.alpha = 0.0;
    } completion:^(BOOL finished) {
        if (finished && !self.visible) {
            [self removeFromSuperview];
            self.hiddenForPicker = NO;
        }
    }];
}

@end
