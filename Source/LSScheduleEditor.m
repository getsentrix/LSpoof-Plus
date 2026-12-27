// LSpoof+ v2.5 — Native schedule editor (visible Apply Schedule button).
#import "LSScheduleEditor.h"
#import "LSPlusMotion.h"

@interface LSScheduleEditorViewController ()
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIDatePicker *startPicker;
@property (nonatomic, strong) UIDatePicker *endPicker;
@property (nonatomic, strong) UISwitch *endSwitch;
@property (nonatomic, strong) UISwitch *repeatSwitch;
@property (nonatomic, strong) UIView *endPickerCard;
@property (nonatomic, strong) NSLayoutConstraint *endPickerHeight;
@property (nonatomic, strong, nullable) LSSchedule *editingSchedule;
@property (nonatomic, assign) LSScheduleKind kind;
@property (nonatomic, copy) NSString *scheduleName;
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, copy, nullable) NSDictionary *routeArchive;
@property (nonatomic, copy) NSString *targetSummary;
@property (nonatomic, copy) void (^completion)(BOOL applied);
@end

@implementation LSScheduleEditorViewController

- (instancetype)initWithSchedule:(nullable LSSchedule *)schedule
                            kind:(LSScheduleKind)kind
                            name:(NSString *)name
                      coordinate:(CLLocationCoordinate2D)coordinate
                    routeArchive:(nullable NSDictionary *)routeArchive
                  targetSummary:(NSString *)targetSummary
                     completion:(void (^)(BOOL applied))completion {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _editingSchedule = schedule;
        _kind = schedule ? schedule.kind : kind;
        _scheduleName = [name copy] ?: @"Location";
        _coordinate = coordinate;
        _routeArchive = [routeArchive copy];
        _targetSummary = [targetSummary copy] ?: @"Current location";
        _completion = [completion copy];
        // Keep the nav bar free of a centered title so Cancel and Apply Schedule
        // have full room on narrow screens; the heading lives in the scroll view.
        self.title = @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                             target:self action:@selector(handleCancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:self.editingSchedule ? @"Save Changes" : @"Apply Schedule"
                style:UIBarButtonItemStyleDone
               target:self action:@selector(handleApply)];

    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.scrollView];
    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 18.0;
    [self.scrollView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor constant:20.0],
        [stack.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor constant:16.0],
        [stack.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor constant:-16.0],
        [stack.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor constant:-28.0],
        [stack.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor constant:-32.0]
    ]];

    NSDate *now = [NSDate date];
    NSDate *initialStart = self.editingSchedule ? self.editingSchedule.startDate : [now dateByAddingTimeInterval:300.0];
    if ([initialStart compare:now] == NSOrderedAscending) initialStart = [now dateByAddingTimeInterval:60.0];
    NSDate *initialEnd = self.editingSchedule ? self.editingSchedule.endDate : nil;

    self.startPicker = [UIDatePicker new];
    self.startPicker.translatesAutoresizingMaskIntoConstraints = NO;
    self.startPicker.datePickerMode = UIDatePickerModeDateAndTime;
    self.startPicker.preferredDatePickerStyle = UIDatePickerStyleInline;
    self.startPicker.minimumDate = now;
    self.startPicker.date = initialStart;
    self.startPicker.calendar = [NSCalendar currentCalendar];
    self.startPicker.timeZone = [NSTimeZone localTimeZone];
    [self.startPicker addTarget:self action:@selector(handleStartDateChanged:)
               forControlEvents:UIControlEventValueChanged];

    self.endPicker = [UIDatePicker new];
    self.endPicker.translatesAutoresizingMaskIntoConstraints = NO;
    self.endPicker.datePickerMode = UIDatePickerModeDateAndTime;
    self.endPicker.preferredDatePickerStyle = UIDatePickerStyleInline;
    self.endPicker.calendar = [NSCalendar currentCalendar];
    self.endPicker.timeZone = [NSTimeZone localTimeZone];
    self.endPicker.minimumDate = initialStart;
    self.endPicker.date = initialEnd ?: [initialStart dateByAddingTimeInterval:3600.0];

    self.endSwitch = [UISwitch new];
    self.endSwitch.on = (initialEnd != nil);
    [self.endSwitch addTarget:self action:@selector(handleEndSwitchChanged:)
             forControlEvents:UIControlEventValueChanged];

    self.repeatSwitch = [UISwitch new];
    self.repeatSwitch.on = self.editingSchedule ? self.editingSchedule.repeatsDaily : NO;
    [self.repeatSwitch addTarget:self action:@selector(handleRepeatSwitchChanged:)
                forControlEvents:UIControlEventValueChanged];

    UILabel *pageHeading = [self labelWithText:self.editingSchedule ? @"Edit Schedule" : @"New Schedule"
                                         font:[UIFont systemFontOfSize:26.0 weight:UIFontWeightBold]];
    [stack addArrangedSubview:pageHeading];

    [stack addArrangedSubview:[self cardWithTitle:@"Applies To" bodyView:[self labelWithText:self.targetSummary font:[UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium]]]];
    [stack addArrangedSubview:[self cardWithTitle:@"Starts" bodyView:self.startPicker]];

    [stack addArrangedSubview:[self toggleCardWithTitle:@"Stop at a set time" control:self.endSwitch]];

    // The end picker lives in its own card whose height animates; toggling never
    // mutates a UITableView, which is what crashed the old picker.
    self.endPickerCard = [self cardWithTitle:@"Ends" bodyView:self.endPicker];
    self.endPicker.clipsToBounds = NO;
    self.endPickerHeight = [self.endPickerCard.heightAnchor constraintEqualToConstant:self.endSwitch.isOn ? 480.0 : 0.0];
    self.endPickerHeight.active = YES;
    self.endPickerCard.clipsToBounds = YES;
    self.endPickerCard.alpha = self.endSwitch.isOn ? 1.0 : 0.0;
    [stack addArrangedSubview:self.endPickerCard];

    [stack addArrangedSubview:[self toggleCardWithTitle:@"Repeat Daily" control:self.repeatSwitch]];

    UILabel *footer = [self labelWithText:@"At the start time, LSpoof+ turns spoofing on with this target. At the end time, spoofing stops. Schedules run while the host app is open or in the background where iOS allows."
                                     font:[UIFont systemFontOfSize:12.0]];
    footer.textColor = UIColor.secondaryLabelColor;
    footer.numberOfLines = 0;
    [stack addArrangedSubview:footer];
}

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font {
    UILabel *label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = text;
    label.font = font;
    label.textColor = UIColor.labelColor;
    label.numberOfLines = 0;
    return label;
}

