// LSpoof+ v2.5 — Calendar-style Schedules page.
#import "LSScheduleCenter.h"
#import "LSScheduleEditor.h"
#import "LSPlusMotion.h"
#import "LSPlusUnits.h"
#import "LSPlusUI.h"
#import "PersistenceManager.h"

typedef NS_ENUM(NSInteger, LSScheduleRowKind) {
    LSScheduleRowKindHeader = 0,
    LSScheduleRowKindStart,
    LSScheduleRowKindEnd,
    LSScheduleRowKindTarget,
    LSScheduleRowKindActions,
};

@interface LSScheduleCenterViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIScrollView *dayStrip;
@property (nonatomic, strong) NSMutableArray<UIButton *> *dayButtons;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong, nullable) NSDate *selectedDay;
@property (nonatomic, copy, nullable) NSString *expandedIdentifier;
@property (nonatomic, strong) NSArray<LSSchedule *> *visibleSchedules;
@property (nonatomic, assign) LSScheduleKind defaultKind;
@property (nonatomic, copy) NSString *defaultName;
@property (nonatomic, assign) CLLocationCoordinate2D defaultCoordinate;
@property (nonatomic, copy, nullable) NSDictionary *defaultRouteArchive;
@property (nonatomic, copy) NSString *defaultTargetSummary;
@end

@implementation LSScheduleCenterViewController

- (instancetype)initWithDefaultKind:(LSScheduleKind)kind
                               name:(NSString *)name
                         coordinate:(CLLocationCoordinate2D)coordinate
                       routeArchive:(nullable NSDictionary *)routeArchive
                     targetSummary:(NSString *)targetSummary {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _defaultKind = kind;
        _defaultName = [name copy] ?: @"Location";
        _defaultCoordinate = coordinate;
        _defaultRouteArchive = [routeArchive copy];
        _defaultTargetSummary = [targetSummary copy] ?: @"Current location";
        self.title = @"Schedules";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    // Follow the dylib's Light/Dark setting even when presented standalone.
    if (self.overrideUserInterfaceStyle == UIUserInterfaceStyleUnspecified) {
        self.overrideUserInterfaceStyle = [[PersistenceManager shared] isEffectiveDarkMode]
            ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    }
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self action:@selector(handleDone)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                             target:self action:@selector(handleAddTapped)];

    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        sheet.detents = @[UISheetPresentationControllerDetent.largeDetent,
                          UISheetPresentationControllerDetent.mediumDetent];
        sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 20.0;
    }

    self.dayStrip = [[UIScrollView alloc] init];
    self.dayStrip.translatesAutoresizingMaskIntoConstraints = NO;
    self.dayStrip.showsHorizontalScrollIndicator = NO;
    self.dayStrip.contentInset = UIEdgeInsetsMake(0, 16.0, 0, 16.0);
    [self.view addSubview:self.dayStrip];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 1, 44.0)];
    [self.view addSubview:self.tableView];

    [NSLayoutConstraint activateConstraints:@[
        [self.dayStrip.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8.0],
        [self.dayStrip.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.dayStrip.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.dayStrip.heightAnchor constraintEqualToConstant:92.0],
        [self.tableView.topAnchor constraintEqualToAnchor:self.dayStrip.bottomAnchor],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleSchedulesChanged)
                                                 name:LSSchedulerDidChangeNotification
                                               object:nil];
    [self rebuildDayStrip];
    [self reloadData];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)handleDone {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)handleSchedulesChanged {
    [self rebuildDayStrip];
    [self reloadData];
}

- (NSDate *)startOfDay:(NSDate *)date {
    NSCalendar *cal = [NSCalendar currentCalendar];
    return [cal startOfDayForDate:date];
}

