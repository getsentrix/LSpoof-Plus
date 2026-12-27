// LSpoof+ v2.0 — Neumorphic joystick and game controller steering.
#import "LSJoystickView.h"
#import "LSStick.h"
#import "LSPlusUnits.h"
#import "LSPlusMotion.h"
#import "PersistenceManager.h"
#import <GameController/GameController.h>
#import <math.h>

static const CGFloat kLSWellDiameter = 148.0;
static const CGFloat kLSThumbDiameter = 58.0;
static const NSTimeInterval kLSStepInterval = 0.05;
static const double kLSSpeedPresets[] = {5.0, 8.0, 12.0, 15.0, 50.0};
static const NSUInteger kLSSpeedPresetCount = 5;

@interface LSJoystickView ()
@property (nonatomic, strong) UIView *wellView;
@property (nonatomic, strong) UIView *thumbView;
@property (nonatomic, strong) UISegmentedControl *speedSegment;
@property (nonatomic, strong) UILabel *speedLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIView *liveDot;
@property (nonatomic, strong) UIButton *lockButton;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UILabel *coordinateLabel;
@property (nonatomic, strong) NSTimer *tickTimer;
@property (nonatomic, assign) CGPoint knobOffset;
@property (nonatomic, assign) BOOL isLocked;
@property (nonatomic, assign) double inputX;
@property (nonatomic, assign) double inputY;
@property (nonatomic, assign) BOOL previousButtonA;
@property (nonatomic, assign) LSStickState stickState;
@property (nonatomic, assign) LSStickParams stickParams;
@property (nonatomic, assign) double totalMovedMeters;
@property (nonatomic, assign) CLLocationCoordinate2D lastConfirmedCoordinate;
@property (nonatomic, assign) BOOL hasMoved;
@end

@implementation LSJoystickView

@synthesize stickState = _stickState;
@synthesize stickParams = _stickParams;

+ (instancetype)showInWindow:(UIWindow *)window
                  atCoordinate:(CLLocationCoordinate2D)startCoordinate
                     delegate:(id<LSJoystickViewDelegate>)delegate {
    LSJoystickView *view = [[LSJoystickView alloc] initWithFrame:CGRectZero];
    view.delegate = delegate;
    view->_stickState.latitude = startCoordinate.latitude;
    view->_stickState.longitude = startCoordinate.longitude;
    view->_stickState.heading = [PersistenceManager shared].heading;
    view.lastConfirmedCoordinate = startCoordinate;
    [window addSubview:view];

    CGFloat width = MIN(window.bounds.size.width - 40.0, 260.0);
    view.frame = CGRectMake((window.bounds.size.width - width) / 2.0,
                            window.bounds.size.height - 400.0,
                            width, 360.0);
    [view buildInterface];
    [view refreshTheme];
    [view startTicking];

    if (!LSMotionReduceMotion()) {
        view.transform = CGAffineTransformMakeScale([LSPlusMotion scaleForRole:LSMotionRoleEmphasis],
                                                    [LSPlusMotion scaleForRole:LSMotionRoleEmphasis]);
        view.alpha = 0.0;
    }
    [LSPlusMotion animateRole:LSMotionRoleEmphasis animations:^{
        view.transform = CGAffineTransformIdentity;
        view.alpha = 1.0;
    } completion:nil];
    [LSPlusHaptics impactMedium];
    return view;
}

