// LSpoof+ v2.5.3 — Native iOS date and time picker sheet for schedules.
#import "LSSchedulePicker.h"
#import "LSPlusMotion.h"

typedef NS_ENUM(NSInteger, LSSchedulePickerSection) {
    LSSchedulePickerSectionStart = 0,
    LSSchedulePickerSectionEnd,
    LSSchedulePickerSectionRepeat,
    LSSchedulePickerSectionCount
};

@interface LSSchedulePickerViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIDatePicker *startPicker;
@property (nonatomic, strong) UIDatePicker *endPicker;
@property (nonatomic, strong) UISwitch *endSwitch;
@property (nonatomic, strong) UISwitch *repeatSwitch;
@property (nonatomic, copy) LSSchedulePickerCompletion completion;
@end

@implementation LSSchedulePickerViewController

- (instancetype)initWithTitle:(NSString *)title
                   completion:(LSSchedulePickerCompletion)completion {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        self.title = title;
        self.completion = [completion copy];
        self.modalPresentationStyle = UIModalPresentationPageSheet;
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
        initWithTitle:@"Schedule" style:UIBarButtonItemStyleDone
               target:self action:@selector(handleSchedule)];

    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent,
                          UISheetPresentationControllerDetent.largeDetent];
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 20.0;
    }

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    NSDate *now = [NSDate date];
    self.startPicker = [UIDatePicker new];
    self.startPicker.translatesAutoresizingMaskIntoConstraints = NO;
    self.startPicker.datePickerMode = UIDatePickerModeDateAndTime;
    self.startPicker.preferredDatePickerStyle = UIDatePickerStyleInline;
    self.startPicker.minimumDate = now;
    self.startPicker.date = [now dateByAddingTimeInterval:300.0];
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
    self.endPicker.minimumDate = self.startPicker.date;
    self.endPicker.date = [self.startPicker.date dateByAddingTimeInterval:3600.0];

    self.endSwitch = [UISwitch new];
    [self.endSwitch addTarget:self action:@selector(handleEndSwitchChanged:)
             forControlEvents:UIControlEventValueChanged];

    self.repeatSwitch = [UISwitch new];
    [self.repeatSwitch addTarget:self action:@selector(handleRepeatSwitchChanged:)
                forControlEvents:UIControlEventValueChanged];

    [self.tableView reloadData];
}

- (void)handleCancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)handleSchedule {
    NSDate *start = self.startPicker.date;
    NSDate *end = self.endSwitch.isOn ? self.endPicker.date : nil;
    BOOL daily = self.repeatSwitch.isOn;
    LSSchedulePickerCompletion block = self.completion;
    self.completion = nil;
    [self dismissViewControllerAnimated:YES completion:^{
        if (block) block(start, end, daily);
    }];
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
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:LSSchedulePickerSectionEnd]
                  withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (void)handleRepeatSwitchChanged:(UISwitch *)sender {
    (void)sender;
    [LSPlusHaptics selection];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    (void)tableView;
    return LSSchedulePickerSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    if (section == LSSchedulePickerSectionEnd) return self.endSwitch.isOn ? 2 : 1;
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    switch (section) {
        case LSSchedulePickerSectionStart: return @"Starts";
        case LSSchedulePickerSectionEnd: return @"Ends";
        case LSSchedulePickerSectionRepeat: return @"Repeat";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    if (section == LSSchedulePickerSectionStart) {
        return @"Pick the date and time when spoofing should turn on.";
    }
    if (section == LSSchedulePickerSectionEnd) {
        return @"Leave off to keep spoofing on until you stop it.";
    }
    if (section == LSSchedulePickerSectionRepeat) {
        return @"Repeat this schedule at the same times every day.";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == LSSchedulePickerSectionStart) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LSScheduleStartCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                         reuseIdentifier:@"LSScheduleStartCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundConfiguration = [UIBackgroundConfiguration listGroupedCellConfiguration];
            [cell.contentView addSubview:self.startPicker];
            [NSLayoutConstraint activateConstraints:@[
                [self.startPicker.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:8.0],
                [self.startPicker.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-8.0],
                [self.startPicker.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:8.0],
                [self.startPicker.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-8.0]
            ]];
        }
        return cell;
    }
    if (indexPath.section == LSSchedulePickerSectionEnd) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LSScheduleEndToggleCell"];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                             reuseIdentifier:@"LSScheduleEndToggleCell"];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.backgroundConfiguration = [UIBackgroundConfiguration listGroupedCellConfiguration];
                cell.textLabel.text = @"Stop at a set time";
                cell.accessoryView = self.endSwitch;
            }
            return cell;
        }
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LSScheduleEndPickerCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                         reuseIdentifier:@"LSScheduleEndPickerCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundConfiguration = [UIBackgroundConfiguration listGroupedCellConfiguration];
            [cell.contentView addSubview:self.endPicker];
            [NSLayoutConstraint activateConstraints:@[
                [self.endPicker.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:8.0],
                [self.endPicker.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-8.0],
                [self.endPicker.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:8.0],
                [self.endPicker.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-8.0]
            ]];
        }
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LSScheduleRepeatCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                     reuseIdentifier:@"LSScheduleRepeatCell"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundConfiguration = [UIBackgroundConfiguration listGroupedCellConfiguration];
        cell.textLabel.text = @"Repeat Daily";
        cell.accessoryView = self.repeatSwitch;
    }
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    if ((indexPath.section == LSSchedulePickerSectionStart) ||
        (indexPath.section == LSSchedulePickerSectionEnd && indexPath.row == 1)) {
        return 340.0;
    }
    return 44.0;
}

@end