- (void)rebuildDayStrip {
    for (UIView *v in self.dayStrip.subviews) [v removeFromSuperview];
    self.dayButtons = [NSMutableArray array];
    NSDate *today = [self startOfDay:[NSDate date]];
    NSArray<LSSchedule *> *all = [LSScheduler shared].upcomingSchedules;
    NSDateFormatter *weekday = [[NSDateFormatter alloc] init];
    weekday.dateFormat = @"EEE";
    NSDateFormatter *dayNum = [[NSDateFormatter alloc] init];
    dayNum.dateFormat = @"d";

    UIStackView *row = [[UIStackView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10.0;
    [self.dayStrip addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:self.dayStrip.contentLayoutGuide.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:self.dayStrip.contentLayoutGuide.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:self.dayStrip.contentLayoutGuide.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:self.dayStrip.contentLayoutGuide.trailingAnchor],
        [row.heightAnchor constraintEqualToAnchor:self.dayStrip.frameLayoutGuide.heightAnchor]
    ]];

    for (NSInteger i = 0; i < 14; i++) {
        NSDate *day = [[NSCalendar currentCalendar] dateByAddingUnit:NSCalendarUnitDay value:i toDate:today options:0];
        BOOL hasSchedule = NO;
        for (LSSchedule *s in all) {
            if ([[self startOfDay:s.startDate] isEqualToDate:day]) { hasSchedule = YES; break; }
        }
        BOOL selected = (self.selectedDay && [self.selectedDay isEqualToDate:day]);
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        button.tag = i;
        button.backgroundColor = selected ? UIColor.systemBlueColor : UIColor.secondarySystemGroupedBackgroundColor;
        button.layer.cornerRadius = 16.0;
        button.layer.cornerCurve = kCACornerCurveContinuous;
        button.layer.borderWidth = selected ? 0 : 0.5;
        button.layer.borderColor = [UIColor separatorColor].CGColor;
        UIColor *textColor = selected ? UIColor.whiteColor : UIColor.labelColor;

        UILabel *wd = [[UILabel alloc] init];
        wd.translatesAutoresizingMaskIntoConstraints = NO;
        wd.text = [weekday stringFromDate:day];
        wd.font = [UIFont systemFontOfSize:10.0 weight:UIFontWeightSemibold];
        wd.textColor = selected ? [UIColor.whiteColor colorWithAlphaComponent:0.85] : UIColor.secondaryLabelColor;
        wd.textAlignment = NSTextAlignmentCenter;
        [button addSubview:wd];

        UILabel *num = [[UILabel alloc] init];
        num.translatesAutoresizingMaskIntoConstraints = NO;
        num.text = [dayNum stringFromDate:day];
        num.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
        num.textColor = textColor;
        num.textAlignment = NSTextAlignmentCenter;
        [button addSubview:num];

        UIView *dot = [[UIView alloc] init];
        dot.translatesAutoresizingMaskIntoConstraints = NO;
        dot.backgroundColor = hasSchedule ? (selected ? UIColor.whiteColor : UIColor.systemBlueColor) : UIColor.clearColor;
        dot.layer.cornerRadius = 2.5;
        [button addSubview:dot];

        [NSLayoutConstraint activateConstraints:@[
            [button.widthAnchor constraintEqualToConstant:58.0],
            [wd.topAnchor constraintEqualToAnchor:button.topAnchor constant:10.0],
            [wd.centerXAnchor constraintEqualToAnchor:button.centerXAnchor],
            [num.topAnchor constraintEqualToAnchor:wd.bottomAnchor constant:2.0],
            [num.centerXAnchor constraintEqualToAnchor:button.centerXAnchor],
            [dot.topAnchor constraintEqualToAnchor:num.bottomAnchor constant:4.0],
            [dot.centerXAnchor constraintEqualToAnchor:button.centerXAnchor],
            [dot.widthAnchor constraintEqualToConstant:5.0],
            [dot.heightAnchor constraintEqualToConstant:5.0]
        ]];
        [button addTarget:self action:@selector(handleDayTapped:) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:button];
        [self.dayButtons addObject:button];
    }
}

- (void)handleDayTapped:(UIButton *)sender {
    NSDate *today = [self startOfDay:[NSDate date]];
    NSDate *day = [[NSCalendar currentCalendar] dateByAddingUnit:NSCalendarUnitDay value:sender.tag toDate:today options:0];
    [LSPlusHaptics selection];
    if (self.selectedDay && [self.selectedDay isEqualToDate:day]) {
        self.selectedDay = nil;
    } else {
        self.selectedDay = day;
    }
    [self rebuildDayStrip];
    [self reloadData];
}