- (void)dealloc {
    [self.tickTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSUInteger)nearestPresetIndexForSpeed:(double)speed {
    NSUInteger best = 0;
    double bestDelta = fabs(speed - kLSSpeedPresets[0]);
    for (NSUInteger i = 1; i < kLSSpeedPresetCount; i++) {
        double delta = fabs(speed - kLSSpeedPresets[i]);
        if (delta < bestDelta) { bestDelta = delta; best = i; }
    }
    return best;
}

- (void)setMaximumSpeedKmh:(double)maximumSpeedKmh {
    NSUInteger index = [self nearestPresetIndexForSpeed:maximumSpeedKmh > 0.0 ? maximumSpeedKmh : 5.0];
    _maximumSpeedKmh = kLSSpeedPresets[index];
    _stickParams.fastest = _maximumSpeedKmh / 3.6;
    double fastest = _stickParams.fastest;
    _stickParams.acceleration = fmax(0.8, fmin(6.0, fastest * 3.0));
    _stickParams.deceleration = fmax(1.2, fmin(8.0, fastest * 4.0));
    if (self.speedSegment) self.speedSegment.selectedSegmentIndex = (NSInteger)index;
    if (self.speedLabel) {
        NSArray *names = @[@"Walk", @"Jog", @"Run", @"Bike", @"Drive"];
        self.speedLabel.text = [NSString stringWithFormat:@"%@ · %@",
                                names[index], LSFormatSpeed(_maximumSpeedKmh, [PersistenceManager shared].unitSystem)];
    }
}

- (void)handleSpeedSegmentChanged:(UISegmentedControl *)sender {
    if (sender.selectedSegmentIndex < 0 || (NSUInteger)sender.selectedSegmentIndex >= kLSSpeedPresetCount) return;
    [LSPlusHaptics impactLight];
    self.maximumSpeedKmh = kLSSpeedPresets[sender.selectedSegmentIndex];
}

- (void)buildInterface {
    BOOL dark = [[PersistenceManager shared] isEffectiveDarkMode];
    self.backgroundColor = dark ? [UIColor colorWithWhite:0.13 alpha:0.96] : [UIColor colorWithWhite:0.95 alpha:0.96];
    self.layer.cornerRadius = 24.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = dark ? 0.50 : 0.22;
    self.layer.shadowRadius = 16.0;
    self.layer.shadowOffset = CGSizeMake(0, 6.0);
    self.layer.borderWidth = 0.6;
    self.layer.borderColor = (dark ? [UIColor colorWithWhite:0.28 alpha:0.8] : UIColor.whiteColor).CGColor;

    self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.closeButton setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    self.closeButton.tintColor = UIColor.secondaryLabelColor;
    [self.closeButton addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.closeButton];

    self.lockButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.lockButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.lockButton setImage:[UIImage systemImageNamed:@"lock.open.fill"] forState:UIControlStateNormal];
    self.lockButton.tintColor = UIColor.secondaryLabelColor;
    [self.lockButton addTarget:self action:@selector(handleLockTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.lockButton];

    self.wellView = [[UIView alloc] initWithFrame:CGRectZero];
    self.wellView.translatesAutoresizingMaskIntoConstraints = NO;
    self.wellView.layer.cornerRadius = kLSWellDiameter / 2.0;
    self.wellView.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:self.wellView];

    self.thumbView = [[UIView alloc] initWithFrame:CGRectZero];
    self.thumbView.translatesAutoresizingMaskIntoConstraints = NO;
    self.thumbView.layer.cornerRadius = kLSThumbDiameter / 2.0;
    self.thumbView.layer.cornerCurve = kCACornerCurveContinuous;
    self.thumbView.backgroundColor = UIColor.systemIndigoColor;
    self.thumbView.layer.shadowColor = UIColor.systemIndigoColor.CGColor;
    self.thumbView.layer.shadowOpacity = 0.35;
    self.thumbView.layer.shadowRadius = 8.0;
    [self.wellView addSubview:self.thumbView];

    self.liveDot = [[UIView alloc] initWithFrame:CGRectZero];
    self.liveDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.liveDot.layer.cornerRadius = 4.0;
    self.liveDot.backgroundColor = UIColor.systemGrayColor;
    [self addSubview:self.liveDot];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
    self.statusLabel.textColor = UIColor.secondaryLabelColor;
    self.statusLabel.text = @"Hold the stick to move";
    [self addSubview:self.statusLabel];

    self.speedLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.speedLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.speedLabel.textColor = UIColor.labelColor;
    self.speedLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:self.speedLabel];

    self.speedSegment = [[UISegmentedControl alloc] initWithItems:@[@"Walk", @"Jog", @"Run", @"Bike", @"Drive"]];
    self.speedSegment.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedSegment.selectedSegmentIndex = 0;
    self.speedSegment.tintColor = UIColor.systemIndigoColor;
    [self.speedSegment addTarget:self action:@selector(handleSpeedSegmentChanged:) forControlEvents:UIControlEventValueChanged];
    [self addSubview:self.speedSegment];

    self.coordinateLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.coordinateLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.coordinateLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightMedium];
    self.coordinateLabel.textColor = UIColor.secondaryLabelColor;
    self.coordinateLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:self.coordinateLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.closeButton.topAnchor constraintEqualToAnchor:self.topAnchor constant:10.0],
        [self.closeButton.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12.0],
        [self.closeButton.widthAnchor constraintEqualToConstant:36.0],
        [self.closeButton.heightAnchor constraintEqualToConstant:36.0],
        [self.lockButton.topAnchor constraintEqualToAnchor:self.topAnchor constant:10.0],
        [self.lockButton.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12.0],
        [self.lockButton.widthAnchor constraintEqualToConstant:36.0],
        [self.lockButton.heightAnchor constraintEqualToConstant:36.0],
        [self.wellView.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [self.wellView.topAnchor constraintEqualToAnchor:self.topAnchor constant:48.0],
        [self.wellView.widthAnchor constraintEqualToConstant:kLSWellDiameter],
        [self.wellView.heightAnchor constraintEqualToConstant:kLSWellDiameter],
        [self.thumbView.centerXAnchor constraintEqualToAnchor:self.wellView.centerXAnchor],
        [self.thumbView.centerYAnchor constraintEqualToAnchor:self.wellView.centerYAnchor],
        [self.thumbView.widthAnchor constraintEqualToConstant:kLSThumbDiameter],
        [self.thumbView.heightAnchor constraintEqualToConstant:kLSThumbDiameter],
        [self.liveDot.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16.0],
        [self.liveDot.centerYAnchor constraintEqualToAnchor:self.statusLabel.centerYAnchor],
        [self.liveDot.widthAnchor constraintEqualToConstant:8.0],
        [self.liveDot.heightAnchor constraintEqualToConstant:8.0],
        [self.statusLabel.topAnchor constraintEqualToAnchor:self.wellView.bottomAnchor constant:8.0],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:self.liveDot.trailingAnchor constant:8.0],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16.0],
        [self.statusLabel.heightAnchor constraintEqualToConstant:18.0],
        [self.speedLabel.topAnchor constraintEqualToAnchor:self.statusLabel.bottomAnchor constant:2.0],
        [self.speedLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12.0],
        [self.speedLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12.0],
        [self.speedLabel.heightAnchor constraintEqualToConstant:20.0],
        [self.speedSegment.topAnchor constraintEqualToAnchor:self.speedLabel.bottomAnchor constant:4.0],
        [self.speedSegment.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14.0],
        [self.speedSegment.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14.0],
        [self.speedSegment.heightAnchor constraintEqualToConstant:32.0],
        [self.coordinateLabel.topAnchor constraintEqualToAnchor:self.speedSegment.bottomAnchor constant:6.0],
        [self.coordinateLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12.0],
        [self.coordinateLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12.0],
        [self.coordinateLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-10.0]
    ]];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleThumbPan:)];
    [self.wellView addGestureRecognizer:pan];
    self.maximumSpeedKmh = 5.0;
}