- (UIView *)toggleCardWithTitle:(NSString *)title control:(UISwitch *)control {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    // UISwitch created with [UISwitch new] has translatesAutoresizingMaskIntoConstraints = YES;
    // leaving it on creates competing autoresizing constraints that throw the switch
    // outside the card and collapse the title label.
    control.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    card.layer.cornerRadius = 18.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [UIColor separatorColor].CGColor;

    UILabel *label = [self labelWithText:title font:[UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium]];
    // numberOfLines = 0 makes a UILabel's intrinsic width ambiguous in Auto Layout,
    // which collapsed the title to zero width in the old editor (bare switches).
    label.numberOfLines = 1;
    [card addSubview:label];
    [card addSubview:control];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [label.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [label.trailingAnchor constraintLessThanOrEqualToAnchor:control.leadingAnchor constant:-12.0],
        [control.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [control.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [card.heightAnchor constraintEqualToConstant:52.0]
    ]];
    return card;
}

- (UIView *)cardWithTitle:(NSString *)title bodyView:(UIView *)body {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    card.layer.cornerRadius = 18.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [UIColor separatorColor].CGColor;
    [card addSubview:body];

    if (title.length == 0) {
        [NSLayoutConstraint activateConstraints:@[
            [body.topAnchor constraintEqualToAnchor:card.topAnchor constant:12.0],
            [body.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12.0],
            [body.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:8.0],
            [body.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8.0]
        ]];
    } else {
        UILabel *header = [self labelWithText:title font:[UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold]];
        header.numberOfLines = 1;
        header.textColor = UIColor.secondaryLabelColor;
        [card addSubview:header];
        [NSLayoutConstraint activateConstraints:@[
            [header.topAnchor constraintEqualToAnchor:card.topAnchor constant:12.0],
            [header.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
            [body.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:4.0],
            [body.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12.0],
            [body.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:8.0],
            [body.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8.0]
        ]];
    }
    return card;
}

- (void)handleStartDateChanged:(UIDatePicker *)sender {
    NSDate *start = sender.date;
    if ([self.endPicker.date timeIntervalSinceDate:start] < 60.0) {
        self.endPicker.minimumDate = start;
        self.endPicker.date = [start dateByAddingTimeInterval:3600.0];
    } else {
        self.endPicker.minimumDate = start;
    }
}

- (void)handleEndSwitchChanged:(UISwitch *)sender {
    [LSPlusHaptics selection];
    CGFloat targetHeight = sender.isOn ? 480.0 : 0.0;
    [LSPlusMotion animateRole:LSMotionRoleReveal animations:^{
        self.endPickerHeight.constant = targetHeight;
        self.endPickerCard.alpha = sender.isOn ? 1.0 : 0.0;
        [self.view layoutIfNeeded];
    } completion:nil];
}

- (void)handleRepeatSwitchChanged:(UISwitch *)sender {
    (void)sender;
    [LSPlusHaptics selection];
}

- (void)handleCancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)handleApply {
    NSDate *start = self.startPicker.date;
    NSDate *end = self.endSwitch.isOn ? self.endPicker.date : nil;
    if (end && [end compare:start] != NSOrderedDescending) {
        [self showAlert:@"End time must be after the start time."];
        return;
    }
    LSScheduler *scheduler = [LSScheduler shared];
    BOOL ok = NO;
    if (self.editingSchedule) {
        ok = [scheduler updateScheduleWithIdentifier:self.editingSchedule.identifier
                                                 name:self.scheduleName
                                                start:start end:end
                                       repeatsDaily:self.repeatSwitch.isOn];
    } else if (self.kind == LSScheduleKindLocation) {
        ok = [scheduler addLocationScheduleWithName:self.scheduleName
                                         coordinate:self.coordinate
                                              start:start end:end
                                     repeatsDaily:self.repeatSwitch.isOn];
    } else {
        ok = [scheduler addRouteScheduleWithName:self.scheduleName
                                        archive:self.routeArchive
                                          start:start end:end
                                 repeatsDaily:self.repeatSwitch.isOn];
    }
    if (!ok) {
        [self showAlert:@"Could not save this schedule. Check the target and times."];
        return;
    }
    [LSPlusHaptics success];
    void (^block)(BOOL) = self.completion;
    self.completion = nil;
    [self dismissViewControllerAnimated:YES completion:^{
        if (block) block(YES);
    }];
}

- (void)showAlert:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Schedule"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