- (void)reloadData {
    NSArray<LSSchedule *> *all = [LSScheduler shared].upcomingSchedules;
    if (self.selectedDay) {
        NSMutableArray<LSSchedule *> *filtered = [NSMutableArray array];
        for (LSSchedule *s in all) {
            if ([[self startOfDay:s.startDate] isEqualToDate:self.selectedDay]) [filtered addObject:s];
        }
        self.visibleSchedules = [filtered copy];
    } else {
        self.visibleSchedules = all;
    }
    [self.tableView reloadData];
}

#pragma mark - Rows

- (NSArray<NSNumber *> *)rowKindsForSchedule:(LSSchedule *)s {
    if (![self.expandedIdentifier isEqualToString:s.identifier]) return @[@(LSScheduleRowKindHeader)];
    return @[@(LSScheduleRowKindHeader), @(LSScheduleRowKindStart), @(LSScheduleRowKindEnd),
             @(LSScheduleRowKindTarget), @(LSScheduleRowKindActions)];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    (void)tableView;
    return self.visibleSchedules.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    if (section >= (NSInteger)self.visibleSchedules.count) return 0;
    LSSchedule *s = self.visibleSchedules[(NSUInteger)section];
    return (NSInteger)[self rowKindsForSchedule:s].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    if (section >= (NSInteger)self.visibleSchedules.count) return nil;
    LSSchedule *s = self.visibleSchedules[(NSUInteger)section];
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateStyle = NSDateFormatterMediumStyle;
    f.timeStyle = NSDateFormatterNoStyle;
    return [f stringFromDate:s.startDate] ?: @"Scheduled";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    if (section == (NSInteger)self.visibleSchedules.count - 1 && self.visibleSchedules.count == 0) {
        return @"Tap + to add a location or route schedule.";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LSSchedule *s = self.visibleSchedules[(NSUInteger)indexPath.section];
    LSScheduleRowKind kind = [self rowKindsForSchedule:s][(NSUInteger)indexPath.row].integerValue;
    NSDateFormatter *time = [[NSDateFormatter alloc] init];
    time.dateStyle = NSDateFormatterShortStyle;
    time.timeStyle = NSDateFormatterShortStyle;

    if (kind == LSScheduleRowKindHeader) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LSSchedHeader"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"LSSchedHeader"];
        }
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessoryType = UITableViewCellAccessoryNone;
        UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
        content.image = [UIImage systemImageNamed:s.kind == LSScheduleKindRoute ? @"map.fill" : @"mappin.circle.fill"];
        content.imageProperties.tintColor = s.kind == LSScheduleKindRoute ? UIColor.systemGreenColor : UIColor.systemBlueColor;
        content.imageProperties.reservedLayoutSize = CGSizeMake(28.0, 28.0);
        content.text = s.name;
        content.textProperties.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
        content.secondaryText = s.summary;
        content.secondaryTextProperties.font = [UIFont systemFontOfSize:12.0];
        content.secondaryTextProperties.color = UIColor.secondaryLabelColor;
        cell.contentConfiguration = content;
        UILabel *chevron = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 18, 18)];
        chevron.text = [self.expandedIdentifier isEqualToString:s.identifier] ? @"⌃" : @"⌄";
        chevron.textColor = UIColor.secondaryLabelColor;
        chevron.textAlignment = NSTextAlignmentCenter;
        cell.accessoryView = chevron;
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LSSchedDetail"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"LSSchedDetail"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.textLabel.font = [UIFont systemFontOfSize:14.0];
    cell.textLabel.textColor = UIColor.labelColor;
    cell.textLabel.numberOfLines = 0;

    if (kind == LSScheduleRowKindStart) {
        cell.textLabel.text = [NSString stringWithFormat:@"Starts: %@", [time stringFromDate:s.startDate] ?: @"—"];
    } else if (kind == LSScheduleRowKindEnd) {
        cell.textLabel.text = s.endDate
            ? [NSString stringWithFormat:@"Stops: %@", [time stringFromDate:s.endDate] ?: @"—"]
            : @"Stops: when you turn spoofing off";
    } else if (kind == LSScheduleRowKindTarget) {
        cell.textLabel.text = [NSString stringWithFormat:@"Target: %@",
                               s.kind == LSScheduleKindRoute
                                   ? (s.routeArchive[@"name"] ?: @"Saved route")
                                   : LSFormatCoordinate(s.coordinate)];
    } else {
        cell.textLabel.text = @"Edit · Duplicate · Delete";
        cell.textLabel.textColor = UIColor.systemBlueColor;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section >= (NSInteger)self.visibleSchedules.count) return;
    LSSchedule *s = self.visibleSchedules[(NSUInteger)indexPath.section];
    LSScheduleRowKind kind = [self rowKindsForSchedule:s][(NSUInteger)indexPath.row].integerValue;
    if (kind == LSScheduleRowKindHeader) {
        [LSPlusHaptics selection];
        BOOL expanding = ![self.expandedIdentifier isEqualToString:s.identifier];
        self.expandedIdentifier = expanding ? s.identifier : nil;
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:(NSUInteger)indexPath.section]
                      withRowAnimation:UITableViewRowAnimationAutomatic];
    } else if (kind == LSScheduleRowKindActions) {
        [self showActionsForSchedule:s];
    }
}