- (void)refreshTheme {
    BOOL dark = [[PersistenceManager shared] isEffectiveDarkMode];
    self.backgroundColor = dark ? [UIColor colorWithWhite:0.13 alpha:0.96] : [UIColor colorWithWhite:0.95 alpha:0.96];
    self.layer.borderColor = (dark ? [UIColor colorWithWhite:0.28 alpha:0.8] : UIColor.whiteColor).CGColor;
    self.wellView.backgroundColor = dark ? [UIColor colorWithWhite:0.09 alpha:1.0] : [UIColor colorWithWhite:0.88 alpha:1.0];
    self.wellView.layer.borderWidth = 1.0;
    self.wellView.layer.borderColor = (dark ? [UIColor colorWithWhite:0.22 alpha:0.9] : UIColor.whiteColor).CGColor;
    self.wellView.layer.shadowColor = (dark ? UIColor.blackColor : [UIColor colorWithWhite:0.6 alpha:0.7]).CGColor;
    self.wellView.layer.shadowOpacity = dark ? 0.6 : 0.35;
    self.wellView.layer.shadowRadius = 8.0;
    self.wellView.layer.shadowOffset = CGSizeMake(3, 3);
}

- (void)startTicking {
    _stickParams.variation = 0.0;
    _stickParams.seed = arc4random();
    [self setMaximumSpeedKmh:self.maximumSpeedKmh];
    [self.tickTimer invalidate];
    self.tickTimer = [NSTimer scheduledTimerWithTimeInterval:kLSStepInterval target:self selector:@selector(handleTick) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.tickTimer forMode:NSRunLoopCommonModes];
}

- (void)handleThumbPan:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:self.wellView];
    CGFloat maxRadius = (kLSWellDiameter - kLSThumbDiameter) / 2.0;
    CGFloat length = hypot(translation.x, translation.y);
    if (length > maxRadius) {
        translation.x = translation.x / length * maxRadius;
        translation.y = translation.y / length * maxRadius;
    }
    self.knobOffset = translation;
    self.thumbView.transform = CGAffineTransformMakeTranslation(translation.x, translation.y);
    if (gesture.state == UIGestureRecognizerStateEnded ||
        gesture.state == UIGestureRecognizerStateCancelled) {
        if (!self.isLocked) {
            self.knobOffset = CGPointZero;
            self.inputX = 0.0;
            self.inputY = 0.0;
            [LSPlusMotion animateRole:LSMotionRolePressOut animations:^{
                self.thumbView.transform = CGAffineTransformIdentity;
            } completion:nil];
        }
    }
}

- (void)handleLockTapped {
    [LSPlusHaptics impactLight];
    self.isLocked = !self.isLocked;
    UIImage *image = [UIImage systemImageNamed:self.isLocked ? @"lock.fill" : @"lock.open.fill"];
    [self.lockButton setImage:image forState:UIControlStateNormal];
    self.lockButton.tintColor = self.isLocked ? UIColor.systemIndigoColor : UIColor.secondaryLabelColor;
    if (!self.isLocked && hypot(self.knobOffset.x, self.knobOffset.y) < 1.0) {
        self.inputX = 0.0;
        self.inputY = 0.0;
    }
}

- (void)stepSpeedBy:(double)deltaKmh {
    NSInteger current = [self nearestPresetIndexForSpeed:self.maximumSpeedKmh];
    NSInteger next = MAX(0, MIN((NSInteger)kLSSpeedPresetCount - 1, current + (deltaKmh > 0 ? 1 : -1)));
    if (next != current) {
        [LSPlusHaptics impactLight];
        self.maximumSpeedKmh = kLSSpeedPresets[next];
    }
}

- (void)pollGameController {
    double stickX = 0.0, stickY = 0.0;
    BOOL buttonA = NO;
    for (GCController *controller in [GCController controllers]) {
        GCControllerDirectionPad *dpad = nil;
        GCControllerAxisInput *leftX = nil, *leftY = nil;
        if (controller.extendedGamepad) {
            GCExtendedGamepad *pad = controller.extendedGamepad;
            leftX = pad.leftThumbstick.xAxis;
            leftY = pad.leftThumbstick.yAxis;
            dpad = pad.dpad;
            if (pad.leftShoulder.pressed) [self stepSpeedBy:1.0];
            if (pad.rightShoulder.pressed) [self stepSpeedBy:-1.0];
            buttonA = pad.buttonA.pressed;
        }
        if (dpad) {
            stickX = leftX ? leftX.value : dpad.xAxis.value;
            stickY = leftY ? -leftY.value : -dpad.yAxis.value;
        }
        if (fabs(stickX) > 0.01 || fabs(stickY) > 0.01) break;
    }
    if (buttonA && !self.previousButtonA) [self handleLockTapped];
    self.previousButtonA = buttonA;
    if (fabs(stickX) > 0.01 || fabs(stickY) > 0.01) {
        self.inputX = stickX;
        self.inputY = stickY;
        CGFloat maxRadius = (kLSWellDiameter - kLSThumbDiameter) / 2.0;
        self.knobOffset = CGPointMake(stickX * maxRadius, -stickY * maxRadius);
        self.thumbView.transform = CGAffineTransformMakeTranslation(self.knobOffset.x, self.knobOffset.y);
    }
}