- (void)showActionsForSchedule:(LSSchedule *)s {
    [LSPlusUI presentActionMenuFrom:self
                              title:s.name
                            message:s.summary
                            options:@[@"Edit Schedule", @"Duplicate for Tomorrow", @"Delete Schedule"]
                         completion:^(NSInteger index) {
        [LSPlusHaptics selection];
        if (index == 0) {
            [self presentEditorForSchedule:s];
        } else if (index == 1) {
            NSDate *nextStart = [[NSCalendar currentCalendar] dateByAddingUnit:NSCalendarUnitDay
                                                                        value:1 toDate:s.startDate options:0];
            NSDate *nextEnd = s.endDate
                ? [[NSCalendar currentCalendar] dateByAddingUnit:NSCalendarUnitDay value:1 toDate:s.endDate options:0]
                : nil;
            if (s.kind == LSScheduleKindLocation) {
                [[LSScheduler shared] addLocationScheduleWithName:s.name coordinate:s.coordinate
                                                           start:nextStart end:nextEnd repeatsDaily:NO];
            } else if (s.routeArchive) {
                [[LSScheduler shared] addRouteScheduleWithName:s.name archive:s.routeArchive
                                                         start:nextStart end:nextEnd repeatsDaily:NO];
            }
        } else if (index == 2) {
            [[LSScheduler shared] cancelScheduleWithIdentifier:s.identifier];
            self.expandedIdentifier = nil;
            [self reloadData];
        }
    }];
}

- (void)handleAddTapped {
    [LSPlusHaptics selection];
    [self presentEditorForSchedule:nil];
}

- (void)presentEditorForSchedule:(nullable LSSchedule *)schedule {
    LSScheduleKind kind = schedule ? schedule.kind : self.defaultKind;
    NSString *name = schedule ? schedule.name : self.defaultName;
    CLLocationCoordinate2D coord = schedule ? schedule.coordinate : self.defaultCoordinate;
    NSDictionary *archive = schedule ? schedule.routeArchive : self.defaultRouteArchive;
    NSString *summary = schedule
        ? (schedule.kind == LSScheduleKindRoute
            ? [NSString stringWithFormat:@"%@ · %lu stops", schedule.name,
               (unsigned long)[schedule.routeArchive[@"stops"] count]]
            : LSFormatCoordinate(schedule.coordinate))
        : self.defaultTargetSummary;

    LSScheduleEditorViewController *editor = [[LSScheduleEditorViewController alloc]
        initWithSchedule:schedule kind:kind name:name coordinate:coord
           routeArchive:archive targetSummary:summary
              completion:^(BOOL applied) {
        (void)applied;
        [self reloadData];
    }];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    nav.overrideUserInterfaceStyle = self.overrideUserInterfaceStyle;
    editor.overrideUserInterfaceStyle = self.overrideUserInterfaceStyle;
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent,
                                                    UISheetPresentationControllerDetent.mediumDetent];
        nav.sheetPresentationController.prefersGrabberVisible = YES;
        nav.sheetPresentationController.preferredCornerRadius = 20.0;
    }
    [self presentViewController:nav animated:YES completion:nil];
}

@end