- (void)handleTick {
    [self pollGameController];
    CGFloat maxRadius = (kLSWellDiameter - kLSThumbDiameter) / 2.0;
    if (maxRadius <= 0.0) maxRadius = 40.0;
    // Always derive live input from the current knob position (or gamepad-synced knob),
    // so releasing the stick can never leave a stale vector running.
    if (!self.isLocked) {
        self.inputX = self.knobOffset.x / maxRadius;
        self.inputY = -self.knobOffset.y / maxRadius;
    }
    double x = self.inputX, y = self.inputY;
    LSStickShape(&x, &y);
    if (self.isLocked && hypot(x, y) < 0.01) {
        _stickState.east = 0.0;
        _stickState.north = 0.0;
    } else {
        LSStickStep(&_stickState, &_stickParams, x, y, kLSStepInterval);
    }
    double speed = LSStickSpeed(&_stickState);
    CLLocationCoordinate2D coord = CLLocationCoordinate2DMake(_stickState.latitude, _stickState.longitude);
    BOOL spoofingOn = [PersistenceManager shared].isSpoofingEnabled;
    if (spoofingOn && [self.delegate respondsToSelector:@selector(joystickView:didSteerToCoordinate:heading:speed:)]) {
        [self.delegate joystickView:self didSteerToCoordinate:coord heading:_stickState.heading speed:speed];
    }
    BOOL moving = spoofingOn && speed > 0.02;
    if (spoofingOn && CLLocationCoordinate2DIsValid(self.lastConfirmedCoordinate)) {
        CLLocation *from = [[CLLocation alloc] initWithLatitude:self.lastConfirmedCoordinate.latitude
                                                      longitude:self.lastConfirmedCoordinate.longitude];
        CLLocation *to = [[CLLocation alloc] initWithLatitude:coord.latitude longitude:coord.longitude];
        double delta = [to distanceFromLocation:from];
        if (delta > 0.3) {
            self.totalMovedMeters += delta;
            self.lastConfirmedCoordinate = coord;
            self.hasMoved = YES;
        }
    }
    LSUnitSystem units = [PersistenceManager shared].unitSystem;
    if (!spoofingOn) {
        self.liveDot.backgroundColor = UIColor.systemOrangeColor;
        self.statusLabel.textColor = UIColor.systemOrangeColor;
        self.statusLabel.text = @"Spoofing off · enable in Location to move";
    } else if (moving) {
        self.liveDot.backgroundColor = UIColor.systemGreenColor;
        self.statusLabel.textColor = UIColor.systemGreenColor;
        self.statusLabel.text = [NSString stringWithFormat:@"Moving · %@ %s",
                                 LSFormatSpeed(speed * 3.6, units), LSStickDirection(_stickState.heading)];
    } else if (self.hasMoved) {
        self.liveDot.backgroundColor = UIColor.systemBlueColor;
        self.statusLabel.textColor = UIColor.systemBlueColor;
        self.statusLabel.text = [NSString stringWithFormat:@"Moved %@ · waiting for joystick input",
                                 LSFormatDistance(self.totalMovedMeters, units)];
    } else {
        self.liveDot.backgroundColor = UIColor.systemGrayColor;
        self.statusLabel.textColor = UIColor.secondaryLabelColor;
        self.statusLabel.text = @"Hold the stick to move";
    }
    self.coordinateLabel.text = LSFormatCoordinate(coord);
}

- (void)dismiss {
    [self.tickTimer invalidate];
    self.tickTimer = nil;
    if (self.isLocked) {
        self.isLocked = NO;
        CLLocationCoordinate2D coord = CLLocationCoordinate2DMake(self.stickState.latitude, self.stickState.longitude);
        if ([self.delegate respondsToSelector:@selector(joystickView:didSteerToCoordinate:heading:speed:)]) {
            [self.delegate joystickView:self didSteerToCoordinate:coord heading:self.stickState.heading speed:0.0];
        }
    }
    if ([self.delegate respondsToSelector:@selector(joystickViewDidClose:)]) {
        [self.delegate joystickViewDidClose:self];
    }
    [LSPlusHaptics impactLight];
    [LSPlusMotion animateRole:LSMotionRoleDismiss animations:^{
        if (!LSMotionReduceMotion()) {
            self.transform = CGAffineTransformMakeScale([LSPlusMotion scaleForRole:LSMotionRoleDismiss],
                                                        [LSPlusMotion scaleForRole:LSMotionRoleDismiss]);
        }
        self.alpha = 0.0;
    } completion:^(BOOL finished) {
        (void)finished;
        [self removeFromSuperview];
    }];
}

@end
