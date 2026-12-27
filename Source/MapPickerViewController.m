#import "MapPickerViewController.h"
#import "MapPickerViewController+Private.h"
#import "LocationSpoofer.h"
#import "OverlayWindow.h"
#import "PersistenceManager.h"
#import "RouteSimulator.h"
#import "LSUpdateChecker.h"
#import "LSPlusActions.h"
#import "LSPlusUI.h"
#import "LSPlusMotion.h"
#import "LSPlusUnits.h"
#import "LSScheduleCenter.h"
#import "LSQuickSlots.h"
#import "LSScheduler.h"
#import "LSTrackIO.h"
#import "BookmarksManager.h"
#import "LSCrashGuard.h"

#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

static const CGFloat kLSCornerRadius = 20.0;
static const CGFloat kLSHorizontalInset = 16.0;
static const CGFloat kLSSuggestionRowHeight = 48.0;
static const CGFloat kLSSuggestionMaxHeight = 200.0;
static const CGFloat kLSMapHeight = 246.0;

typedef NS_ENUM(NSInteger, LSLocationSection) {
    LSLocationSectionStatus = 0,
    LSLocationSectionPreview,
    LSLocationSectionCoordinates,
    LSLocationSectionHeading,
    LSLocationSectionDrift,
    LSLocationSectionPreferences,
    LSLocationSectionSafety,
    LSLocationSectionActions,
    LSLocationSectionCount
};

@interface MapPickerViewController () <MKMapViewDelegate, UISearchBarDelegate, UITextFieldDelegate, MKLocalSearchCompleterDelegate, UITableViewDataSource, UITableViewDelegate>
- (void)ls_applyAppearanceIfNeeded;
- (void)ls_centerMapOnSelectedCoordinate;
- (void)ls_refreshLocationCellSubtitles;
@end

@implementation MapPickerViewController

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.hasSelectedCoordinate = NO;
    self.pendingRecentGeocodeKeys = [NSMutableSet set];
    self.bookmarkHeaderCache = [NSMutableDictionary dictionary];
    self.lastAppliedHeaderWidth = -1.0;

    PersistenceManager *store = [PersistenceManager shared];
    if ([store isSpoofingEnabled] || [store hasStoredCoordinate]) {
        self.selectedCoordinate = [store spoofCoordinate];
        self.hasSelectedCoordinate = YES;
    } else if (store.hasRealCoordinate && CLLocationCoordinate2DIsValid(store.lastRealCoordinate) && (store.lastRealCoordinate.latitude != 0 || store.lastRealCoordinate.longitude != 0)) {
        self.selectedCoordinate = store.lastRealCoordinate;
        self.hasSelectedCoordinate = YES;
    } else {
        LSSetHooksBypassed(YES);
        CLLocationManager *locManager = [[CLLocationManager alloc] init];
        CLLocation *loc = locManager.location;
        LSSetHooksBypassed(NO);
        if (loc && CLLocationCoordinate2DIsValid(loc.coordinate) && (loc.coordinate.latitude != 0 || loc.coordinate.longitude != 0)) {
            self.selectedCoordinate = loc.coordinate;
            self.hasSelectedCoordinate = YES;
            store.lastRealCoordinate = loc.coordinate;
            store.hasRealCoordinate = YES;
        } else {
            self.selectedCoordinate = CLLocationCoordinate2DMake(0, 0);
            self.hasSelectedCoordinate = NO;
        }
    }
    self.panelTab = LSMapPickerPanelTabMap;
    self.coordinateMode = LSMapPickerCoordinateModeStatic;

    [self buildInterface];
    [self buildStaticCells];
    [self buildRouteControls];
    [self buildBookmarksPanel];
    [self configureKeyboardToolbar];
    [self configureSearchCompleter];
    [self restoreSimulationUIIfNeeded];
    [self refreshStatusPill];
    [self syncFieldsFromCoordinate];

    self.altitudeField.text = [NSString stringWithFormat:@"%.0f m", store.altitude];
    self.headingSlider.value = (float)store.heading;
    [self updateHeadingLabel];
    [self updatePanelTabVisibility];

    self.fluctuationSwitch.on = store.fluctuationEnabled;
    self.fluctuationRadiusSlider.value = (float)store.fluctuationRadius;
    self.fluctuationRadiusLabel.text = [NSString stringWithFormat:@"%.0f m", store.fluctuationRadius];
    self.keepLastSpoofSwitch.on = store.keepLastSpoof;
    self.showRealLocationSwitch.on = store.showRealLocation;
    LSAppearancePreference pref = store.appearancePreference;
    self.themeSegmentedControl.selectedSegmentIndex = store.isEffectiveDarkMode ? 1 : 0;
    self.darkModeSwitch.on = store.isEffectiveDarkMode;
    if (@available(iOS 13.0, *)) {
        if (pref == LSAppearancePreferenceDark) self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        else if (pref == LSAppearancePreferenceLight) self.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        else self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    }
    [self refreshNeumorphicColorsForTraitCollection:[self ls_effectiveTraitCollection]];
    if (@available(iOS 13.0, *)) {
        self.lastAppliedAppearanceStyle = (NSInteger)[self ls_effectiveTraitCollection].userInterfaceStyle;
    }
    [self updateHeroStatusCell];
    [self updateDriftRadiusOverlay];

    if (@available(iOS 17.0, *)) {
        [LSCrashGuard runComponent:@"picker" block:^{
            SEL regSel = NSSelectorFromString(@"registerForTraitChanges:withAction:");
            Class styleTrait = NSClassFromString(@"UITraitUserInterfaceStyle");
            if (styleTrait && regSel && [self respondsToSelector:regSel]) {
                ((void (*)(id, SEL, NSArray<Class> *, SEL))objc_msgSend)(self, regSel, @[styleTrait], @selector(ls_handleSystemTraitChange));
            }
        }];
    }

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(ls_keyboardWillShow:) name:UIKeyboardWillShowNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(ls_keyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(ls_reloadVisibleTable) name:LSPlusStateDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(ls_reloadVisibleTable) name:LSQuickSlotsDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(ls_reloadVisibleTable) name:LSSchedulerDidChangeNotification object:nil];
}

- (void)ls_applyAppearanceIfNeeded {
    UITraitCollection *tc = [self ls_effectiveTraitCollection];
    NSInteger style = 0;
    if (@available(iOS 13.0, *)) style = (NSInteger)tc.userInterfaceStyle;
    if (style == self.lastAppliedAppearanceStyle) return;
    self.lastAppliedAppearanceStyle = style;
    [self refreshNeumorphicColorsForTraitCollection:tc];
    [self.tableView reloadData];
}

- (void)ls_handleSystemTraitChange {
    [self ls_applyAppearanceIfNeeded];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self ls_updateTableHeaderLayout];
    if (self.mapContainer && self.mapContainer.bounds.size.width > 0 && self.mapContainer.bounds.size.height > 0) {
        [MapPickerViewController updateNeumorphicShadowPathForView:self.mapContainer cornerRadius:kLSCornerRadius];
    }
    if (self.searchBar && self.searchBar.searchTextField.bounds.size.width > 0 && self.searchBar.searchTextField.bounds.size.height > 0) {
        [MapPickerViewController updateNeumorphicShadowPathForView:self.searchBar.searchTextField cornerRadius:12.0];
    }
    if (self.applyButton && self.applyButton.bounds.size.width > 0 && self.applyButton.bounds.size.height > 0) {
        [MapPickerViewController updateNeumorphicShadowPathForView:self.applyButton cornerRadius:18.0];
    }
    if (self.stopButton && self.stopButton.bounds.size.width > 0 && self.stopButton.bounds.size.height > 0) {
        [MapPickerViewController updateNeumorphicShadowPathForView:self.stopButton cornerRadius:14.0];
    }
    if (self.cancelButton && self.cancelButton.bounds.size.width > 0 && self.cancelButton.bounds.size.height > 0) {
        [MapPickerViewController updateNeumorphicShadowPathForView:self.cancelButton cornerRadius:14.0];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self ls_applyAppearanceIfNeeded];
        }
    }
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self.playbackRefreshTimer invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    _searchCompleter.delegate = nil;
    _mapView.delegate = nil;
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
    _suggestionsTableView.delegate = nil;
    _suggestionsTableView.dataSource = nil;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    LSSetHooksBypassed(YES);
    [LSOverlayManager setMapPickerVisible:YES];
    [self refreshStatusPill];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    LSSetHooksBypassed(YES);
    [self configureMapIfNeeded];
    [LSUpdateChecker checkForUpdatesAutomatically];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self ls_stopPlaybackRefreshTimer];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ls_centerMapOnSelectedCoordinate) object:nil];
    self.isAwaitingStopPin = NO;
    [self ls_finishDrawingDirectPath:NO];
    [LSOverlayManager restoreMapPickerSessionState];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [LSOverlayManager restoreMapPickerSessionState];
}

#pragma mark - SF Symbol Fallbacks

+ (UIImage *)systemImageNamedWithFallback:(NSString *)name configuration:(nullable UIImageConfiguration *)config {
    UIImage *img = config ? [UIImage systemImageNamed:name withConfiguration:config] : [UIImage systemImageNamed:name];
    if (img) return img;

    static NSDictionary<NSString *, NSString *> *fallbacks = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        fallbacks = @{
            @"globe.americas.fill": @"globe",
            @"mountain.2.fill": @"triangle.fill",
            @"circle.dashed": @"circle",
            @"location.fill.viewfinder": @"location.fill",
            @"flag.checkered": @"flag.fill",
            @"arrow.triangle.turn.up.right.diamond.fill": @"arrow.turn.up.right"
        };
    });

    NSString *fallbackName = fallbacks[name];
    if (fallbackName) {
        return config ? [UIImage systemImageNamed:fallbackName withConfiguration:config] : [UIImage systemImageNamed:fallbackName];
    }
    return nil;
}

+ (UIView *)iconBadgeWithSymbolName:(NSString *)symbolName backgroundColor:(UIColor *)bgColor {
    UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 30.0, 30.0)];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.backgroundColor = bgColor;
    UITraitCollection *tc = [self ls_resolvedTraitCollectionForView:badge];
    badge.layer.cornerRadius = 8.0;
    badge.layer.cornerCurve = kCACornerCurveContinuous;
    badge.layer.borderWidth = 0.5;
    badge.layer.borderColor = [[self neumorphicHighlightColor] resolvedColorWithTraitCollection:tc].CGColor;

    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIFontWeightSemibold];
    UIImage *image = [self systemImageNamedWithFallback:symbolName configuration:config];
    UIImageView *iv = [[UIImageView alloc] initWithImage:image];
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    iv.tintColor = UIColor.whiteColor;
    iv.contentMode = UIViewContentModeCenter;
    [badge addSubview:iv];

    [NSLayoutConstraint activateConstraints:@[
        [badge.widthAnchor constraintEqualToConstant:30.0],
        [badge.heightAnchor constraintEqualToConstant:30.0],
        [iv.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
        [iv.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor]
    ]];
    return badge;
}

+ (UIColor *)neumorphicBaseColor {
    // iOS systemGroupedBackground gives an exact native light/dark match.
    return UIColor.systemGroupedBackgroundColor;
}

+ (UIColor *)neumorphicSurfaceColor {
    // iOS secondarySystemGroupedBackground matches insetGrouped cell surfaces.
    return UIColor.secondarySystemGroupedBackgroundColor;
}

+ (UIColor *)neumorphicHighlightColor {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithWhite:1.0 alpha:0.08]
            : [UIColor colorWithWhite:0.0 alpha:0.06];
    }];
}

+ (UIColor *)neumorphicShadowColor {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithWhite:0.0 alpha:0.40]
            : [UIColor colorWithWhite:0.0 alpha:0.10];
    }];
}

+ (UIColor *)neumorphicHighlightShadowColor {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithWhite:1.0 alpha:0.13]
            : [UIColor colorWithWhite:1.0 alpha:0.95];
    }];
}

+ (UITraitCollection *)ls_resolvedTraitCollectionForView:(nullable UIView *)view {
    if (@available(iOS 13.0, *)) {
        if (view && view.traitCollection.userInterfaceStyle != UIUserInterfaceStyleUnspecified) {
            return view.traitCollection;
        }
        BOOL isDark = [[PersistenceManager shared] isEffectiveDarkMode];
        return [UITraitCollection traitCollectionWithUserInterfaceStyle:isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight];
    }
    return UITraitCollection.currentTraitCollection;
}

- (UITraitCollection *)ls_effectiveTraitCollection {
    if (@available(iOS 13.0, *)) {
        UIUserInterfaceStyle style = self.overrideUserInterfaceStyle;
        if (style == UIUserInterfaceStyleUnspecified) {
            style = self.traitCollection.userInterfaceStyle;
            if (style == UIUserInterfaceStyleUnspecified) {
                style = [[PersistenceManager shared] isEffectiveDarkMode] ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
            }
        }
        return [UITraitCollection traitCollectionWithUserInterfaceStyle:style];
    }
    return self.traitCollection;
}

+ (void)applyGroupedCellStyleToCell:(UITableViewCell *)cell traitCollection:(nullable UITraitCollection *)traitCollection {
    if (!cell) return;
    UITraitCollection *tc = traitCollection ?: [self ls_resolvedTraitCollectionForView:cell];
    BOOL highContrast = NO;
    if (@available(iOS 13.0, *)) {
        highContrast = (tc.accessibilityContrast == UIAccessibilityContrastHigh);
    }
    UIColor *surface = [[self neumorphicSurfaceColor] resolvedColorWithTraitCollection:tc];
    NSString *signature = [NSString stringWithFormat:@"%d-%@", highContrast, surface];
    static char lsGroupedCellStyleKey;
    if ([objc_getAssociatedObject(cell, &lsGroupedCellStyleKey) isEqualToString:signature]) return;
    objc_setAssociatedObject(cell, &lsGroupedCellStyleKey, signature, OBJC_ASSOCIATION_COPY_NONATOMIC);

    if (cell.layer.sublayers) {
        NSArray<CALayer *> *sublayers = [cell.layer.sublayers copy];
        for (CALayer *sub in sublayers) {
            if ([sub.name isEqualToString:@"LSNeumorphicHighlight"]) {
                [sub removeFromSuperlayer];
            }
        }
    }
    cell.layer.shadowOpacity = 0.0;
    cell.layer.shadowPath = NULL;
    cell.layer.borderWidth = highContrast ? 1.0 : 0.0;
    cell.layer.cornerRadius = 0.0;
    cell.layer.shouldRasterize = NO;
    cell.backgroundColor = UIColor.clearColor;
    cell.contentView.backgroundColor = UIColor.clearColor;

    UIBackgroundConfiguration *bgConfig = [UIBackgroundConfiguration listGroupedCellConfiguration];
    bgConfig.cornerRadius = 18.0;
    bgConfig.backgroundColor = surface;
    bgConfig.strokeColor = UIColor.clearColor;
    bgConfig.strokeWidth = 0.0;
    cell.backgroundConfiguration = bgConfig;
}

+ (void)applyNeumorphicCardStyleToView:(UIView *)view cornerRadius:(CGFloat)radius {
    if (!view) return;
    UITraitCollection *tc = [self ls_resolvedTraitCollectionForView:view];
    view.backgroundColor = [[self neumorphicSurfaceColor] resolvedColorWithTraitCollection:tc];
    view.layer.cornerRadius = radius;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.layer.borderWidth = 0.5;
    view.layer.borderColor = [[self neumorphicHighlightColor] resolvedColorWithTraitCollection:tc].CGColor;
    view.layer.shadowColor = [[self neumorphicShadowColor] resolvedColorWithTraitCollection:tc].CGColor;
    view.layer.shadowOffset = CGSizeMake(0.0, 2.0);
    view.layer.shadowRadius = 6.0;
    view.layer.shadowOpacity = 1.0;
    view.layer.masksToBounds = NO;
    view.layer.shouldRasterize = NO;

    // One subtle elevation shadow only — no counter-shadow highlight sublayer,
    // which caused muddy edges and shadow artifacts on appearance changes.
    if (view.layer.sublayers) {
        for (CALayer *sub in [view.layer.sublayers copy]) {
            if ([sub.name isEqualToString:@"LSNeumorphicHighlight"]) {
                [sub removeFromSuperlayer];
            }
        }
    }

    if (view.bounds.size.width > 0 && view.bounds.size.height > 0) {
        [self updateNeumorphicShadowPathForView:view cornerRadius:radius];
    }
}

+ (void)updateNeumorphicShadowPathForView:(UIView *)view cornerRadius:(CGFloat)radius {
    if (!view || view.bounds.size.width <= 0 || view.bounds.size.height <= 0) return;
    static char lsShadowBoundsKey;
    NSString *boundsKey = [NSString stringWithFormat:@"%.1fx%.1f@%.1f",
                           view.bounds.size.width, view.bounds.size.height, radius];
    if ([objc_getAssociatedObject(view, &lsShadowBoundsKey) isEqualToString:boundsKey]) return;
    objc_setAssociatedObject(view, &lsShadowBoundsKey, boundsKey, OBJC_ASSOCIATION_COPY_NONATOMIC);

    CGPathRef path = [UIBezierPath bezierPathWithRoundedRect:view.bounds cornerRadius:radius].CGPath;
    view.layer.shadowPath = path;

    if (view.layer.sublayers) {
        for (CALayer *sub in view.layer.sublayers) {
            if ([sub.name isEqualToString:@"LSNeumorphicHighlight"]) {
                sub.frame = view.bounds;
                sub.shadowPath = path;
                break;
            }
        }
    }
}

+ (void)refreshNeumorphicStyleForView:(UIView *)view cornerRadius:(CGFloat)radius {
    [self refreshNeumorphicStyleForView:view cornerRadius:radius traitCollection:nil];
}

+ (void)refreshNeumorphicStyleForView:(UIView *)view cornerRadius:(CGFloat)radius traitCollection:(nullable UITraitCollection *)traitCollection {
    if (!view) return;
    UITraitCollection *tc = traitCollection ?: [self ls_resolvedTraitCollectionForView:view];
    view.layer.shouldRasterize = NO;
    view.backgroundColor = [[self neumorphicSurfaceColor] resolvedColorWithTraitCollection:tc];
    view.layer.borderColor = [[self neumorphicHighlightColor] resolvedColorWithTraitCollection:tc].CGColor;
    view.layer.shadowColor = [[self neumorphicShadowColor] resolvedColorWithTraitCollection:tc].CGColor;
    if (view.layer.sublayers) {
        for (CALayer *sub in view.layer.sublayers) {
            if ([sub.name isEqualToString:@"LSNeumorphicHighlight"]) {
                sub.shadowColor = [[self neumorphicHighlightColor] resolvedColorWithTraitCollection:tc].CGColor;
                break;
            }
        }
    }
    [self updateNeumorphicShadowPathForView:view cornerRadius:radius];
}

+ (void)applyDebossedWellStyleToField:(UITextField *)field {
    [self applyDebossedWellStyleToField:field traitCollection:nil];
}

+ (void)applyDebossedWellStyleToField:(UITextField *)field traitCollection:(nullable UITraitCollection *)traitCollection {
    if (!field) return;
    UITraitCollection *tc = traitCollection ?: [self ls_resolvedTraitCollectionForView:field];
    BOOL isDark = (tc.userInterfaceStyle == UIUserInterfaceStyleDark);
    field.backgroundColor = isDark
        ? [UIColor colorWithRed:0.06 green:0.06 blue:0.08 alpha:0.95]
        : [UIColor colorWithRed:0.89 green:0.91 blue:0.94 alpha:0.95];
    field.textColor = [UIColor.labelColor resolvedColorWithTraitCollection:tc];
    field.layer.cornerRadius = 12.0;
    field.layer.cornerCurve = kCACornerCurveContinuous;
    field.layer.borderWidth = 0.5;
    field.layer.borderColor = (isDark
        ? [UIColor colorWithWhite:1.0 alpha:0.08]
        : [UIColor colorWithRed:0.72 green:0.76 blue:0.82 alpha:0.65]).CGColor;
    field.clipsToBounds = YES;
}

static const NSInteger kLSButtonStackTag = 9901;
static const NSInteger kLSButtonIconTag = 9902;
static const NSInteger kLSButtonLabelTag = 9903;

+ (void)configureActionButton:(UIButton *)button
                        title:(NSString *)title
                   symbolName:(nullable NSString *)symbolName
                   symbolSize:(CGFloat)symbolSize
                         font:(UIFont *)font
              foregroundColor:(UIColor *)fgColor {
    if (!button) return;
    [button setTitle:nil forState:UIControlStateNormal];
    [button setImage:nil forState:UIControlStateNormal];
    button.accessibilityLabel = title;

    UIView *existing = [button viewWithTag:kLSButtonStackTag];
    if (existing) {
        [existing removeFromSuperview];
    }

    UITraitCollection *tc = [self ls_resolvedTraitCollectionForView:button];
    UIColor *resolvedFG = [fgColor resolvedColorWithTraitCollection:tc];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.tag = kLSButtonStackTag;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 8.0;
    stack.userInteractionEnabled = NO;

    if (symbolName.length > 0) {
        UIImageSymbolConfiguration *symConfig = [UIImageSymbolConfiguration configurationWithPointSize:symbolSize weight:UIFontWeightBold];
        UIImage *img = [self systemImageNamedWithFallback:symbolName configuration:symConfig];
        if (img) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
            iv.tag = kLSButtonIconTag;
            iv.translatesAutoresizingMaskIntoConstraints = NO;
            iv.tintColor = resolvedFG;
            iv.contentMode = UIViewContentModeScaleAspectFit;
            [iv setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [stack addArrangedSubview:iv];
        }
    }

    UILabel *lbl = [[UILabel alloc] init];
    lbl.tag = kLSButtonLabelTag;
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    lbl.text = title;
    lbl.font = font;
    lbl.textColor = resolvedFG;
    lbl.textAlignment = NSTextAlignmentCenter;
    [stack addArrangedSubview:lbl];

    [button addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:button.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:button.leadingAnchor constant:12.0],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:button.trailingAnchor constant:-12.0]
    ]];
}

+ (void)updateActionButton:(UIButton *)button
                     title:(NSString *)title
                symbolName:(NSString *)symbolName {
    if (!button) return;
    button.accessibilityLabel = title;
    UILabel *lbl = (UILabel *)[button viewWithTag:kLSButtonLabelTag];
    if ([lbl isKindOfClass:[UILabel class]]) lbl.text = title;
    if (symbolName.length > 0) {
        UIImageView *iv = (UIImageView *)[button viewWithTag:kLSButtonIconTag];
        if ([iv isKindOfClass:[UIImageView class]]) {
            UIImage *img = [self systemImageNamedWithFallback:symbolName configuration:nil];
            iv.image = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
    }
}

+ (void)refreshActionButton:(UIButton *)button
            foregroundColor:(UIColor *)fgColor
            traitCollection:(nullable UITraitCollection *)traitCollection {
    if (!button) return;
    UITraitCollection *tc = traitCollection ?: [self ls_resolvedTraitCollectionForView:button];
    UIColor *resolvedFG = [fgColor resolvedColorWithTraitCollection:tc];
    UIImageView *iv = (UIImageView *)[button viewWithTag:kLSButtonIconTag];
    if ([iv isKindOfClass:[UIImageView class]]) {
        iv.tintColor = resolvedFG;
    }
    UILabel *lbl = (UILabel *)[button viewWithTag:kLSButtonLabelTag];
    if ([lbl isKindOfClass:[UILabel class]]) {
        lbl.textColor = resolvedFG;
    }
}

+ (void)makeButtonTactileNeumorphic:(UIButton *)button
                          baseColor:(UIColor *)baseColor
                     highlightColor:(UIColor *)hiColor
                        shadowColor:(UIColor *)shColor
                       cornerRadius:(CGFloat)radius {
    if (!button) return;
    UITraitCollection *tc = [self ls_resolvedTraitCollectionForView:button];
    button.backgroundColor = [baseColor resolvedColorWithTraitCollection:tc];
    button.layer.cornerRadius = radius;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.layer.borderWidth = 0.5;
    button.layer.borderColor = [hiColor resolvedColorWithTraitCollection:tc].CGColor;
    button.layer.shadowColor = [shColor resolvedColorWithTraitCollection:tc].CGColor;
    button.layer.shadowOffset = CGSizeMake(2.0, 3.5);
    button.layer.shadowRadius = 6.0;
    button.layer.shadowOpacity = 1.0;
    button.layer.masksToBounds = NO;
    button.layer.shouldRasterize = NO;
    [self updateNeumorphicShadowPathForView:button cornerRadius:radius];
}

- (void)handleButtonTouchDown:(UIButton *)sender {
    if (!sender) return;
    [LSPlusHaptics impactSoft];
    [LSPlusMotion animateRole:LSMotionRolePressIn animations:^{
        CGFloat scale = [LSPlusMotion scaleForRole:LSMotionRolePressIn];
        sender.transform = CGAffineTransformMakeScale(scale, scale);
        sender.layer.shadowOpacity = 0.16;
    } completion:nil];
}

- (void)handleButtonTouchUp:(UIButton *)sender {
    if (!sender) return;
    [LSPlusMotion animateRole:LSMotionRolePressOut animations:^{
        sender.transform = CGAffineTransformIdentity;
        sender.layer.shadowOpacity = 1.0;
    } completion:nil];
}

+ (UIColor *)liquidGlassCellBackgroundColor {
    return [self neumorphicSurfaceColor];
}

- (void)refreshNeumorphicColors {
    [self refreshNeumorphicColorsForTraitCollection:[self ls_effectiveTraitCollection]];
}

- (void)refreshNeumorphicColorsForTraitCollection:(UITraitCollection *)tc {
    if (!tc) {
        tc = [self ls_effectiveTraitCollection];
    }
    BOOL isDark = (tc.userInterfaceStyle == UIUserInterfaceStyleDark);
    self.view.backgroundColor = [[MapPickerViewController neumorphicBaseColor] resolvedColorWithTraitCollection:tc];
    self.tableView.separatorColor = [UIColor.separatorColor resolvedColorWithTraitCollection:tc];

    if (self.mapContainer) {
        [MapPickerViewController refreshNeumorphicStyleForView:self.mapContainer cornerRadius:kLSCornerRadius traitCollection:tc];
    }
    if (self.searchBar && self.searchBar.searchTextField) {
        [MapPickerViewController applyDebossedWellStyleToField:self.searchBar.searchTextField traitCollection:tc];
    }

    UIColor *segBg = isDark
        ? [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:0.95]
        : [UIColor colorWithRed:0.86 green:0.88 blue:0.92 alpha:0.95];
    UIColor *segThumb = isDark
        ? [UIColor colorWithRed:0.20 green:0.20 blue:0.24 alpha:1.0]
        : [UIColor colorWithWhite:1.0 alpha:0.98];
    UIColor *segBorder = [[MapPickerViewController neumorphicHighlightColor] resolvedColorWithTraitCollection:tc];
    UIColor *normalSegText = [UIColor.secondaryLabelColor resolvedColorWithTraitCollection:tc];
    UIColor *selectedSegText = [UIColor.labelColor resolvedColorWithTraitCollection:tc];

    if (self.panelTabSegment) {
        self.panelTabSegment.backgroundColor = segBg;
        self.panelTabSegment.selectedSegmentTintColor = segThumb;
        self.panelTabSegment.layer.borderColor = segBorder.CGColor;
        [self.panelTabSegment setTitleTextAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium],
            NSForegroundColorAttributeName: normalSegText
        } forState:UIControlStateNormal];
        [self.panelTabSegment setTitleTextAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: selectedSegText
        } forState:UIControlStateSelected];
    }
    if (self.themeSegmentedControl) {
        self.themeSegmentedControl.backgroundColor = segBg;
        self.themeSegmentedControl.selectedSegmentTintColor = segThumb;
        self.themeSegmentedControl.layer.borderColor = segBorder.CGColor;
        [self.themeSegmentedControl setTitleTextAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium],
            NSForegroundColorAttributeName: normalSegText
        } forState:UIControlStateNormal];
        [self.themeSegmentedControl setTitleTextAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold],
            NSForegroundColorAttributeName: selectedSegText
        } forState:UIControlStateSelected];
    }

    NSArray<UITableViewCell *> *groupedCells = @[
        self.heroStatusCell ?: (id)NSNull.null,
        self.previewCell ?: (id)NSNull.null,
        self.latitudeCell ?: (id)NSNull.null,
        self.longitudeCell ?: (id)NSNull.null,
        self.altitudeCell ?: (id)NSNull.null,
        self.headingCell ?: (id)NSNull.null,
        self.fluctuationCell ?: (id)NSNull.null,
        self.fluctuationRadiusCell ?: (id)NSNull.null,
        self.keepLastSpoofCell ?: (id)NSNull.null,
        self.showRealLocationCell ?: (id)NSNull.null,
        self.themeSelectionCell ?: (id)NSNull.null
    ];
    for (id obj in groupedCells) {
        if ([obj isKindOfClass:[UITableViewCell class]]) {
            [MapPickerViewController applyGroupedCellStyleToCell:(UITableViewCell *)obj traitCollection:tc];
        }
    }

    if (self.latitudeField) [MapPickerViewController applyDebossedWellStyleToField:self.latitudeField traitCollection:tc];
    if (self.longitudeField) [MapPickerViewController applyDebossedWellStyleToField:self.longitudeField traitCollection:tc];
    if (self.altitudeField) [MapPickerViewController applyDebossedWellStyleToField:self.altitudeField traitCollection:tc];

    if (self.applyButton) {
        self.applyButton.backgroundColor = [UIColor.systemBlueColor resolvedColorWithTraitCollection:tc];
        self.applyButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
        self.applyButton.layer.shadowColor = [UIColor colorWithRed:0.02 green:0.25 blue:0.65 alpha:0.25].CGColor;
        [MapPickerViewController refreshActionButton:self.applyButton foregroundColor:UIColor.whiteColor traitCollection:tc];
        [MapPickerViewController updateNeumorphicShadowPathForView:self.applyButton cornerRadius:18.0];
    }
    if (self.stopButton) {
        UIColor *red = [UIColor.systemRedColor resolvedColorWithTraitCollection:tc];
        self.stopButton.backgroundColor = [red colorWithAlphaComponent:0.14];
        self.stopButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.20].CGColor;
        self.stopButton.layer.shadowColor = [UIColor colorWithRed:0.65 green:0.0 blue:0.0 alpha:0.18].CGColor;
        [MapPickerViewController refreshActionButton:self.stopButton foregroundColor:UIColor.systemRedColor traitCollection:tc];
        [MapPickerViewController updateNeumorphicShadowPathForView:self.stopButton cornerRadius:14.0];
    }
    if (self.cancelButton) {
        [MapPickerViewController refreshNeumorphicStyleForView:self.cancelButton cornerRadius:14.0 traitCollection:tc];
        [MapPickerViewController refreshActionButton:self.cancelButton foregroundColor:UIColor.secondaryLabelColor traitCollection:tc];
    }
    if (self.suggestionsPanel) {
        self.suggestionsPanel.backgroundColor = isDark
            ? [UIColor colorWithWhite:0.12 alpha:0.97]
            : [UIColor colorWithWhite:1.0 alpha:0.97];
        self.suggestionsPanel.layer.borderColor = [UIColor.separatorColor resolvedColorWithTraitCollection:tc].CGColor;
    }
    if (self.mapHintLabel) {
        self.mapHintLabel.textColor = [UIColor.labelColor resolvedColorWithTraitCollection:tc];
        self.mapHintLabel.backgroundColor = [[UIColor.secondarySystemBackgroundColor resolvedColorWithTraitCollection:tc] colorWithAlphaComponent:0.92];
    }
    if (self.statusPill) {
        self.statusPill.layer.borderColor = [[UIColor.separatorColor resolvedColorWithTraitCollection:tc] colorWithAlphaComponent:0.3].CGColor;
        [self refreshStatusPill];
    }

    [self ls_refreshRouteNeumorphicStylesForTraitCollection:tc];
    [self ls_refreshBookmarksNeumorphicStylesForTraitCollection:tc];
}

- (void)ls_reloadVisibleTable {
    // Coalesce notification bursts to one pass per runloop and update only the
    // rows whose content can change, instead of tearing down the whole table.
    if (self.lsStateRefreshPending) return;
    self.lsStateRefreshPending = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.lsStateRefreshPending = NO;
        [strongSelf ls_refreshVisibleState];
    });
}

- (void)ls_refreshVisibleState {
    if (!self.isViewLoaded || !self.tableView.window) return;

    BOOL simulating = [LSRouteSimulator shared].isSimulating;
    [self refreshStatusPill];
    [self ls_refreshLocationCellSubtitles];

    if (self.panelTab == LSMapPickerPanelTabSaved) {
        [self.tableView reloadData];
    } else if (self.panelTab == LSMapPickerPanelTabRoute ||
               self.coordinateMode == LSMapPickerCoordinateModeRoute) {
        [self ls_updateRoutePlaybackCell];
        [self ls_updateRouteWaypointLabels];
        NSInteger toolRows = [self ls_routeToolsRowCount];
        if (simulating != self.lastSimulatingState || toolRows != self.lastRouteToolsRowCount) {
            self.lastSimulatingState = simulating;
            self.lastRouteToolsRowCount = toolRows;
            [self.tableView reloadData];
        } else {
            NSMutableArray<NSIndexPath *> *visible = [NSMutableArray array];
            for (NSIndexPath *path in [self.tableView indexPathsForVisibleRows]) {
                if (path.section == LSPlusRouteSectionControls ||
                    path.section == LSPlusRouteSectionTools) {
                    [visible addObject:path];
                }
            }
            if (visible.count) {
                [self.tableView reloadRowsAtIndexPaths:visible withRowAnimation:UITableViewRowAnimationNone];
            }
        }
    } else {
        NSMutableArray<NSIndexPath *> *visible = [NSMutableArray array];
        for (NSIndexPath *path in [self.tableView indexPathsForVisibleRows]) {
            UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:path];
            if (cell == self.wanderPatternCell || cell == self.unitsCell ||
                cell == self.showRealLocationCell || cell == self.safeZoneCell ||
                cell == self.safeZoneRadiusCell || cell == self.scheduleLocationCell ||
                cell == self.applyButtonCell || cell == self.stopButtonCell ||
                cell == self.cancelButtonCell || cell == self.heroStatusCell) {
                [visible addObject:path];
            }
        }
        if (visible.count) {
            [self.tableView reloadRowsAtIndexPaths:visible withRowAnimation:UITableViewRowAnimationNone];
        }
    }
    self.lastSimulatingState = simulating;
}

- (void)ls_playTaptic:(UIImpactFeedbackStyle)style {
    if (style == UIImpactFeedbackStyleHeavy || style == UIImpactFeedbackStyleMedium) {
        [LSPlusHaptics impactMedium];
    } else {
        [LSPlusHaptics impactLight];
    }
}

#pragma mark - Interface Setup

- (void)buildInterface {
    self.view.backgroundColor = [MapPickerViewController neumorphicBaseColor];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.showsVerticalScrollIndicator = YES;
    // Native scroll-vs-touch arbitration (matches UIKit's default table behavior).
    self.tableView.delaysContentTouches = YES;
    self.tableView.clipsToBounds = YES;
    self.tableView.contentInset = UIEdgeInsetsMake(0.0, 0.0, 28.0, 0.0);

    [self.view addSubview:self.tableView];

    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    [self buildHeaderAndMap];
    [self buildControls];

    UIView *tableFooter = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 54.0)];
    UIButton *updateButton = [UIButton buttonWithType:UIButtonTypeSystem];
    updateButton.translatesAutoresizingMaskIntoConstraints = NO;
    updateButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    [updateButton setTitle:[NSString stringWithFormat:@"LSpoof+ v%@ · Check for Updates", [LSUpdateChecker currentVersion]] forState:UIControlStateNormal];
    [updateButton setTitleColor:UIColor.secondaryLabelColor forState:UIControlStateNormal];
    [updateButton addTarget:self action:@selector(handleCheckForUpdatesTapped) forControlEvents:UIControlEventTouchUpInside];
    [tableFooter addSubview:updateButton];

    [NSLayoutConstraint activateConstraints:@[
        [updateButton.centerXAnchor constraintEqualToAnchor:tableFooter.centerXAnchor],
        [updateButton.centerYAnchor constraintEqualToAnchor:tableFooter.centerYAnchor],
        [updateButton.heightAnchor constraintEqualToConstant:36.0]
    ]];
    self.tableView.tableFooterView = tableFooter;
}

- (void)buildHeaderAndMap {
    UIView *tableHeader = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 420.0)];
    tableHeader.backgroundColor = UIColor.clearColor;
    self.tableHeaderContainer = tableHeader;

    // Header title row
    self.headerView = [[UIView alloc] init];
    self.headerView.translatesAutoresizingMaskIntoConstraints = NO;
    [tableHeader addSubview:self.headerView];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.text = @"Location Spoofer";
    self.titleLabel.font = [UIFont systemFontOfSize:26.0 weight:UIFontWeightBold];
    self.titleLabel.textColor = UIColor.labelColor;
    self.titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [self.headerView addSubview:self.titleLabel];

    self.subtitleLabel = [[UILabel alloc] init];
    self.subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.subtitleLabel.text = @"Choose where apps think you are";
    self.subtitleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightRegular];
    self.subtitleLabel.textColor = UIColor.secondaryLabelColor;
    [self.headerView addSubview:self.subtitleLabel];

    self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageConfiguration *closeConfig = [UIImageSymbolConfiguration configurationWithPointSize:26.0 weight:UIFontWeightRegular];
    UIImage *closeImage = [MapPickerViewController systemImageNamedWithFallback:@"xmark.circle.fill" configuration:closeConfig];
    [self.closeButton setImage:closeImage forState:UIControlStateNormal];
    self.closeButton.tintColor = UIColor.tertiaryLabelColor;
    self.closeButton.accessibilityLabel = @"Close";
    [self.closeButton addTarget:self action:@selector(handleCancel) forControlEvents:UIControlEventTouchUpInside];
    [self.headerView addSubview:self.closeButton];

    // Search bar
    self.searchBar = [[UISearchBar alloc] init];
    self.searchBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchBar.placeholder = @"Search city, address, or landmark";
    self.searchBar.delegate = self;
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchBar.backgroundImage = [[UIImage alloc] init];
    self.searchBar.backgroundColor = UIColor.clearColor;
    self.searchBar.tintColor = UIColor.systemBlueColor;
    self.searchBar.layoutMargins = UIEdgeInsetsZero;
    UITextField *tf = self.searchBar.searchTextField;
    tf.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    [MapPickerViewController applyDebossedWellStyleToField:tf];
    [tableHeader addSubview:self.searchBar];

    self.searchSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.searchSpinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchSpinner.hidesWhenStopped = YES;
    [tableHeader addSubview:self.searchSpinner];

    // Map container
    self.mapContainer = [[UIView alloc] init];
    self.mapContainer.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController applyNeumorphicCardStyleToView:self.mapContainer cornerRadius:kLSCornerRadius];
    [tableHeader addSubview:self.mapContainer];

    self.mapView = [[MKMapView alloc] initWithFrame:CGRectZero];
    self.mapView.translatesAutoresizingMaskIntoConstraints = NO;
    self.mapView.delegate = self;
    self.mapView.showsUserLocation = ![[PersistenceManager shared] isSpoofingEnabled];
    self.mapView.showsCompass = YES;
    self.mapView.showsScale = YES;
    self.mapView.layer.cornerRadius = kLSCornerRadius - 2.0;
    self.mapView.layer.cornerCurve = kCACornerCurveContinuous;
    self.mapView.layer.masksToBounds = YES;
    self.mapView.layoutMargins = UIEdgeInsetsMake(12.0, 12.0, 12.0, 12.0);
    [self.mapContainer addSubview:self.mapView];

    self.mapTapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleMapTap:)];
    self.mapLongPressGesture = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleMapLongPress:)];
    self.mapLongPressGesture.minimumPressDuration = 0.5;
    self.mapLongPressGesture.delegate = self;
    [self.mapTapGesture requireGestureRecognizerToFail:self.mapLongPressGesture];
    [self.mapView addGestureRecognizer:self.mapTapGesture];
    [self.mapView addGestureRecognizer:self.mapLongPressGesture];

    // Map hint badge
    self.mapHintLabel = [[UILabel alloc] init];
    self.mapHintLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.mapHintLabel.text = @"  Tap map or drag pin  ";
    self.mapHintLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    self.mapHintLabel.textColor = UIColor.labelColor;
    self.mapHintLabel.backgroundColor = [UIColor.secondarySystemBackgroundColor colorWithAlphaComponent:0.92];
    self.mapHintLabel.layer.cornerRadius = 12.0;
    self.mapHintLabel.layer.cornerCurve = kCACornerCurveContinuous;
    self.mapHintLabel.clipsToBounds = YES;
    self.mapHintLabel.textAlignment = NSTextAlignmentCenter;
    [self.mapContainer addSubview:self.mapHintLabel];

    self.mapSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.mapSpinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.mapSpinner.hidesWhenStopped = YES;
    self.mapSpinner.color = UIColor.systemGrayColor;
    [self.mapContainer addSubview:self.mapSpinner];

    // Status Pill
    self.statusPill = [[UIView alloc] init];
    self.statusPill.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusPill.layer.cornerRadius = 13.0;
    self.statusPill.layer.cornerCurve = kCACornerCurveContinuous;
    self.statusPill.clipsToBounds = YES;
    self.statusPill.userInteractionEnabled = YES;
    self.statusPill.backgroundColor = [UIColor.secondarySystemBackgroundColor colorWithAlphaComponent:0.92];
    self.statusPill.layer.borderWidth = 0.5;
    self.statusPill.layer.borderColor = [UIColor.separatorColor colorWithAlphaComponent:0.3].CGColor;
    [self.mapContainer addSubview:self.statusPill];

    UITapGestureRecognizer *pillTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleStatusPillTapped)];
    [self.statusPill addGestureRecognizer:pillTap];

    self.statusStackView = [[UIStackView alloc] init];
    self.statusStackView.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusStackView.axis = UILayoutConstraintAxisHorizontal;
    self.statusStackView.alignment = UIStackViewAlignmentCenter;
    self.statusStackView.spacing = 6.0;
    self.statusStackView.userInteractionEnabled = NO;
    [self.statusPill addSubview:self.statusStackView];

    self.statusDot = [[UIView alloc] init];
    self.statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusDot.layer.cornerRadius = 4.0;
    self.statusDot.layer.cornerCurve = kCACornerCurveContinuous;
    self.statusDot.clipsToBounds = YES;
    self.statusDot.backgroundColor = UIColor.systemOrangeColor;
    [self.statusStackView addArrangedSubview:self.statusDot];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    self.statusLabel.textColor = UIColor.labelColor;
    self.statusLabel.text = @"Spoofing inactive";
    [self.statusStackView addArrangedSubview:self.statusLabel];

    self.pillStopLabel = [[UILabel alloc] init];
    self.pillStopLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.pillStopLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightBold];
    self.pillStopLabel.textColor = UIColor.systemRedColor;
    self.pillStopLabel.text = @"· Stop";
    self.pillStopLabel.hidden = YES;
    [self.statusStackView addArrangedSubview:self.pillStopLabel];

    // Floating Search Suggestions Overlay
    self.suggestionsPanel = [[UIView alloc] init];
    self.suggestionsPanel.translatesAutoresizingMaskIntoConstraints = NO;
    self.suggestionsPanel.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithWhite:0.12 alpha:0.95]
            : [UIColor colorWithWhite:1.0 alpha:0.95];
    }];
    self.suggestionsPanel.layer.cornerRadius = 16.0;
    self.suggestionsPanel.layer.cornerCurve = kCACornerCurveContinuous;
    self.suggestionsPanel.clipsToBounds = YES;
    self.suggestionsPanel.layer.borderWidth = 0.5;
    self.suggestionsPanel.layer.borderColor = UIColor.separatorColor.CGColor;
    self.suggestionsPanel.hidden = YES;
    self.suggestionsPanel.alpha = 0.0;
    [tableHeader addSubview:self.suggestionsPanel];

    self.suggestionsTableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.suggestionsTableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.suggestionsTableView.dataSource = self;
    self.suggestionsTableView.delegate = self;
    self.suggestionsTableView.separatorInset = UIEdgeInsetsMake(0.0, 16.0, 0.0, 16.0);
    self.suggestionsTableView.rowHeight = kLSSuggestionRowHeight;
    self.suggestionsTableView.backgroundColor = UIColor.clearColor;
    self.suggestionsTableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeNone;
    [self.suggestionsTableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"LSSearchSuggestionCell"];
    [self.suggestionsPanel addSubview:self.suggestionsTableView];

    // Three tabs: Location, Route, Saved
    self.panelTabSegment = [[UISegmentedControl alloc] initWithItems:@[@"Location", @"Route", @"Saved"]];
    self.panelTabSegment.translatesAutoresizingMaskIntoConstraints = NO;
    self.panelTabSegment.selectedSegmentIndex = 0;
    self.panelTabSegment.apportionsSegmentWidthsByContent = NO;
    self.panelTabSegment.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:0.95]
            : [UIColor colorWithRed:0.86 green:0.88 blue:0.92 alpha:0.95];
    }];
    self.panelTabSegment.selectedSegmentTintColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithRed:0.20 green:0.20 blue:0.24 alpha:1.0]
            : [UIColor colorWithWhite:1.0 alpha:0.98];
    }];
    self.panelTabSegment.layer.cornerRadius = 12.0;
    self.panelTabSegment.layer.cornerCurve = kCACornerCurveContinuous;
    self.panelTabSegment.layer.borderWidth = 0.5;
    self.panelTabSegment.layer.borderColor = [MapPickerViewController neumorphicHighlightColor].CGColor;
    NSDictionary *normalSegAttrs = @{
        NSFontAttributeName: [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium],
        NSForegroundColorAttributeName: UIColor.secondaryLabelColor
    };
    NSDictionary *selectedSegAttrs = @{
        NSFontAttributeName: [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold],
        NSForegroundColorAttributeName: UIColor.labelColor
    };
    [self.panelTabSegment setTitleTextAttributes:normalSegAttrs forState:UIControlStateNormal];
    [self.panelTabSegment setTitleTextAttributes:selectedSegAttrs forState:UIControlStateSelected];
    [self.panelTabSegment addTarget:self action:@selector(handlePanelTabChanged:) forControlEvents:UIControlEventValueChanged];
    [tableHeader addSubview:self.panelTabSegment];

    self.coordinateModeSegment = [[UISegmentedControl alloc] initWithItems:@[@"Static", @"Route"]];

    // Header layout constraints
    self.searchBarHeightConstraint = [self.searchBar.heightAnchor constraintEqualToConstant:44.0];
    self.searchBarBottomConstraint = [self.mapContainer.topAnchor constraintEqualToAnchor:self.searchBar.bottomAnchor constant:8.0];
    self.mapHeightConstraint = [self.mapContainer.heightAnchor constraintEqualToConstant:kLSMapHeight];
    self.coordinateModeHeightConstraint = [self.coordinateModeSegment.heightAnchor constraintEqualToConstant:0.0];
    self.coordinateModeBottomConstraint = [self.coordinateModeSegment.bottomAnchor constraintEqualToAnchor:self.coordinateModeSegment.topAnchor];

    [NSLayoutConstraint activateConstraints:@[
        [self.headerView.topAnchor constraintEqualToAnchor:tableHeader.topAnchor constant:24.0],
        [self.headerView.leadingAnchor constraintEqualToAnchor:tableHeader.leadingAnchor constant:kLSHorizontalInset],
        [self.headerView.trailingAnchor constraintEqualToAnchor:tableHeader.trailingAnchor constant:-kLSHorizontalInset],

        [self.titleLabel.topAnchor constraintEqualToAnchor:self.headerView.topAnchor],
        [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.headerView.leadingAnchor],
        [self.titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.closeButton.leadingAnchor constant:-12.0],

        [self.closeButton.centerYAnchor constraintEqualToAnchor:self.titleLabel.centerYAnchor],
        [self.closeButton.trailingAnchor constraintEqualToAnchor:self.headerView.trailingAnchor constant:6.0],
        [self.closeButton.widthAnchor constraintEqualToConstant:44.0],
        [self.closeButton.heightAnchor constraintEqualToConstant:44.0],

        [self.subtitleLabel.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:3.0],
        [self.subtitleLabel.leadingAnchor constraintEqualToAnchor:self.headerView.leadingAnchor],
        [self.subtitleLabel.trailingAnchor constraintEqualToAnchor:self.headerView.trailingAnchor],
        [self.subtitleLabel.bottomAnchor constraintEqualToAnchor:self.headerView.bottomAnchor constant:-2.0],

        [self.searchBar.topAnchor constraintEqualToAnchor:self.headerView.bottomAnchor constant:4.0],
        [self.searchBar.leadingAnchor constraintEqualToAnchor:tableHeader.leadingAnchor constant:kLSHorizontalInset - 8.0],
        [self.searchBar.trailingAnchor constraintEqualToAnchor:tableHeader.trailingAnchor constant:-(kLSHorizontalInset - 8.0)],
        self.searchBarHeightConstraint,

        [self.searchSpinner.centerYAnchor constraintEqualToAnchor:self.searchBar.centerYAnchor],
        [self.searchSpinner.trailingAnchor constraintEqualToAnchor:self.searchBar.trailingAnchor constant:-16.0],

        self.searchBarBottomConstraint,
        [self.mapContainer.leadingAnchor constraintEqualToAnchor:tableHeader.leadingAnchor constant:kLSHorizontalInset],
        [self.mapContainer.trailingAnchor constraintEqualToAnchor:tableHeader.trailingAnchor constant:-kLSHorizontalInset],
        self.mapHeightConstraint,

        [self.mapView.topAnchor constraintEqualToAnchor:self.mapContainer.topAnchor],
        [self.mapView.leadingAnchor constraintEqualToAnchor:self.mapContainer.leadingAnchor],
        [self.mapView.trailingAnchor constraintEqualToAnchor:self.mapContainer.trailingAnchor],
        [self.mapView.bottomAnchor constraintEqualToAnchor:self.mapContainer.bottomAnchor],

        [self.mapHintLabel.bottomAnchor constraintEqualToAnchor:self.mapContainer.bottomAnchor constant:-10.0],
        [self.mapHintLabel.centerXAnchor constraintEqualToAnchor:self.mapContainer.centerXAnchor],

        [self.mapSpinner.centerXAnchor constraintEqualToAnchor:self.mapContainer.centerXAnchor],
        [self.mapSpinner.centerYAnchor constraintEqualToAnchor:self.mapContainer.centerYAnchor],

        [self.statusDot.widthAnchor constraintEqualToConstant:8.0],
        [self.statusDot.heightAnchor constraintEqualToConstant:8.0],

        [self.statusStackView.leadingAnchor constraintEqualToAnchor:self.statusPill.leadingAnchor constant:10.0],
        [self.statusStackView.trailingAnchor constraintEqualToAnchor:self.statusPill.trailingAnchor constant:-10.0],
        [self.statusStackView.topAnchor constraintEqualToAnchor:self.statusPill.topAnchor constant:4.0],
        [self.statusStackView.bottomAnchor constraintEqualToAnchor:self.statusPill.bottomAnchor constant:-4.0],

        [self.statusPill.topAnchor constraintEqualToAnchor:self.mapContainer.topAnchor constant:10.0],
        [self.statusPill.leadingAnchor constraintEqualToAnchor:self.mapContainer.leadingAnchor constant:10.0],
        [self.statusPill.trailingAnchor constraintLessThanOrEqualToAnchor:self.mapContainer.trailingAnchor constant:-50.0],
        [self.statusPill.heightAnchor constraintEqualToConstant:26.0],

        [self.suggestionsPanel.topAnchor constraintEqualToAnchor:self.mapContainer.topAnchor constant:4.0],
        [self.suggestionsPanel.leadingAnchor constraintEqualToAnchor:self.mapContainer.leadingAnchor constant:4.0],
        [self.suggestionsPanel.trailingAnchor constraintEqualToAnchor:self.mapContainer.trailingAnchor constant:-4.0],

        [self.suggestionsTableView.topAnchor constraintEqualToAnchor:self.suggestionsPanel.topAnchor],
        [self.suggestionsTableView.leadingAnchor constraintEqualToAnchor:self.suggestionsPanel.leadingAnchor],
        [self.suggestionsTableView.trailingAnchor constraintEqualToAnchor:self.suggestionsPanel.trailingAnchor],
        [self.suggestionsTableView.bottomAnchor constraintEqualToAnchor:self.suggestionsPanel.bottomAnchor],

        [self.panelTabSegment.topAnchor constraintEqualToAnchor:self.mapContainer.bottomAnchor constant:10.0],
        [self.panelTabSegment.leadingAnchor constraintEqualToAnchor:tableHeader.leadingAnchor constant:kLSHorizontalInset],
        [self.panelTabSegment.trailingAnchor constraintEqualToAnchor:tableHeader.trailingAnchor constant:-kLSHorizontalInset],
        [self.panelTabSegment.heightAnchor constraintEqualToConstant:34.0],
        [self.panelTabSegment.bottomAnchor constraintEqualToAnchor:tableHeader.bottomAnchor constant:-8.0]
    ]];

    self.suggestionsHeightConstraint = [self.suggestionsPanel.heightAnchor constraintEqualToConstant:0.0];
    self.suggestionsHeightConstraint.active = YES;

    self.tableView.tableHeaderView = tableHeader;
    [self ls_updateTableHeaderLayout];
}

- (void)ls_updateTableHeaderLayout {
    UIView *header = self.tableView.tableHeaderView;
    if (!header) return;

    CGFloat width = self.tableView.bounds.size.width;
    if (width <= 0) width = self.view.bounds.size.width;
    if (width <= 0) return;

    NSString *signature = [NSString stringWithFormat:@"%.1f-%.1f-%.1f-%.1f-%.1f-%d-%ld-%ld",
                           width,
                           self.suggestionsHeightConstraint.constant,
                           self.searchBarHeightConstraint.constant,
                           self.searchBarBottomConstraint.constant,
                           self.mapHeightConstraint.constant,
                           self.searchBar.hidden,
                           (long)self.panelTab,
                           (long)self.coordinateMode];
    if ([signature isEqualToString:self.lastHeaderLayoutSignature] &&
        fabs(header.frame.size.width - width) < 0.5) {
        return;
    }
    self.lastHeaderLayoutSignature = signature;

    CGRect frame = header.frame;
    frame.size.width = width;
    header.frame = frame;

    [header setNeedsLayout];
    [header layoutIfNeeded];

    CGFloat targetHeight = [header systemLayoutSizeFittingSize:CGSizeMake(width, 0)
                                 withHorizontalFittingPriority:UILayoutPriorityRequired
                                       verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;

    if (fabs(header.frame.size.height - targetHeight) > 0.5) {
        frame.size.height = targetHeight;
        header.frame = frame;
        self.tableView.tableHeaderView = header;
    }
}

- (void)buildControls {
    // Latitude text field
    self.latitudeField = [self ls_createInputTextFieldWithPlaceholder:@"Latitude (-90 to 90)"];
    [self.latitudeField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];

    // Longitude text field
    self.longitudeField = [self ls_createInputTextFieldWithPlaceholder:@"Longitude (-180 to 180)"];
    [self.longitudeField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];

    // Altitude text field
    self.altitudeField = [self ls_createInputTextFieldWithPlaceholder:@"e.g. 0 m"];
    [self.altitudeField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];

    // Heading slider and labels
    self.headingValueLabel = [[UILabel alloc] init];
    self.headingValueLabel.font = [UIFont monospacedDigitSystemFontOfSize:14.0 weight:UIFontWeightSemibold];
    self.headingValueLabel.textColor = UIColor.secondaryLabelColor;
    self.headingValueLabel.textAlignment = NSTextAlignmentRight;

    self.headingSlider = [[UISlider alloc] init];
    self.headingSlider.minimumValue = 0.0f;
    self.headingSlider.maximumValue = 359.0f;
    self.headingSlider.tintColor = UIColor.systemIndigoColor;
    [self.headingSlider addTarget:self action:@selector(handleHeadingSliderChanged:) forControlEvents:UIControlEventValueChanged];

    // Fluctuation controls
    self.fluctuationSwitch = [[UISwitch alloc] init];
    [self.fluctuationSwitch addTarget:self action:@selector(handleFluctuationToggle) forControlEvents:UIControlEventValueChanged];

    self.fluctuationRadiusLabel = [[UILabel alloc] init];
    self.fluctuationRadiusLabel.font = [UIFont monospacedDigitSystemFontOfSize:15.0 weight:UIFontWeightSemibold];
    self.fluctuationRadiusLabel.textColor = UIColor.secondaryLabelColor;
    self.fluctuationRadiusLabel.textAlignment = NSTextAlignmentRight;

    self.fluctuationRadiusSlider = [[UISlider alloc] init];
    self.fluctuationRadiusSlider.minimumValue = 5.0f;
    self.fluctuationRadiusSlider.maximumValue = 150.0f;
    self.fluctuationRadiusSlider.tintColor = UIColor.systemPurpleColor;
    [self.fluctuationRadiusSlider addTarget:self action:@selector(handleFluctuationRadiusSliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.fluctuationRadiusSlider addTarget:self action:@selector(handleFluctuationSliderTouchEnded:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];


    // Other switches
    self.keepLastSpoofSwitch = [[UISwitch alloc] init];
    [self.keepLastSpoofSwitch addTarget:self action:@selector(handleKeepLastSpoofToggle) forControlEvents:UIControlEventValueChanged];

    self.showRealLocationSwitch = [[UISwitch alloc] init];
    [self.showRealLocationSwitch addTarget:self action:@selector(handleShowRealLocationToggle) forControlEvents:UIControlEventValueChanged];

    // Action buttons
    self.applyButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.applyButton.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController configureActionButton:self.applyButton
                                             title:@"Save Settings"
                                        symbolName:@"checkmark.circle.fill"
                                        symbolSize:18.0
                                              font:[UIFont systemFontOfSize:17.0 weight:UIFontWeightBold]
                                   foregroundColor:UIColor.whiteColor];
    [MapPickerViewController makeButtonTactileNeumorphic:self.applyButton
                                               baseColor:UIColor.systemBlueColor
                                          highlightColor:[UIColor colorWithWhite:1.0 alpha:0.35]
                                             shadowColor:[UIColor colorWithRed:0.02 green:0.25 blue:0.65 alpha:0.45]
                                            cornerRadius:18.0];
    [self.applyButton addTarget:self action:@selector(handleApply) forControlEvents:UIControlEventTouchUpInside];
    [self.applyButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.applyButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    self.stopButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.stopButton.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController configureActionButton:self.stopButton
                                             title:@"Stop Spoofing"
                                        symbolName:@"stop.circle.fill"
                                        symbolSize:17.0
                                              font:[UIFont systemFontOfSize:16.0 weight:UIFontWeightBold]
                                   foregroundColor:UIColor.systemRedColor];
    [MapPickerViewController makeButtonTactileNeumorphic:self.stopButton
                                               baseColor:[UIColor.systemRedColor colorWithAlphaComponent:0.14]
                                          highlightColor:[UIColor colorWithWhite:1.0 alpha:0.20]
                                             shadowColor:[UIColor colorWithRed:0.65 green:0.0 blue:0.0 alpha:0.35]
                                            cornerRadius:14.0];
    [self.stopButton addTarget:self action:@selector(handleStopSpoofing) forControlEvents:UIControlEventTouchUpInside];
    [self.stopButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.stopButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    self.cancelButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.cancelButton.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController configureActionButton:self.cancelButton
                                             title:@"Cancel"
                                        symbolName:nil
                                        symbolSize:0.0
                                              font:[UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium]
                                   foregroundColor:UIColor.secondaryLabelColor];
    [MapPickerViewController makeButtonTactileNeumorphic:self.cancelButton
                                               baseColor:[MapPickerViewController neumorphicSurfaceColor]
                                          highlightColor:[MapPickerViewController neumorphicHighlightColor]
                                             shadowColor:[MapPickerViewController neumorphicShadowColor]
                                            cornerRadius:14.0];
    [self.cancelButton addTarget:self action:@selector(handleCancel) forControlEvents:UIControlEventTouchUpInside];
    [self.cancelButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.cancelButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
}

- (UITextField *)ls_createInputTextFieldWithPlaceholder:(NSString *)placeholder {
    UITextField *field = [[UITextField alloc] init];
    field.translatesAutoresizingMaskIntoConstraints = NO;
    field.placeholder = placeholder;
    field.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.font = [UIFont monospacedDigitSystemFontOfSize:15.0 weight:UIFontWeightRegular];
    field.textColor = UIColor.labelColor;
    field.textAlignment = NSTextAlignmentRight;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.delegate = self;
    [MapPickerViewController applyDebossedWellStyleToField:field];
    return field;
}

#pragma mark - Retained Static Cells Setup

- (void)buildStaticCells {
    // 0: Hero Status Card (Big Active / Inactive indicator & switch)
    self.heroStatusCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    self.heroStatusCell.selectionStyle = UITableViewCellSelectionStyleNone;
    [MapPickerViewController applyGroupedCellStyleToCell:self.heroStatusCell traitCollection:[self ls_effectiveTraitCollection]];

    self.heroStatusSwitch = [[UISwitch alloc] init];
    [self.heroStatusSwitch addTarget:self action:@selector(handleHeroStatusSwitchToggled:) forControlEvents:UIControlEventValueChanged];
    self.heroStatusCell.accessoryView = self.heroStatusSwitch;

    self.heroStatusDot = [[UIView alloc] init];
    self.heroStatusDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.heroStatusDot.layer.cornerRadius = 9.0;
    self.heroStatusDot.backgroundColor = UIColor.systemOrangeColor;
    [self.heroStatusCell.contentView addSubview:self.heroStatusDot];

    self.heroStatusTitleLabel = [[UILabel alloc] init];
    self.heroStatusTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.heroStatusTitleLabel.text = @"Spoofing Inactive";
    self.heroStatusTitleLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
    self.heroStatusTitleLabel.textColor = UIColor.labelColor;
    [self.heroStatusCell.contentView addSubview:self.heroStatusTitleLabel];

    self.heroStatusSubtitleLabel = [[UILabel alloc] init];
    self.heroStatusSubtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.heroStatusSubtitleLabel.text = @"Using device native GPS · Toggle to activate";
    self.heroStatusSubtitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    self.heroStatusSubtitleLabel.textColor = UIColor.secondaryLabelColor;
    self.heroStatusSubtitleLabel.numberOfLines = 0;
    self.heroStatusSubtitleLabel.lineBreakMode = NSLineBreakByWordWrapping;
    [self.heroStatusCell.contentView addSubview:self.heroStatusSubtitleLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.heroStatusDot.leadingAnchor constraintEqualToAnchor:self.heroStatusCell.contentView.leadingAnchor constant:16.0],
        [self.heroStatusDot.centerYAnchor constraintEqualToAnchor:self.heroStatusCell.contentView.centerYAnchor],
        [self.heroStatusDot.widthAnchor constraintEqualToConstant:14.0],
        [self.heroStatusDot.heightAnchor constraintEqualToConstant:14.0],

        [self.heroStatusTitleLabel.leadingAnchor constraintEqualToAnchor:self.heroStatusDot.trailingAnchor constant:12.0],
        [self.heroStatusTitleLabel.topAnchor constraintEqualToAnchor:self.heroStatusCell.contentView.topAnchor constant:12.0],
        [self.heroStatusTitleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.heroStatusCell.contentView.trailingAnchor constant:-8.0],

        [self.heroStatusSubtitleLabel.leadingAnchor constraintEqualToAnchor:self.heroStatusTitleLabel.leadingAnchor],
        [self.heroStatusSubtitleLabel.topAnchor constraintEqualToAnchor:self.heroStatusTitleLabel.bottomAnchor constant:3.0],
        [self.heroStatusSubtitleLabel.bottomAnchor constraintEqualToAnchor:self.heroStatusCell.contentView.bottomAnchor constant:-12.0],
        [self.heroStatusSubtitleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.heroStatusCell.contentView.trailingAnchor constant:-8.0]
    ]];

    // 1: Target Coordinate Preview & Bookmark Cell
    self.previewCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    self.previewCell.selectionStyle = UITableViewCellSelectionStyleNone;
    [MapPickerViewController applyGroupedCellStyleToCell:self.previewCell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *previewBadge = [MapPickerViewController iconBadgeWithSymbolName:@"mappin.and.ellipse" backgroundColor:UIColor.systemRedColor];
    [self.previewCell.contentView addSubview:previewBadge];


    UILabel *previewTitle = [[UILabel alloc] init];
    previewTitle.translatesAutoresizingMaskIntoConstraints = NO;
    previewTitle.text = @"Target Coordinate";
    previewTitle.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    previewTitle.textColor = UIColor.labelColor;
    [self.previewCell.contentView addSubview:previewTitle];

    self.previewCoordLabel = [[UILabel alloc] init];
    self.previewCoordLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewCoordLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightRegular];
    self.previewCoordLabel.textColor = UIColor.secondaryLabelColor;
    [self.previewCell.contentView addSubview:self.previewCoordLabel];

    UIButton *bmBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    bmBtn.translatesAutoresizingMaskIntoConstraints = NO;
    UIImage *bmIcon = [MapPickerViewController systemImageNamedWithFallback:@"bookmark.fill" configuration:[UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIFontWeightSemibold]];
    [bmBtn setImage:bmIcon forState:UIControlStateNormal];
    bmBtn.tintColor = UIColor.systemYellowColor;
    bmBtn.accessibilityLabel = @"Save Bookmark";
    [bmBtn addTarget:self action:@selector(handleBookmarkSaveTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCell.contentView addSubview:bmBtn];

    [NSLayoutConstraint activateConstraints:@[
        [previewBadge.leadingAnchor constraintEqualToAnchor:self.previewCell.contentView.leadingAnchor constant:16.0],
        [previewBadge.centerYAnchor constraintEqualToAnchor:self.previewCell.contentView.centerYAnchor],

        [previewTitle.leadingAnchor constraintEqualToAnchor:previewBadge.trailingAnchor constant:12.0],
        [previewTitle.topAnchor constraintEqualToAnchor:self.previewCell.contentView.topAnchor constant:10.0],

        [self.previewCoordLabel.leadingAnchor constraintEqualToAnchor:previewTitle.leadingAnchor],
        [self.previewCoordLabel.topAnchor constraintEqualToAnchor:previewTitle.bottomAnchor constant:3.0],
        [self.previewCoordLabel.bottomAnchor constraintEqualToAnchor:self.previewCell.contentView.bottomAnchor constant:-10.0],
        [self.previewCoordLabel.trailingAnchor constraintLessThanOrEqualToAnchor:bmBtn.leadingAnchor constant:-8.0],

        [bmBtn.trailingAnchor constraintEqualToAnchor:self.previewCell.contentView.trailingAnchor constant:-16.0],
        [bmBtn.centerYAnchor constraintEqualToAnchor:self.previewCell.contentView.centerYAnchor],
        [bmBtn.widthAnchor constraintEqualToConstant:36.0],
        [bmBtn.heightAnchor constraintEqualToConstant:36.0]
    ]];

    // 1: Coordinate Inputs (Latitude, Longitude, Altitude)
    self.latitudeCell = [self ls_createCoordinateCellWithBadgeSymbol:@"location.north.fill"
                                                          badgeColor:UIColor.systemBlueColor
                                                               title:@"Latitude"
                                                           textField:self.latitudeField];

    self.longitudeCell = [self ls_createCoordinateCellWithBadgeSymbol:@"globe.americas.fill"
                                                           badgeColor:UIColor.systemTealColor
                                                                title:@"Longitude"
                                                            textField:self.longitudeField];

    self.altitudeCell = [self ls_createCoordinateCellWithBadgeSymbol:@"mountain.2.fill"
                                                          badgeColor:UIColor.systemOrangeColor
                                                               title:@"Altitude"
                                                           textField:self.altitudeField];

    // 2: Heading Slider Cell
    self.headingCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.headingCell.selectionStyle = UITableViewCellSelectionStyleNone;
    [MapPickerViewController applyGroupedCellStyleToCell:self.headingCell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *headingBadge = [MapPickerViewController iconBadgeWithSymbolName:@"safari.fill" backgroundColor:UIColor.systemIndigoColor];
    [self.headingCell.contentView addSubview:headingBadge];

    UILabel *headingLbl = [[UILabel alloc] init];
    headingLbl.translatesAutoresizingMaskIntoConstraints = NO;
    headingLbl.text = @"Heading";
    headingLbl.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    headingLbl.textColor = UIColor.labelColor;
    [self.headingCell.contentView addSubview:headingLbl];

    UILabel *headingSub = [[UILabel alloc] init];
    headingSub.translatesAutoresizingMaskIntoConstraints = NO;
    headingSub.text = @"Facing direction (0°–359°)";
    headingSub.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    headingSub.textColor = UIColor.secondaryLabelColor;
    headingSub.numberOfLines = 0;
    headingSub.lineBreakMode = NSLineBreakByWordWrapping;
    [self.headingCell.contentView addSubview:headingSub];

    self.headingValueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.headingCell.contentView addSubview:self.headingValueLabel];

    self.headingSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [self.headingCell.contentView addSubview:self.headingSlider];

    [NSLayoutConstraint activateConstraints:@[
        [headingBadge.leadingAnchor constraintEqualToAnchor:self.headingCell.contentView.leadingAnchor constant:16.0],
        [headingBadge.topAnchor constraintEqualToAnchor:self.headingCell.contentView.topAnchor constant:12.0],

        [headingLbl.leadingAnchor constraintEqualToAnchor:headingBadge.trailingAnchor constant:12.0],
        [headingLbl.topAnchor constraintEqualToAnchor:self.headingCell.contentView.topAnchor constant:10.0],

        [self.headingValueLabel.trailingAnchor constraintEqualToAnchor:self.headingCell.contentView.trailingAnchor constant:-16.0],
        [self.headingValueLabel.centerYAnchor constraintEqualToAnchor:headingLbl.centerYAnchor],
        [self.headingValueLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:headingLbl.trailingAnchor constant:8.0],

        [headingSub.leadingAnchor constraintEqualToAnchor:headingLbl.leadingAnchor],
        [headingSub.topAnchor constraintEqualToAnchor:headingLbl.bottomAnchor constant:2.0],
        [headingSub.trailingAnchor constraintEqualToAnchor:self.headingCell.contentView.trailingAnchor constant:-16.0],

        [self.headingSlider.topAnchor constraintEqualToAnchor:headingSub.bottomAnchor constant:10.0],
        [self.headingSlider.leadingAnchor constraintEqualToAnchor:self.headingCell.contentView.leadingAnchor constant:16.0],
        [self.headingSlider.trailingAnchor constraintEqualToAnchor:self.headingCell.contentView.trailingAnchor constant:-16.0],
        [self.headingSlider.bottomAnchor constraintEqualToAnchor:self.headingCell.contentView.bottomAnchor constant:-12.0]
    ]];

    // 3: Options (Fluctuation, Radius, Keep Last, Show Real, Theme)
    self.fluctuationCell = [self ls_createToggleCellWithBadgeSymbol:@"waveform.path"
                                                         badgeColor:UIColor.systemPurpleColor
                                                              title:@"Location Fluctuation"
                                                            subtitle:@"Turn on movement inside the drift radius"
                                                             control:self.fluctuationSwitch];

    self.fluctuationRadiusCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.fluctuationRadiusCell.selectionStyle = UITableViewCellSelectionStyleNone;
    [MapPickerViewController applyGroupedCellStyleToCell:self.fluctuationRadiusCell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *radiusBadge = [MapPickerViewController iconBadgeWithSymbolName:@"circle.dashed" backgroundColor:[UIColor.systemPurpleColor colorWithAlphaComponent:0.75]];
    [self.fluctuationRadiusCell.contentView addSubview:radiusBadge];

    UILabel *radiusTitle = [[UILabel alloc] init];
    radiusTitle.translatesAutoresizingMaskIntoConstraints = NO;
    radiusTitle.text = @"Drift Radius";
    radiusTitle.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    radiusTitle.textColor = UIColor.labelColor;
    [self.fluctuationRadiusCell.contentView addSubview:radiusTitle];

    self.fluctuationRadiusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.fluctuationRadiusCell.contentView addSubview:self.fluctuationRadiusLabel];

    self.fluctuationRadiusSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [self.fluctuationRadiusCell.contentView addSubview:self.fluctuationRadiusSlider];

    [NSLayoutConstraint activateConstraints:@[
        [radiusBadge.leadingAnchor constraintEqualToAnchor:self.fluctuationRadiusCell.contentView.leadingAnchor constant:16.0],
        [radiusBadge.topAnchor constraintEqualToAnchor:self.fluctuationRadiusCell.contentView.topAnchor constant:12.0],

        [radiusTitle.leadingAnchor constraintEqualToAnchor:radiusBadge.trailingAnchor constant:12.0],
        [radiusTitle.centerYAnchor constraintEqualToAnchor:radiusBadge.centerYAnchor],

        [self.fluctuationRadiusLabel.trailingAnchor constraintEqualToAnchor:self.fluctuationRadiusCell.contentView.trailingAnchor constant:-16.0],
        [self.fluctuationRadiusLabel.centerYAnchor constraintEqualToAnchor:radiusBadge.centerYAnchor],
        [self.fluctuationRadiusLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:radiusTitle.trailingAnchor constant:8.0],

        [self.fluctuationRadiusSlider.topAnchor constraintEqualToAnchor:radiusBadge.bottomAnchor constant:10.0],
        [self.fluctuationRadiusSlider.leadingAnchor constraintEqualToAnchor:self.fluctuationRadiusCell.contentView.leadingAnchor constant:16.0],
        [self.fluctuationRadiusSlider.trailingAnchor constraintEqualToAnchor:self.fluctuationRadiusCell.contentView.trailingAnchor constant:-16.0],
        [self.fluctuationRadiusSlider.bottomAnchor constraintEqualToAnchor:self.fluctuationRadiusCell.contentView.bottomAnchor constant:-12.0]
    ]];


    self.keepLastSpoofCell = [self ls_createToggleCellWithBadgeSymbol:@"clock.arrow.circlepath"
                                                           badgeColor:UIColor.systemGreenColor
                                                                title:@"Keep Last Location"
                                                             subtitle:@"Persist coordinate across app relaunches"
                                                              control:self.keepLastSpoofSwitch];

    self.showRealLocationCell = [self ls_createToggleCellWithBadgeSymbol:@"location.fill.viewfinder"
                                                              badgeColor:UIColor.systemBlueColor
                                                                   title:@"Show Real Location"
                                                                subtitle:@"Display native GPS blue dot on map"
                                                                 control:self.showRealLocationSwitch];

    // Light / Dark appearance selection
    self.themeSegmentedControl = [[UISegmentedControl alloc] initWithItems:@[@"Light", @"Dark"]];
    self.themeSegmentedControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.themeSegmentedControl.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:0.95]
            : [UIColor colorWithRed:0.86 green:0.88 blue:0.92 alpha:0.95];
    }];
    self.themeSegmentedControl.selectedSegmentTintColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithRed:0.20 green:0.20 blue:0.24 alpha:1.0]
            : [UIColor colorWithWhite:1.0 alpha:0.98];
    }];
    self.themeSegmentedControl.layer.cornerRadius = 8.0;
    self.themeSegmentedControl.layer.cornerCurve = kCACornerCurveContinuous;
    self.themeSegmentedControl.layer.borderWidth = 0.5;
    self.themeSegmentedControl.layer.borderColor = [MapPickerViewController neumorphicHighlightColor].CGColor;
    LSAppearancePreference initialPref = [[PersistenceManager shared] appearancePreference];
    if (initialPref == LSAppearancePreferenceLight) {
        self.themeSegmentedControl.selectedSegmentIndex = 1;
    } else if (initialPref == LSAppearancePreferenceDark) {
        self.themeSegmentedControl.selectedSegmentIndex = 2;
    } else {
        self.themeSegmentedControl.selectedSegmentIndex = 0;
    }
    [self.themeSegmentedControl addTarget:self action:@selector(handleThemeChanged:) forControlEvents:UIControlEventValueChanged];

    self.themeSelectionCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.themeSelectionCell.selectionStyle = UITableViewCellSelectionStyleNone;
    [MapPickerViewController applyGroupedCellStyleToCell:self.themeSelectionCell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *themeBadge = [MapPickerViewController iconBadgeWithSymbolName:@"circle.righthalf.filled" backgroundColor:UIColor.systemIndigoColor];
    [self.themeSelectionCell.contentView addSubview:themeBadge];

    UILabel *themeTitle = [[UILabel alloc] init];
    themeTitle.translatesAutoresizingMaskIntoConstraints = NO;
    themeTitle.text = @"Appearance";
    themeTitle.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightRegular];
    themeTitle.textColor = UIColor.labelColor;
    themeTitle.adjustsFontSizeToFitWidth = YES;
    themeTitle.minimumScaleFactor = 0.80;
    [themeTitle setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.themeSelectionCell.contentView addSubview:themeTitle];

    [self.themeSelectionCell.contentView addSubview:self.themeSegmentedControl];

    [NSLayoutConstraint activateConstraints:@[
        [themeBadge.leadingAnchor constraintEqualToAnchor:self.themeSelectionCell.contentView.leadingAnchor constant:16.0],
        [themeBadge.centerYAnchor constraintEqualToAnchor:self.themeSelectionCell.contentView.centerYAnchor],

        [themeTitle.leadingAnchor constraintEqualToAnchor:themeBadge.trailingAnchor constant:12.0],
        [themeTitle.centerYAnchor constraintEqualToAnchor:self.themeSelectionCell.contentView.centerYAnchor],
        [themeTitle.trailingAnchor constraintLessThanOrEqualToAnchor:self.themeSegmentedControl.leadingAnchor constant:-8.0],

        [self.themeSegmentedControl.trailingAnchor constraintEqualToAnchor:self.themeSelectionCell.contentView.trailingAnchor constant:-16.0],
        [self.themeSegmentedControl.centerYAnchor constraintEqualToAnchor:self.themeSelectionCell.contentView.centerYAnchor],
        [self.themeSegmentedControl.widthAnchor constraintEqualToConstant:164.0],
        [self.themeSegmentedControl.heightAnchor constraintEqualToConstant:32.0],

        [self.themeSelectionCell.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:52.0]
    ]];

    self.darkModeSwitch = [[UISwitch alloc] init];
    self.darkModeSwitch.on = [[PersistenceManager shared] isEffectiveDarkMode];
    [self.darkModeSwitch addTarget:self action:@selector(handleDarkModeToggled:) forControlEvents:UIControlEventValueChanged];
    self.darkModeCell = self.themeSelectionCell;

    // GPS Drift pattern, Preferences and Safety rows (grouped by what they affect)
    self.wanderPatternCell = [self ls_createMenuCellWithTitle:@"Drift Pattern"
                                                    subtitle:@"Natural drift"
                                                  symbolName:@"dpad"
                                                   tintColor:UIColor.systemPurpleColor];
    self.unitsCell = [self ls_createMenuCellWithTitle:@"Units"
                                            subtitle:@"Automatic"
                                          symbolName:@"ruler"
                                           tintColor:UIColor.systemTealColor];
    self.scheduleLocationCell = [self ls_createMenuCellWithTitle:@"Schedule Location"
                                                       subtitle:@"Start later, stop at a time, or repeat daily"
                                                     symbolName:@"clock.fill"
                                                      tintColor:UIColor.systemBlueColor];
    self.joystickCell = [self ls_createDisclosureCellWithBadgeSymbol:@"gamecontroller.fill"
                                                         badgeColor:UIColor.systemIndigoColor
                                                              title:@"Move by Hand"
                                                           subtitle:@"Joystick or game controller"];

    self.floatingButtonSwitch = [[UISwitch alloc] init];
    self.floatingButtonSwitch.on = [PersistenceManager shared].showFloatingButton;
    [self.floatingButtonSwitch addTarget:self action:@selector(handleFloatingButtonToggled:) forControlEvents:UIControlEventValueChanged];
    self.floatingButtonCell = [self ls_createToggleCellWithBadgeSymbol:@"circle.circle.fill"
                                                          badgeColor:UIColor.systemIndigoColor
                                                               title:@"Floating Button"
                                                            subtitle:@"Drag, tuck, or hold for quick actions"
                                                             control:self.floatingButtonSwitch];

    self.autoReturnSwitch = [[UISwitch alloc] init];
    self.autoReturnSwitch.on = [LSQuickSlots shared].autoReturnEnabled;
    [self.autoReturnSwitch addTarget:self action:@selector(handleAutoReturnToggled:) forControlEvents:UIControlEventValueChanged];
    self.autoReturnCell = [self ls_createToggleCellWithBadgeSymbol:@"shield.checkered"
                                                       badgeColor:UIColor.systemGreenColor
                                                            title:@"Disable Spoofing Near Safe Zone"
                                                         subtitle:@"Turn spoofing off inside your safe zone"
                                                          control:self.autoReturnSwitch];

    self.safeZoneCell = [LSPlusUI listCellWithTitle:@"Safe Zone Location"
                                           subtitle:@"Set your real location or a saved bookmark"
                                         symbolName:@"location.circle"
                                          tintColor:UIColor.systemBlueColor
                                     accessoryView:nil
                                         disclosure:YES];

    self.safeZoneRadiusCell = [LSPlusUI listCellWithTitle:@"Safe Zone Radius"
                                                subtitle:@"150 m"
                                              symbolName:@"circle.dashed"
                                               tintColor:UIColor.systemTealColor
                                          accessoryView:nil
                                              disclosure:YES];

    self.autoReturnBackgroundSwitch = [[UISwitch alloc] init];
    self.autoReturnBackgroundSwitch.on = [LSQuickSlots shared].autoReturnOnBackground;
    [self.autoReturnBackgroundSwitch addTarget:self action:@selector(handleAutoReturnBackgroundToggled:) forControlEvents:UIControlEventValueChanged];
    self.autoReturnBackgroundCell = [self ls_createToggleCellWithBadgeSymbol:@"app.badge"
                                                                badgeColor:UIColor.systemOrangeColor
                                                                     title:@"Disable When App Backgrounds"
                                                                  subtitle:@"Also turn spoofing off when leaving the app"
                                                                   control:self.autoReturnBackgroundSwitch];

    // 5: Action Button Cells (Apply/Update Location)
    self.applyButtonCell = [self ls_createButtonCellWithView:self.applyButton];
    self.stopButtonCell = [self ls_createButtonCellWithView:self.stopButton];
    self.cancelButtonCell = [self ls_createButtonCellWithView:self.cancelButton];
}

- (UITableViewCell *)ls_createCoordinateCellWithBadgeSymbol:(NSString *)symbol
                                                 badgeColor:(UIColor *)color
                                                      title:(NSString *)title
                                                  textField:(UITextField *)textField {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    [MapPickerViewController applyGroupedCellStyleToCell:cell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *badge = [MapPickerViewController iconBadgeWithSymbolName:symbol backgroundColor:color];
    [cell.contentView addSubview:badge];

    UILabel *lbl = [[UILabel alloc] init];
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    lbl.text = title;
    lbl.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    lbl.textColor = UIColor.labelColor;
    [cell.contentView addSubview:lbl];

    [textField removeFromSuperview];
    textField.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:textField];

    [NSLayoutConstraint activateConstraints:@[
        [badge.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16.0],
        [badge.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],

        [lbl.leadingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:12.0],
        [lbl.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
        [lbl.widthAnchor constraintEqualToConstant:90.0],

        [textField.leadingAnchor constraintEqualToAnchor:lbl.trailingAnchor constant:8.0],
        [textField.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16.0],
        [textField.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
        [textField.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:6.0],
        [textField.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-6.0],
        [textField.heightAnchor constraintGreaterThanOrEqualToConstant:36.0]
    ]];
    return cell;
}

- (UITableViewCell *)ls_createToggleCellWithBadgeSymbol:(NSString *)symbol
                                             badgeColor:(UIColor *)color
                                                  title:(NSString *)title
                                               subtitle:(NSString *)subtitle
                                                control:(UIControl *)control {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.accessoryView = control;
    [MapPickerViewController applyGroupedCellStyleToCell:cell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *badge = [MapPickerViewController iconBadgeWithSymbolName:symbol backgroundColor:color];
    [cell.contentView addSubview:badge];

    UILabel *lbl = [[UILabel alloc] init];
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    lbl.text = title;
    lbl.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    lbl.textColor = UIColor.labelColor;
    [cell.contentView addSubview:lbl];

    UILabel *sub = [[UILabel alloc] init];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.text = subtitle;
    sub.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    sub.textColor = UIColor.secondaryLabelColor;
    sub.numberOfLines = 0;
    sub.lineBreakMode = NSLineBreakByWordWrapping;
    [cell.contentView addSubview:sub];

    [NSLayoutConstraint activateConstraints:@[
        [badge.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16.0],
        [badge.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],

        [lbl.leadingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:12.0],
        [lbl.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10.0],
        [lbl.trailingAnchor constraintLessThanOrEqualToAnchor:cell.contentView.trailingAnchor constant:-8.0],

        [sub.leadingAnchor constraintEqualToAnchor:lbl.leadingAnchor],
        [sub.topAnchor constraintEqualToAnchor:lbl.bottomAnchor constant:2.0],
        [sub.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10.0],
        [sub.trailingAnchor constraintLessThanOrEqualToAnchor:cell.contentView.trailingAnchor constant:-8.0]
    ]];
    return cell;
}

- (UITableViewCell *)ls_createDisclosureCellWithBadgeSymbol:(NSString *)symbol
                                                 badgeColor:(UIColor *)color
                                                      title:(NSString *)title
                                                   subtitle:(NSString *)subtitle {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    [MapPickerViewController applyGroupedCellStyleToCell:cell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *badge = [MapPickerViewController iconBadgeWithSymbolName:symbol backgroundColor:color];
    [cell.contentView addSubview:badge];

    UILabel *lbl = [[UILabel alloc] init];
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    lbl.text = title;
    lbl.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    lbl.textColor = UIColor.labelColor;
    [cell.contentView addSubview:lbl];

    UILabel *sub = [[UILabel alloc] init];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.text = subtitle;
    sub.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    sub.textColor = UIColor.secondaryLabelColor;
    sub.numberOfLines = 0;
    sub.lineBreakMode = NSLineBreakByWordWrapping;
    [cell.contentView addSubview:sub];

    [NSLayoutConstraint activateConstraints:@[
        [badge.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16.0],
        [badge.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],

        [lbl.leadingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:12.0],
        [lbl.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10.0],
        [lbl.trailingAnchor constraintLessThanOrEqualToAnchor:cell.contentView.trailingAnchor constant:-8.0],

        [sub.leadingAnchor constraintEqualToAnchor:lbl.leadingAnchor],
        [sub.topAnchor constraintEqualToAnchor:lbl.bottomAnchor constant:2.0],
        [sub.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10.0],
        [sub.trailingAnchor constraintLessThanOrEqualToAnchor:cell.contentView.trailingAnchor constant:-8.0]
    ]];
    return cell;
}

- (UITableViewCell *)ls_createButtonCellWithView:(UIView *)buttonView {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = UIColor.clearColor;
    cell.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.separatorInset = UIEdgeInsetsMake(0.0, 10000.0, 0.0, 0.0);
    cell.clipsToBounds = NO;
    cell.contentView.clipsToBounds = NO;

    [buttonView removeFromSuperview];
    [cell.contentView addSubview:buttonView];
    [NSLayoutConstraint activateConstraints:@[
        [buttonView.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:4.0],
        [buttonView.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-4.0],
        [buttonView.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:11.0],
        [buttonView.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-17.0],
        [buttonView.heightAnchor constraintEqualToConstant:52.0]
    ]];
    return cell;
}

#pragma mark - Map

- (void)configureMapIfNeeded {
    if (self.mapConfigured) {
        return;
    }

    self.mapConfigured = YES;
    [self.mapSpinner startAnimating];

    self.pinAnnotation = [[MKPointAnnotation alloc] init];
    self.pinAnnotation.title = @"Spoofed location";
    self.pinAnnotation.subtitle = @"Drag to adjust";

    BOOL isRouteMode = (self.coordinateMode == LSMapPickerCoordinateModeRoute || self.panelTab == LSMapPickerPanelTabRoute);
    BOOL shouldSuppressPin = isRouteMode || [LSRouteSimulator shared].isSimulating;
    if (self.hasSelectedCoordinate && CLLocationCoordinate2DIsValid(self.selectedCoordinate) && (self.selectedCoordinate.latitude != 0 || self.selectedCoordinate.longitude != 0)) {
        self.pinAnnotation.coordinate = self.selectedCoordinate;
        if (!shouldSuppressPin && ![self.mapView.annotations containsObject:self.pinAnnotation]) {
            [self.mapView addAnnotation:self.pinAnnotation];
        }
        MKCoordinateRegion region = MKCoordinateRegionMakeWithDistance(self.selectedCoordinate, 1500.0, 1500.0);
        [self.mapView setRegion:region animated:NO];
    } else {
        CLLocation *userLoc = self.mapView.userLocation.location;
        if (userLoc && CLLocationCoordinate2DIsValid(userLoc.coordinate) && (userLoc.coordinate.latitude != 0 || userLoc.coordinate.longitude != 0)) {
            self.selectedCoordinate = userLoc.coordinate;
            self.hasSelectedCoordinate = YES;
            self.pinAnnotation.coordinate = userLoc.coordinate;
            if (!shouldSuppressPin && ![self.mapView.annotations containsObject:self.pinAnnotation]) {
                [self.mapView addAnnotation:self.pinAnnotation];
            }
            MKCoordinateRegion region = MKCoordinateRegionMakeWithDistance(userLoc.coordinate, 1500.0, 1500.0);
            [self.mapView setRegion:region animated:NO];
            [self syncFieldsFromCoordinate];
        }
    }
    [self updateSearchCompleterRegion];
}

- (void)mapView:(MKMapView *)mapView didUpdateUserLocation:(MKUserLocation *)userLocation {
    if (!self.hasSelectedCoordinate && userLocation.location) {
        CLLocationCoordinate2D coord = userLocation.location.coordinate;
        if (CLLocationCoordinate2DIsValid(coord) && (coord.latitude != 0 || coord.longitude != 0)) {
            self.selectedCoordinate = coord;
            self.hasSelectedCoordinate = YES;
            [PersistenceManager shared].lastRealCoordinate = coord;
            [PersistenceManager shared].hasRealCoordinate = YES;
            [self syncFieldsFromCoordinate];
            [self updatePinOnMapAnimated:YES];
            MKCoordinateRegion region = MKCoordinateRegionMakeWithDistance(coord, 1500.0, 1500.0);
            [self.mapView setRegion:region animated:YES];
        }
    }
}


- (void)syncFieldsFromCoordinate {
    self.suppressFieldSync = YES;
    self.latitudeField.text = [NSString stringWithFormat:@"%.6f", self.selectedCoordinate.latitude];
    self.longitudeField.text = [NSString stringWithFormat:@"%.6f", self.selectedCoordinate.longitude];
    self.suppressFieldSync = NO;
    [self updateCoordinateLabel];
    [self updatePinOnMapAnimated:NO];
}

- (void)updateCoordinateLabel {
    self.previewCoordLabel.text = [NSString stringWithFormat:@"%@%.6f, %@%.6f",
                                   self.selectedCoordinate.latitude >= 0 ? @"N " : @"S ",
                                   fabs(self.selectedCoordinate.latitude),
                                   self.selectedCoordinate.longitude >= 0 ? @"E " : @"W ",
                                   fabs(self.selectedCoordinate.longitude)];
}

- (void)movePinToCoordinate:(CLLocationCoordinate2D)coordinate animated:(BOOL)animated {
    self.selectedCoordinate = coordinate;
    self.hasSelectedCoordinate = YES;
    self.suppressFieldSync = YES;
    if (!self.latitudeField.isFirstResponder) {
        self.latitudeField.text = [NSString stringWithFormat:@"%.6f", coordinate.latitude];
    }
    if (!self.longitudeField.isFirstResponder) {
        self.longitudeField.text = [NSString stringWithFormat:@"%.6f", coordinate.longitude];
    }
    self.suppressFieldSync = NO;
    [self updateCoordinateLabel];
    [self updatePinOnMapAnimated:animated];

    if (animated && self.pinAnnotation) {
        MKAnnotationView *pinView = [self.mapView viewForAnnotation:self.pinAnnotation];
        if (pinView) {
            // Never touch MKAnnotationView.transform: MapKit owns it for positioning.
            pinView.alpha = 0.25;
            [LSPlusMotion animateRole:LSMotionRoleEmphasis animations:^{
                pinView.alpha = 1.0;
            } completion:nil];
        }
    }
}

- (void)updatePinOnMapAnimated:(BOOL)animated {
    if (!self.pinAnnotation) {
        return;
    }

    self.pinAnnotation.coordinate = self.selectedCoordinate;

    if (!MKMapRectContainsPoint(self.mapView.visibleMapRect, MKMapPointForCoordinate(self.selectedCoordinate))) {
        if (animated) {
            // Debounce camera moves while typing coordinates so the map stops lunging
            // on every partial keystroke.
            [NSObject cancelPreviousPerformRequestsWithTarget:self
                                                     selector:@selector(ls_centerMapOnSelectedCoordinate)
                                                       object:nil];
            [self performSelector:@selector(ls_centerMapOnSelectedCoordinate)
                         withObject:nil afterDelay:0.30];
        } else {
            MKCoordinateRegion region = MKCoordinateRegionMakeWithDistance(self.selectedCoordinate, 1500.0, 1500.0);
            [self.mapView setRegion:region animated:NO];
        }
    }
    [self updateDriftRadiusOverlay];
}

- (void)ls_centerMapOnSelectedCoordinate {
    if (!CLLocationCoordinate2DIsValid(self.selectedCoordinate)) return;
    MKCoordinateRegion region = MKCoordinateRegionMakeWithDistance(self.selectedCoordinate, 1500.0, 1500.0);
    [self.mapView setRegion:region animated:YES];
}

#pragma mark - Validation & Input

- (nullable NSNumber *)ls_parsedCoordinateComponentFromText:(NSString *)text {
    if (!text || text.length == 0) {
        return nil;
    }
    NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) {
        return nil;
    }

    NSString *normalized = [trimmed stringByReplacingOccurrencesOfString:@"," withString:@"."];

    static NSNumberFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSNumberFormatter alloc] init];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    });

    NSNumber *num = [formatter numberFromString:normalized];
    if (num) {
        return num;
    }

    // Resilient scanner for strings containing units (e.g. "50 m", "30 km/h")
    NSScanner *scanner = [NSScanner scannerWithString:normalized];
    scanner.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    double val = 0.0;
    if ([scanner scanDouble:&val]) {
        return @(val);
    }

    return nil;
}

- (BOOL)applyFieldsToCoordinate {
    if (self.suppressFieldSync) {
        return YES;
    }

    NSNumber *latitudeNumber = [self ls_parsedCoordinateComponentFromText:self.latitudeField.text];
    NSNumber *longitudeNumber = [self ls_parsedCoordinateComponentFromText:self.longitudeField.text];
    if (!latitudeNumber || !longitudeNumber) {
        return NO;
    }

    double latitude = latitudeNumber.doubleValue;
    double longitude = longitudeNumber.doubleValue;
    if (latitude < -90.0 || latitude > 90.0 || longitude < -180.0 || longitude > 180.0) {
        return NO;
    }

    CLLocationCoordinate2D coord = CLLocationCoordinate2DMake(latitude, longitude);
    self.selectedCoordinate = coord;
    self.hasSelectedCoordinate = YES;
    [self updateCoordinateLabel];
    [self updatePinOnMapAnimated:YES];
    return YES;
}

- (void)showInvalidCoordinateFeedback {
    [LSPlusHaptics error];

    UITableViewCell *latCell = self.latitudeCell;
    if (latCell && !LSMotionReduceMotion()) {
        // Native-feeling validation pulse instead of a cartoonish keyframe shake.
        [LSPlusMotion animateRole:LSMotionRoleSelection animations:^{
            latCell.contentView.alpha = 0.55;
        } completion:^(BOOL finished) {
            (void)finished;
            [LSPlusMotion animateRole:LSMotionRolePressOut animations:^{
                latCell.contentView.alpha = 1.0;
            } completion:nil];
        }];
    }
}

- (void)playApplyHaptic {
    [LSPlusHaptics success];
}

- (void)playSimulationStopHaptic {
    [LSPlusHaptics impactMedium];
}

- (void)playRouteSuccessHaptic {
    [LSPlusHaptics success];
}

- (void)playRouteFailureHaptic {
    [LSPlusHaptics error];
}

- (void)playBookmarkSavedHaptic {
    [LSPlusHaptics success];
}

- (BOOL)applyAltitudeField {
    NSNumber *altitudeNumber = [self ls_parsedCoordinateComponentFromText:self.altitudeField.text];
    if (!altitudeNumber) {
        return NO;
    }
    double altitude = altitudeNumber.doubleValue;
    if (altitude < -500.0 || altitude > 10000.0) {
        return NO;
    }
    [PersistenceManager shared].altitude = altitude;
    return YES;
}

- (void)handleHeadingSliderChanged:(UISlider *)sender {
    (void)sender;
    [self updateHeadingLabel];
}

- (void)updateHeadingLabel {
    NSInteger heading = (NSInteger)lroundf(self.headingSlider.value);
    NSArray<NSString *> *directions = @[@"N", @"NE", @"E", @"SE", @"S", @"SW", @"W", @"NW"];
    NSInteger index = (NSInteger)(((double)heading + 22.5) / 45.0) % 8;
    NSString *cardinal = directions[index];

    self.headingValueLabel.text = [NSString stringWithFormat:@"%03ld° %@", (long)heading, cardinal];

    CGFloat hue = (CGFloat)heading / 360.0;
    self.headingSlider.tintColor = [UIColor colorWithHue:hue saturation:0.65 brightness:0.85 alpha:1.0];
}

- (void)handleFluctuationToggle {
    self.fluctuationSwitch.userInteractionEnabled = NO;

    NSArray *paths = @[
        [NSIndexPath indexPathForRow:1 inSection:LSLocationSectionDrift],
        [NSIndexPath indexPathForRow:2 inSection:LSLocationSectionDrift]
    ];
    __weak typeof(self) weakSelf = self;
    [self.tableView performBatchUpdates:^{
        if (weakSelf.fluctuationSwitch.isOn) {
            [weakSelf.tableView insertRowsAtIndexPaths:paths withRowAnimation:UITableViewRowAnimationFade];
        } else {
            [weakSelf.tableView deleteRowsAtIndexPaths:paths withRowAnimation:UITableViewRowAnimationFade];
        }
    } completion:^(BOOL finished) {
        (void)finished;
        weakSelf.fluctuationSwitch.userInteractionEnabled = YES;
        [weakSelf updateDriftRadiusOverlay];
    }];
    [self updateDriftRadiusOverlay];
}

- (void)handleFluctuationRadiusSliderChanged:(UISlider *)sender {
    double radius = round(sender.value);
    NSString *newText = [NSString stringWithFormat:@"%.0f m", radius];
    if (![self.fluctuationRadiusLabel.text isEqualToString:newText]) {
        self.fluctuationRadiusLabel.text = newText;
        if ((NSInteger)radius % 25 == 0) {
            [LSPlusHaptics selection];
        }
    }
    [self updateDriftRadiusOverlay];
}

- (void)handleFluctuationSliderTouchEnded:(UISlider *)sender {
    (void)sender;
    [self updateDriftRadiusOverlay];
}

- (void)updateDriftRadiusOverlay {
    if (!self.pinAnnotation) {
        if (self.driftCircleOverlay) {
            [self.mapView removeOverlay:self.driftCircleOverlay];
            self.driftCircleOverlay = nil;
        }
        return;
    }

    BOOL shouldShow = self.fluctuationSwitch.isOn || self.fluctuationRadiusSlider.isTracking;
    if (!shouldShow) {
        if (self.driftCircleOverlay) {
            [self.mapView removeOverlay:self.driftCircleOverlay];
            self.driftCircleOverlay = nil;
        }
        return;
    }

    double radius = round(self.fluctuationRadiusSlider.value);
    if (radius <= 0) radius = 5.0;

    if (self.driftCircleOverlay &&
        CLLocationCoordinate2DIsValid(self.driftCircleOverlay.coordinate) &&
        fabs(self.driftCircleOverlay.coordinate.latitude - self.pinAnnotation.coordinate.latitude) < 0.000001 &&
        fabs(self.driftCircleOverlay.coordinate.longitude - self.pinAnnotation.coordinate.longitude) < 0.000001 &&
        fabs(self.driftCircleOverlay.radius - radius) < 0.5) {
        return;
    }

    if (self.driftCircleOverlay) {
        [self.mapView removeOverlay:self.driftCircleOverlay];
        self.driftCircleOverlay = nil;
    }

    self.driftCircleOverlay = [MKCircle circleWithCenterCoordinate:self.pinAnnotation.coordinate radius:radius];
    [self.mapView addOverlay:self.driftCircleOverlay level:MKOverlayLevelAboveRoads];
}

- (void)handleCheckForUpdatesTapped {
    [LSUpdateChecker checkForUpdatesManuallyFromViewController:self];
}

- (void)updateHeroStatusCell {
    if (!self.heroStatusCell) return;
    PersistenceManager *store = [PersistenceManager shared];
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    BOOL active = [store isSpoofingEnabled] || simulator.isSimulating;

    self.heroStatusSwitch.on = active;
    if (active) {
        self.heroStatusDot.backgroundColor = UIColor.systemGreenColor;
        self.heroStatusTitleLabel.text = simulator.isSimulating ? @"Simulation Active" : @"Spoofing Active";
        self.heroStatusSubtitleLabel.text = @"Apps receive your chosen GPS coordinates";
    } else {
        self.heroStatusDot.backgroundColor = UIColor.systemOrangeColor;
        self.heroStatusTitleLabel.text = @"Spoofing Inactive";
        self.heroStatusSubtitleLabel.text = @"Using device native GPS · Toggle to activate";
    }
}

- (void)handleHeroStatusSwitchToggled:(UISwitch *)sender {
    [LSPlusHaptics selection];

    if (!LSMotionReduceMotion()) {
        self.heroStatusDot.transform = CGAffineTransformMakeScale(1.18, 1.18);
        [LSPlusMotion animateRole:LSMotionRoleEmphasis animations:^{
            self.heroStatusDot.transform = CGAffineTransformIdentity;
        } completion:nil];
    }

    if (sender.isOn) {
        self.heroStatusDot.backgroundColor = UIColor.systemGreenColor;
        self.heroStatusTitleLabel.text = @"Spoofing Scheduled";
        self.heroStatusSubtitleLabel.text = @"Tap 'Save Settings' below to activate spoofing";
    } else {
        self.heroStatusDot.backgroundColor = UIColor.systemOrangeColor;
        self.heroStatusTitleLabel.text = @"Spoofing Deactivated";
        self.heroStatusSubtitleLabel.text = @"Tap 'Save Settings' below to restore real GPS";
    }
}


- (void)handleKeepLastSpoofToggle {
    // Draft only — committed when Save Settings is tapped
}

- (void)handleShowRealLocationToggle {
    [self refreshStatusPill];
}

- (void)handleDarkModeToggled:(UISwitch *)sender {
    [PersistenceManager shared].appearancePreference = sender.isOn ? LSAppearancePreferenceDark : LSAppearancePreferenceLight;
    UIUserInterfaceStyle targetStyle = sender.isOn ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    self.overrideUserInterfaceStyle = targetStyle;
    UITraitCollection *targetTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:targetStyle];
    [self refreshNeumorphicColorsForTraitCollection:targetTraits];
    [UIView performWithoutAnimation:^{
        [self.tableView reloadData];
        [self.tableView layoutIfNeeded];
    }];
}

- (void)handleThemeChanged:(UISegmentedControl *)sender {
    LSAppearancePreference pref = (sender.selectedSegmentIndex == 1) ? LSAppearancePreferenceDark : LSAppearancePreferenceLight;
    [PersistenceManager shared].appearancePreference = pref;
    self.darkModeSwitch.on = (pref == LSAppearancePreferenceDark);
    UIUserInterfaceStyle targetStyle = (pref == LSAppearancePreferenceDark) ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    if (@available(iOS 13.0, *)) {
        self.overrideUserInterfaceStyle = targetStyle;
        self.lastAppliedAppearanceStyle = (NSInteger)targetStyle;
    }
    UITraitCollection *targetTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:targetStyle];
    [self refreshNeumorphicColorsForTraitCollection:targetTraits];
    [UIView performWithoutAnimation:^{
        [self.tableView reloadData];
        [self.tableView layoutIfNeeded];
    }];
    [LSPlusHaptics selection];
}

#pragma mark - Search Suggestions & Autocomplete

- (void)configureSearchCompleter {
    self.searchCompletions = @[];
    self.searchCompleter = [[MKLocalSearchCompleter alloc] init];
    self.searchCompleter.delegate = self;
    self.searchCompleter.resultTypes = MKLocalSearchCompleterResultTypeAddress | MKLocalSearchCompleterResultTypeQuery;
}

- (void)updateSearchCompleterRegion {
    if (self.mapConfigured) {
        self.searchCompleter.region = self.mapView.region;
    }
}

- (void)updateSearchSuggestionsVisibility {
    NSInteger count = self.searchCompletions.count;
    BOOL shouldShow = count > 0 && self.searchBar.isFirstResponder;

    if (shouldShow) {
        NSInteger visibleRows = MIN(count, 4);
        CGFloat targetHeight = MIN(visibleRows * kLSSuggestionRowHeight, kLSSuggestionMaxHeight);
        self.suggestionsHeightConstraint.constant = targetHeight;
        self.suggestionsPanel.hidden = NO;

        [self ls_updateTableHeaderLayout];
        if (!self.searchSuggestionsVisible) {
            self.searchSuggestionsVisible = YES;
            self.suggestionsPanel.alpha = 0.0;
            CGFloat scale = [LSPlusMotion scaleForRole:LSMotionRoleReveal];
            self.suggestionsPanel.transform = CGAffineTransformMakeScale(scale, scale);
            [LSPlusMotion animateRole:LSMotionRoleReveal animations:^{
                self.suggestionsPanel.alpha = 1.0;
                self.suggestionsPanel.transform = CGAffineTransformIdentity;
                [self.tableHeaderContainer layoutIfNeeded];
            } completion:nil];
        }
    } else {
        [self hideSearchSuggestions];
    }
}

- (void)hideSearchSuggestions {
    self.searchSuggestionsVisible = NO;
    self.suggestionsHeightConstraint.constant = 0.0;
    [self ls_updateTableHeaderLayout];

    if (!self.suggestionsPanel.hidden) {
        [LSPlusMotion animateRole:LSMotionRoleDismiss animations:^{
            self.suggestionsPanel.alpha = 0.0;
        } completion:^(BOOL finished) {
            (void)finished;
            if (!self.searchSuggestionsVisible) {
                self.suggestionsPanel.hidden = YES;
                self.suggestionsPanel.transform = CGAffineTransformIdentity;
            }
        }];
    }
}

- (void)updateSearchQueryFragment:(NSString *)query {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length > 256) return;
    self.searchQueryGeneration += 1;
    if (trimmed.length == 0) {
        self.searchCompletions = @[];
        self.searchCompleter.queryFragment = @"";
        [self.suggestionsTableView reloadData];
        [self hideSearchSuggestions];
        [self.searchSpinner stopAnimating];
        return;
    }

    [self updateSearchCompleterRegion];
    self.searchCompleter.queryFragment = trimmed;
    [self.searchSpinner startAnimating];
}

- (void)handleResolvedMapItem:(MKMapItem *)item queryTitle:(NSString *)queryTitle isRouteSearch:(BOOL)isRouteSearch target:(LSRouteWaypointTarget)target {
    if (!item) return;

    CLLocationCoordinate2D coord = item.placemark.coordinate;
    NSString *displayName = item.name ?: queryTitle;

    if (isRouteSearch) {
        [self applyRouteWaypointCoordinate:coord name:displayName forTarget:target];
        [self foldRouteWaypointSearchAnimated:YES];
    } else {
        [self movePinToCoordinate:coord animated:YES];
        MKCoordinateRegion region = MKCoordinateRegionMakeWithDistance(coord, 1500.0, 1500.0);
        [self.mapView setRegion:region animated:YES];
    }
}

- (void)resolveSearchCompletion:(MKLocalSearchCompletion *)completion {
    if (!completion) return;

    BOOL isRouteSearch = self.isRouteWaypointSearching;
    LSRouteWaypointTarget routeTarget = self.routeSearchTarget;

    [self hideSearchSuggestions];
    [self.searchBar resignFirstResponder];
    self.searchBar.text = completion.title;
    [self.searchSpinner startAnimating];

    MKLocalSearchRequest *request = [[MKLocalSearchRequest alloc] initWithCompletion:completion];
    MKLocalSearch *search = [[MKLocalSearch alloc] initWithRequest:request];
    __weak typeof(self) weakSelf = self;
    [search startWithCompletionHandler:^(MKLocalSearchResponse * _Nullable response, NSError * _Nullable error) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;

        if (!error && response && response.mapItems.count > 0) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [strongSelf.searchSpinner stopAnimating];
                MKMapItem *item = response.mapItems.firstObject;
                [strongSelf handleResolvedMapItem:item
                                       queryTitle:completion.title
                                    isRouteSearch:isRouteSearch
                                           target:routeTarget];
            });
            return;
        }

        // Fallback: If completion search yielded 0 results (common with "Search Nearby" or category queries),
        // query Apple Maps using natural language with completion title and subtitle
        NSString *fallbackQuery = completion.title ?: @"";
        if (completion.subtitle.length > 0 && ![completion.subtitle isEqualToString:@"Search Nearby"]) {
            fallbackQuery = [NSString stringWithFormat:@"%@ %@", completion.title, completion.subtitle];
        }

        MKLocalSearchRequest *fallbackReq = [[MKLocalSearchRequest alloc] init];
        fallbackReq.naturalLanguageQuery = fallbackQuery;
        if (CLLocationCoordinate2DIsValid(strongSelf.mapView.region.center)) {
            fallbackReq.region = strongSelf.mapView.region;
        }

        MKLocalSearch *fallbackSearch = [[MKLocalSearch alloc] initWithRequest:fallbackReq];
        [fallbackSearch startWithCompletionHandler:^(MKLocalSearchResponse * _Nullable fbResp, NSError * _Nullable fbErr) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [strongSelf.searchSpinner stopAnimating];
                if (fbErr || !fbResp || fbResp.mapItems.count == 0) {
                    [strongSelf playRouteFailureHaptic];
                    strongSelf.statusLabel.text = @"Location not found";
                    __weak typeof(strongSelf) innerWeak = strongSelf;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        [innerWeak refreshStatusPill];
                    });
                    return;
                }
                MKMapItem *fbItem = fbResp.mapItems.firstObject;
                [strongSelf handleResolvedMapItem:fbItem
                                       queryTitle:completion.title
                                    isRouteSearch:isRouteSearch
                                           target:routeTarget];
            });
        }];
    }];
}

- (void)resolveSearchQuery:(NSString *)query {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) return;

    BOOL isRouteSearch = self.isRouteWaypointSearching;
    LSRouteWaypointTarget routeTarget = self.routeSearchTarget;

    [self hideSearchSuggestions];
    [self.searchBar resignFirstResponder];

    // Check for direct decimal coordinate input: "lat, lon"
    NSArray<NSString *> *parts = [trimmed componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@", "]];
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    for (NSString *p in parts) {
        if (p.length > 0) [tokens addObject:p];
    }
    if (tokens.count == 2) {
        double lat = [tokens[0] doubleValue];
        double lon = [tokens[1] doubleValue];
        if (CLLocationCoordinate2DIsValid(CLLocationCoordinate2DMake(lat, lon)) &&
            fabs(lat) <= 90.0 && fabs(lon) <= 180.0 &&
            (fabs(lat) > 0.0001 || fabs(lon) > 0.0001)) {
            if (isRouteSearch) {
                [self applyRouteWaypointCoordinate:CLLocationCoordinate2DMake(lat, lon)
                                              name:[NSString stringWithFormat:@"%.5f, %.5f", lat, lon]
                                         forTarget:routeTarget];
                [self foldRouteWaypointSearchAnimated:YES];
            } else {
                [self movePinToCoordinate:CLLocationCoordinate2DMake(lat, lon) animated:YES];
            }
            return;
        }
    }

    [self.searchSpinner startAnimating];

    MKLocalSearchRequest *request = [[MKLocalSearchRequest alloc] init];
    request.naturalLanguageQuery = trimmed;
    [self updateSearchCompleterRegion];
    request.region = self.searchCompleter.region;

    MKLocalSearch *search = [[MKLocalSearch alloc] initWithRequest:request];
    __weak typeof(self) weakSelf = self;
    [search startWithCompletionHandler:^(MKLocalSearchResponse * _Nullable response, NSError * _Nullable error) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [strongSelf.searchSpinner stopAnimating];
            if (error || !response || response.mapItems.count == 0) {
                [strongSelf playRouteFailureHaptic];
                strongSelf.statusLabel.text = @"Location not found";
                __weak typeof(strongSelf) innerWeak = strongSelf;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [innerWeak refreshStatusPill];
                });
                return;
            }
            MKMapItem *item = response.mapItems.firstObject;
            [strongSelf handleResolvedMapItem:item queryTitle:trimmed isRouteSearch:isRouteSearch target:routeTarget];
        });
    }];
}

#pragma mark - MKLocalSearchCompleterDelegate

- (void)completerDidUpdateResults:(MKLocalSearchCompleter *)completer {
    (void)completer;
    NSUInteger generation = self.searchQueryGeneration;
    NSArray<MKLocalSearchCompletion *> *results = completer.results ?: @[];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (generation != self.searchQueryGeneration) return;
        self.searchCompletions = results;
        [self.searchSpinner stopAnimating];
        [self.suggestionsTableView reloadData];
        [self updateSearchSuggestionsVisibility];
    });
}

- (void)completer:(MKLocalSearchCompleter *)completer didFailWithError:(NSError *)error {
    (void)completer;
    (void)error;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.searchSpinner stopAnimating];
        [self hideSearchSuggestions];
    });
}

#pragma mark - UISearchBarDelegate

- (void)searchBarTextDidBeginEditing:(UISearchBar *)searchBar {
    searchBar.showsCancelButton = YES;
    [self.searchSpinner stopAnimating];
    [self updateSearchSuggestionsVisibility];
}

- (void)searchBarTextDidEndEditing:(UISearchBar *)searchBar {
    searchBar.showsCancelButton = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.searchBar.isFirstResponder) {
            [self hideSearchSuggestions];
        }
    });
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    searchBar.showsCancelButton = NO;
    [self hideSearchSuggestions];
    [self.searchSpinner stopAnimating];
    if (self.isRouteWaypointSearching) {
        [self foldRouteWaypointSearchAnimated:YES];
    }
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    (void)searchBar;
    [self updateSearchQueryFragment:searchText];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    NSString *text = [searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length == 0) return;
    [self resolveSearchQuery:text];
}

#pragma mark - Keyboard

- (void)configureKeyboardToolbar {
    UIToolbar *toolbar = [[UIToolbar alloc] initWithFrame:CGRectMake(0, 0, 0, 44)];
    UIBarButtonItem *plusMinus = [[UIBarButtonItem alloc] initWithTitle:@"+/-" style:UIBarButtonItemStylePlain target:self action:@selector(toggleSignForActiveField)];
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    UIBarButtonItem *done = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(dismissKeyboard)];
    toolbar.items = @[plusMinus, flex, done];

    self.latitudeField.inputAccessoryView = toolbar;
    self.longitudeField.inputAccessoryView = toolbar;
    self.altitudeField.inputAccessoryView = toolbar;
}

- (void)toggleSignForActiveField {
    UITextField *target = nil;
    if (self.latitudeField.isFirstResponder) target = self.latitudeField;
    else if (self.longitudeField.isFirstResponder) target = self.longitudeField;
    if (!target) return;

    NSString *text = target.text ?: @"";
    if ([text hasPrefix:@"-"]) {
        target.text = [text substringFromIndex:1];
    } else {
        target.text = [@"-" stringByAppendingString:text];
    }
    [self textFieldDidChange:target];
}

- (void)dismissKeyboard {
    [self.view endEditing:YES];
    [self hideSearchSuggestions];
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    if (textField == self.altitudeField) {
        NSString *raw = [textField.text stringByReplacingOccurrencesOfString:@" m" withString:@""];
        textField.text = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    } else if (textField == self.customSpeedField) {
        NSString *raw = [textField.text stringByReplacingOccurrencesOfString:@" km/h" withString:@""];
        textField.text = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    }
}

- (void)textFieldDidChange:(UITextField *)textField {
    if (textField == self.customSpeedField) {
        NSNumber *parsed = [self ls_parsedCoordinateComponentFromText:textField.text];
        BOOL valid = parsed && parsed.doubleValue >= 1.0 && parsed.doubleValue <= 500.0;
        textField.textColor = valid ? UIColor.labelColor : UIColor.systemRedColor;
        return;
    }

    if (textField == self.latitudeField || textField == self.longitudeField) {
        [self applyFieldsToCoordinate];
    }
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    if (textField == self.latitudeField || textField == self.longitudeField) {
        if (![self applyFieldsToCoordinate]) {
            [self showInvalidCoordinateFeedback];
            [self syncFieldsFromCoordinate];
        } else {
            [self syncFieldsFromCoordinate];
        }
    } else if (textField == self.altitudeField) {
        NSNumber *alt = [self ls_parsedCoordinateComponentFromText:textField.text];
        if (alt && alt.doubleValue >= -500.0 && alt.doubleValue <= 10000.0) {
            [PersistenceManager shared].altitude = alt.doubleValue;
            textField.text = [NSString stringWithFormat:@"%.0f m", alt.doubleValue];
        } else {
            textField.text = [NSString stringWithFormat:@"%.0f m", [PersistenceManager shared].altitude];
        }
    } else if (textField == self.customSpeedField) {

        NSNumber *spd = [self ls_parsedCoordinateComponentFromText:textField.text];
        double val = (spd && spd.doubleValue >= 1.0 && spd.doubleValue <= 500.0) ? spd.doubleValue : 30.0;
        [LSRouteSimulator shared].customSpeedKmh = val;
        textField.text = [NSString stringWithFormat:@"%.0f km/h", val];
        textField.textColor = UIColor.labelColor;
    }
}

- (void)ls_keyboardWillShow:(NSNotification *)note {
    CGRect kbFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect viewKbFrame = [self.view convertRect:kbFrame fromView:nil];
    CGFloat overlap = CGRectGetMaxY(self.tableView.frame) - viewKbFrame.origin.y;
    CGFloat bottomInset = MAX(overlap, 0.0);

    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions curve = (UIViewAnimationOptions)([note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue] << 16);

    [UIView animateWithDuration:duration delay:0 options:curve animations:^{
        UIEdgeInsets insets = self.tableView.contentInset;
        insets.bottom = bottomInset;
        self.tableView.contentInset = insets;
        self.tableView.scrollIndicatorInsets = insets;
    } completion:nil];
}

- (void)ls_keyboardWillHide:(NSNotification *)note {
    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions curve = (UIViewAnimationOptions)([note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue] << 16);

    [UIView animateWithDuration:duration delay:0 options:curve animations:^{
        UIEdgeInsets insets = self.tableView.contentInset;
        insets.bottom = 0.0;
        self.tableView.contentInset = insets;
        self.tableView.scrollIndicatorInsets = insets;
    } completion:nil];
}

#pragma mark - Status Pill

- (void)refreshStatusPill {
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    NSString *statusText = nil;
    if (simulator.isSimulating) {
        double kmh = [LSRouteSimulator speedMetersPerSecondForMode:simulator.transportMode customSpeedKmh:simulator.customSpeedKmh] * 3.6;
        statusText = [NSString stringWithFormat:@"Simulating · %@",
                      LSFormatSpeed(kmh, [PersistenceManager shared].unitSystem)];
        self.statusDot.backgroundColor = UIColor.systemGreenColor;
    } else {
        BOOL active = [[PersistenceManager shared] isSpoofingEnabled];
        statusText = active ? @"Spoofing active" : @"Spoofing inactive";
        self.statusDot.backgroundColor = active ? UIColor.systemGreenColor : UIColor.systemOrangeColor;
    }
    if (![statusText isEqualToString:self.lastStatusLabelText]) {
        self.lastStatusLabelText = statusText;
        self.statusLabel.text = statusText;
    }

    UITraitCollection *tc = [self ls_effectiveTraitCollection];
    BOOL isDark = (tc.userInterfaceStyle == UIUserInterfaceStyleDark);
    BOOL active = [[PersistenceManager shared] isSpoofingEnabled] || simulator.isSimulating;
    self.pillStopLabel.hidden = !active;
    self.statusLabel.textColor = [UIColor.labelColor resolvedColorWithTraitCollection:tc];
    self.pillStopLabel.textColor = [UIColor.systemRedColor resolvedColorWithTraitCollection:tc];
    self.statusPill.backgroundColor = active
        ? [UIColor.systemRedColor colorWithAlphaComponent:isDark ? 0.22 : 0.12]
        : [[UIColor.secondarySystemBackgroundColor resolvedColorWithTraitCollection:tc] colorWithAlphaComponent:0.94];

    BOOL showReal = [[PersistenceManager shared] isSpoofingEnabled] && (self.showRealLocationSwitch ? self.showRealLocationSwitch.isOn : [PersistenceManager shared].showRealLocation);
    self.mapView.showsUserLocation = ![[PersistenceManager shared] isSpoofingEnabled] || showReal;
    [self updateHeroStatusCell];
}

- (void)handleStatusPillTapped {
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    if (simulator.isSimulating || [[PersistenceManager shared] isSpoofingEnabled]) {
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Stop Spoofing?"
                                                                       message:nil
                                                                preferredStyle:UIAlertControllerStyleActionSheet];
        if (sheet.popoverPresentationController) {
            sheet.popoverPresentationController.sourceView = self.statusPill;
            sheet.popoverPresentationController.sourceRect = self.statusPill.bounds;
        }
        __weak typeof(self) weakSelf = self;
        [sheet addAction:[UIAlertAction actionWithTitle:@"Stop" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf handleStopSpoofing];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:sheet animated:YES completion:nil];
    }
}

#pragma mark - Actions

- (void)handleApply {
    [self dismissKeyboard];
    if ([self.searchSpinner isAnimating]) {
        return;
    }
    if (![self applyFieldsToCoordinate] || ![self applyAltitudeField]) {
        [self showInvalidCoordinateFeedback];
        return;
    }

    PersistenceManager *store = [PersistenceManager shared];
    BOOL wantSpoof = self.heroStatusSwitch.isOn;

    if (wantSpoof) {
        if (![store setSpoofCoordinate:self.selectedCoordinate enabled:YES]) {
            [self showInvalidCoordinateFeedback];
            return;
        }
        NSString *name = (self.searchBar.text.length > 0) ? self.searchBar.text : nil;
        [store recordRecentCoordinate:self.selectedCoordinate name:name];
    } else {
        [[LSRouteSimulator shared] stop];
        [store clearSpoof];
        store.simulationWasActive = NO;
    }

    // Atomically commit all user options on Save Settings
    store.heading = (CLLocationDirection)lroundf(self.headingSlider.value);
    store.fluctuationEnabled = self.fluctuationSwitch.isOn;
    store.fluctuationRadius = round(self.fluctuationRadiusSlider.value);
    store.keepLastSpoof = self.keepLastSpoofSwitch.isOn;
    store.showRealLocation = self.showRealLocationSwitch.isOn;
    if (self.themeSegmentedControl) {
        NSInteger idx = self.themeSegmentedControl.selectedSegmentIndex;
        store.appearancePreference = (idx == 1) ? LSAppearancePreferenceDark : LSAppearancePreferenceLight;
    } else {
        store.appearancePreference = self.darkModeSwitch.isOn ? LSAppearancePreferenceDark : LSAppearancePreferenceLight;
    }
    [self updateDriftRadiusOverlay];

    [self playApplyHaptic];
    [self updateHeroStatusCell];
    [self refreshStatusPill];
    [LSPlusActions notifyStateChanged];
    LSSetHooksBypassed(NO);
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)handleCancel {
    [self ls_playTaptic:UIImpactFeedbackStyleLight];
    LSSetHooksBypassed(NO);
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)handleStopSpoofing {
    [LSPlusActions stopSpoofing];
    if (self.vehicleAnnotation) {
        [self.mapView removeAnnotation:self.vehicleAnnotation];
        self.vehicleAnnotation = nil;
    }
    [self playSimulationStopHaptic];
    [self updateHeroStatusCell];
    [self refreshStatusPill];
    LSSetHooksBypassed(NO);
    [self dismissViewControllerAnimated:YES completion:nil];
}


- (void)handleMapTap:(UITapGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded) return;

    CGPoint point = [gesture locationInView:self.mapView];
    CLLocationCoordinate2D coordinate = [self.mapView convertPoint:point toCoordinateFromView:self.mapView];

    if (self.coordinateMode == LSMapPickerCoordinateModeRoute && self.isDrawingDirectPath) {
        // Keep draw taps instant: no suggestion dismissal, first-responder work
        // or duplicate haptic (ls_addDrawPointAtCoordinate: handles the haptic).
        [self ls_handleRouteMapTap:coordinate];
        return;
    }

    [self hideSearchSuggestions];
    [self.searchBar resignFirstResponder];
    [LSPlusHaptics impactLight];

    if (self.coordinateMode == LSMapPickerCoordinateModeRoute) {
        [self ls_handleRouteMapTap:coordinate];
        return;
    }

    [self movePinToCoordinate:coordinate animated:YES];
}

- (void)handleMapLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;

    [self hideSearchSuggestions];
    [self.searchBar resignFirstResponder];

    CGPoint point = [gesture locationInView:self.mapView];
    CLLocationCoordinate2D coordinate = [self.mapView convertPoint:point toCoordinateFromView:self.mapView];

    if (self.coordinateMode == LSMapPickerCoordinateModeStatic) {
        [self ls_presentStaticMapActionSheetAtCoordinate:coordinate];
        return;
    }

    [self ls_handleRouteMapTap:coordinate];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer == self.mapLongPressGesture) {
        if ([touch.view isKindOfClass:[MKAnnotationView class]] ||
            [touch.view.superview isKindOfClass:[MKAnnotationView class]]) {
            return NO;
        }
    }
    return YES;
}

- (void)mapViewDidFinishLoadingMap:(MKMapView *)mapView {
    (void)mapView;
    [self.mapSpinner stopAnimating];
}

- (MKOverlayRenderer *)mapView:(MKMapView *)mapView rendererForOverlay:(id<MKOverlay>)overlay {
    (void)mapView;
    if (overlay == self.driftCircleOverlay) {
        MKCircleRenderer *renderer = [[MKCircleRenderer alloc] initWithCircle:(MKCircle *)overlay];
        renderer.fillColor = [UIColor.systemPurpleColor colorWithAlphaComponent:0.18];
        renderer.strokeColor = [UIColor.systemPurpleColor colorWithAlphaComponent:0.65];
        renderer.lineWidth = 1.5;
        renderer.lineDashPattern = @[@4, @4];
        return renderer;
    }
    return [self ls_rendererForMapOverlay:overlay];
}

- (MKAnnotationView *)mapView:(MKMapView *)mapView viewForAnnotation:(id<MKAnnotation>)annotation {
    MKAnnotationView *routeView = [self ls_viewForRouteAnnotation:annotation];
    if (routeView) {
        return routeView;
    }

    if (annotation != self.pinAnnotation) {
        return nil;
    }

    static NSString * const reuseIdentifier = @"LSSpoofPin";
    MKMarkerAnnotationView *view = (MKMarkerAnnotationView *)[mapView dequeueReusableAnnotationViewWithIdentifier:reuseIdentifier];
    if (!view) {
        view = [[MKMarkerAnnotationView alloc] initWithAnnotation:annotation reuseIdentifier:reuseIdentifier];
        view.canShowCallout = YES;
        view.draggable = YES;
        view.markerTintColor = UIColor.systemRedColor;
        view.glyphImage = [MapPickerViewController systemImageNamedWithFallback:@"mappin.and.ellipse" configuration:nil];
        view.displayPriority = MKFeatureDisplayPriorityRequired;
    } else {
        view.annotation = annotation;
    }
    return view;
}

- (void)mapView:(MKMapView *)mapView didAddAnnotationViews:(NSArray<MKAnnotationView *> *)views {
    (void)mapView;
    for (MKAnnotationView *view in views) {
        if (view.annotation == self.pinAnnotation || [view.annotation isKindOfClass:[LSStartAnnotation class]] || [view.annotation isKindOfClass:[LSDestinationAnnotation class]] || [view.annotation isKindOfClass:[LSSimulationVehicleAnnotation class]]) {
            view.alpha = 0.25;
            [LSPlusMotion animateRole:LSMotionRoleEmphasis animations:^{
                view.alpha = 1.0;
            } completion:nil];
        }
    }
}

- (void)mapView:(MKMapView *)mapView annotationView:(MKAnnotationView *)view didChangeDragState:(MKAnnotationViewDragState)newState fromOldState:(MKAnnotationViewDragState)oldState {
    (void)mapView;
    (void)oldState;
    if (newState == MKAnnotationViewDragStateEnding || newState == MKAnnotationViewDragStateCanceling) {
        [view setDragState:MKAnnotationViewDragStateNone animated:YES];
        if (view.annotation == self.pinAnnotation) {
            [self movePinToCoordinate:view.annotation.coordinate animated:NO];
        } else {
            [self ls_routeAnnotationDragEnded:view];
        }
    }
}

#pragma mark - UITableViewDataSource & UITableViewDelegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (tableView == self.suggestionsTableView) return 1;
    if (self.panelTab == LSMapPickerPanelTabSaved) return [self ls_bookmarksNumberOfSections];
    if (self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute) {
        return [self ls_routeNumberOfSections];
    }
    return LSLocationSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (tableView == self.suggestionsTableView) return self.searchCompletions.count;
    if (self.panelTab == LSMapPickerPanelTabSaved) return [self ls_bookmarksNumberOfRowsInSection:section];
    if (self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute) {
        return [self ls_routeNumberOfRowsInSection:section];
    }

    switch (section) {
        case LSLocationSectionStatus: return 1;
        case LSLocationSectionPreview: return 1;
        case LSLocationSectionCoordinates: return 3;
        case LSLocationSectionHeading: return 1;
        case LSLocationSectionDrift: return self.fluctuationSwitch.isOn ? 3 : 1;
        case LSLocationSectionPreferences: return 5;
        case LSLocationSectionSafety: return self.autoReturnSwitch.isOn ? 4 : 1;
        case LSLocationSectionActions: {
            BOOL active = [[PersistenceManager shared] isSpoofingEnabled] || [LSRouteSimulator shared].isSimulating;
            return active ? 5 : 4;
        }
        default: return 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (tableView == self.suggestionsTableView) return nil;
    if (self.panelTab == LSMapPickerPanelTabSaved) return [self ls_bookmarksTitleForHeaderInSection:section];
    if (self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute) {
        return [self ls_routeTitleForHeaderInSection:section];
    }
    switch (section) {
        case LSLocationSectionStatus: return @"Status";
        case LSLocationSectionPreview: return @"Selected Location";
        case LSLocationSectionCoordinates: return @"Coordinates";
        case LSLocationSectionHeading: return @"Bearing & Direction";
        case LSLocationSectionDrift: return @"GPS Drift";
        case LSLocationSectionPreferences: return @"Preferences";
        case LSLocationSectionSafety: return @"Safety";
        default: return nil;
    }
}

- (nullable NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (tableView == self.suggestionsTableView) return nil;
    if (self.panelTab == LSMapPickerPanelTabSaved) return nil;
    if (self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute) {
        if (section == LSPlusRouteSectionControls) {
            if (self.isDrawingDirectPath) return @"Tap the map along the path, in order · Undo, Cancel or Done when finished.";
            if (self.isAwaitingStopPin) return @"Tap the map to place the stop pin.";
            return nil;
        }
        if (section == LSPlusRouteSectionMotionSpeed) return @"Speed and motion apply to every leg of the route.";
        if (section == LSPlusRouteSectionTools) return @"Drawn paths, real roads and recordings are saved with your routes.";
        return nil;
    }
    if (self.panelTab != LSMapPickerPanelTabLocation || self.coordinateMode != LSMapPickerCoordinateModeStatic) {
        return nil;
    }
    if (section == LSLocationSectionHeading) return @"Sets your compass heading for navigation and fitness apps.";
    if (section == LSLocationSectionDrift) return @"Choose how a held spot moves inside the drift radius.";
    if (section == LSLocationSectionSafety) return @"Spoofing turns off automatically when your phone's real GPS reaches your safe zone.";
    return nil;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (tableView == self.suggestionsTableView) return nil;
    if (self.panelTab == LSMapPickerPanelTabSaved) return [self ls_bookmarksHeaderForSection:section];
    return nil;
}

- (void)ls_refreshLocationCellSubtitles {
    LSQuickSlots *slots = [LSQuickSlots shared];
    NSArray *patterns = @[@"Still (exact)", @"Natural drift", @"Orbit", @"Patrol"];
    NSArray *units = @[@"Automatic", @"Metric", @"Imperial"];
    LSUnitSystem unit = [PersistenceManager shared].unitSystem;
    NSString *safeSub = slots.hasSafeCoordinate
        ? LSFormatCoordinate(slots.safeCoordinate)
        : @"Set your real location or a saved bookmark";
    NSString *radiusSub = [NSString stringWithFormat:@"%@", LSFormatDistance(slots.safeRadiusMeters, unit)];
    [self ls_refreshLocationMenuCell:self.wanderPatternCell title:@"Drift Pattern" subtitle:patterns[slots.wanderPattern]
                          symbolName:@"dpad" tintColor:UIColor.systemPurpleColor];
    [self ls_refreshLocationMenuCell:self.unitsCell title:@"Units" subtitle:units[unit]
                          symbolName:@"ruler" tintColor:UIColor.systemTealColor];
    [self ls_refreshLocationMenuCell:self.safeZoneCell title:@"Safe Zone Location" subtitle:safeSub
                          symbolName:@"location.circle" tintColor:UIColor.systemBlueColor];
    [self ls_refreshLocationMenuCell:self.safeZoneRadiusCell title:@"Safe Zone Radius" subtitle:radiusSub
                          symbolName:@"circle.dashed" tintColor:UIColor.systemTealColor];
    NSArray<LSSchedule *> *schedules = [[LSScheduler shared] upcomingSchedules];
    [self ls_refreshLocationMenuCell:self.scheduleLocationCell
                               title:schedules.count > 0
                                     ? [NSString stringWithFormat:@"Schedules (%lu)", (unsigned long)schedules.count]
                                     : @"Schedule Location"
                            subtitle:schedules.count > 0 ? schedules.firstObject.summary
                                                         : @"Start later, stop at a time, or repeat daily"
                          symbolName:@"clock.fill" tintColor:UIColor.systemBlueColor];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView == self.suggestionsTableView) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LSSearchSuggestionCell" forIndexPath:indexPath];
        if (indexPath.row < (NSInteger)self.searchCompletions.count) {
            MKLocalSearchCompletion *completion = self.searchCompletions[indexPath.row];
            UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
            content.text = completion.title;
            content.secondaryText = completion.subtitle;
            content.textProperties.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
            content.secondaryTextProperties.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
            content.secondaryTextProperties.color = UIColor.secondaryLabelColor;
            content.image = [MapPickerViewController systemImageNamedWithFallback:@"mappin.circle.fill" configuration:nil];
            content.imageProperties.tintColor = UIColor.systemBlueColor;
            cell.contentConfiguration = content;
        }
        cell.backgroundColor = UIColor.clearColor;
        return cell;
    }

    if (self.panelTab == LSMapPickerPanelTabSaved) return [self ls_bookmarksCellForRowAtIndexPath:indexPath];
    if (self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute) {
        return [self ls_routeCellForRowAtIndexPath:indexPath];
    }

    [self ls_refreshLocationCellSubtitles];
    switch (indexPath.section) {
        case LSLocationSectionStatus: return self.heroStatusCell;
        case LSLocationSectionPreview: return self.previewCell;
        case LSLocationSectionCoordinates:
            if (indexPath.row == 0) return self.latitudeCell;
            if (indexPath.row == 1) return self.longitudeCell;
            return self.altitudeCell;
        case LSLocationSectionHeading: return self.headingCell;
        case LSLocationSectionDrift:
            if (indexPath.row == 0) return self.fluctuationCell;
            if (indexPath.row == 1) return self.fluctuationRadiusCell;
            return self.wanderPatternCell;
        case LSLocationSectionPreferences:
            switch (indexPath.row) {
                case 0: return self.unitsCell;
                case 1: return self.floatingButtonCell;
                case 2: return self.keepLastSpoofCell;
                case 3: return self.showRealLocationCell;
                default: return self.themeSelectionCell;
            }
        case LSLocationSectionSafety:
            if (indexPath.row == 0) return self.autoReturnCell;
            if (indexPath.row == 1) return self.safeZoneCell;
            if (indexPath.row == 2) return self.safeZoneRadiusCell;
            return self.autoReturnBackgroundCell;
        case LSLocationSectionActions: {
            BOOL active = [[PersistenceManager shared] isSpoofingEnabled] || [LSRouteSimulator shared].isSimulating;
            if (indexPath.row == 0) return self.scheduleLocationCell;
            if (indexPath.row == 1) return self.joystickCell;
            if (indexPath.row == 2) return self.applyButtonCell;
            if (indexPath.row == 3 && active) return self.stopButtonCell;
            return self.cancelButtonCell;
        }
        default: return [[UITableViewCell alloc] init];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (tableView == self.suggestionsTableView) {
        if (indexPath.row < (NSInteger)self.searchCompletions.count) {
            [self resolveSearchCompletion:self.searchCompletions[indexPath.row]];
        }
        return;
    }
    if (self.panelTab == LSMapPickerPanelTabSaved) {
        [self ls_bookmarksDidSelectRowAtIndexPath:indexPath];
        return;
    }
    if (self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute) {
        [self ls_routeDidSelectRowAtIndexPath:indexPath];
        return;
    }

    switch (indexPath.section) {
        case LSLocationSectionDrift:
            if (indexPath.row == 2) [self handleWanderPatternTapped];
            break;
        case LSLocationSectionPreferences:
            if (indexPath.row == 0) [self handleUnitsTapped];
            break;
        case LSLocationSectionSafety:
            if (indexPath.row == 1) [self handleSafeZoneLocationTapped];
            else if (indexPath.row == 2) [self handleSafeZoneRadiusTapped];
            break;
        case LSLocationSectionActions:
            if (indexPath.row == 0) [self handleScheduleLocationTapped];
            else if (indexPath.row == 1) [self handleJoystickTapped];
            break;
        default: break;
    }
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.panelTab == LSMapPickerPanelTabSaved) return [self ls_bookmarksCanEditRowAtIndexPath:indexPath];
    if ((self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute) &&
        indexPath.section == 0) {
        NSDictionary *descriptor = [self ls_waypointDescriptorForRow:indexPath.row];
        return descriptor && [descriptor[@"kind"] integerValue] == LSWaypointRowStop;
    }
    return NO;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    if (self.panelTab == LSMapPickerPanelTabSaved) {
        [self ls_bookmarksCommitDeleteAtIndexPath:indexPath];
    } else if ((self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute) &&
               indexPath.section == 0) {
        NSDictionary *descriptor = [self ls_waypointDescriptorForRow:indexPath.row];
        if (descriptor && [descriptor[@"kind"] integerValue] == LSWaypointRowStop) {
            [self ls_removeStopAtIndex:[descriptor[@"stop"] unsignedIntegerValue]];
        }
    }
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.panelTab == LSMapPickerPanelTabSaved) return [self ls_bookmarksCanMoveRowAtIndexPath:indexPath];
    return NO;
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath toIndexPath:(NSIndexPath *)destinationIndexPath {
    if (self.panelTab == LSMapPickerPanelTabSaved) {
        [self ls_bookmarksMoveFromIndexPath:sourceIndexPath toIndexPath:destinationIndexPath];
    }
}

// Row press feedback is handled natively by UIKit's selectionStyle / backgroundConfiguration.
// Scaling cell.contentView caused blurry text and corner/shadow artifacts on press.

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)indexPath;
    if (tableView != self.tableView) return;
    if (cell == self.applyButtonCell || cell == self.stopButtonCell || cell == self.cancelButtonCell ||
        cell == self.routeGetDirectionsCell || cell == self.routeStartRouteCell ||
        cell == self.routePlaybackCell || cell == self.routeSecondaryControlsCell ||
        cell == self.routeCancelCell) {
        cell.backgroundColor = UIColor.clearColor;
        cell.contentView.backgroundColor = UIColor.clearColor;
        cell.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
        return;
    }
    [MapPickerViewController applyGroupedCellStyleToCell:cell traitCollection:[self ls_effectiveTraitCollection]];
}

- (void)tableView:(UITableView *)tableView didHighlightRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView != self.tableView || LSMotionReduceMotion()) return;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    if (!cell || cell == self.applyButtonCell || cell == self.stopButtonCell || cell == self.cancelButtonCell ||
        cell == self.routeGetDirectionsCell || cell == self.routeStartRouteCell) return;
    [LSPlusMotion animateRole:LSMotionRolePressIn animations:^{
        cell.contentView.transform = CGAffineTransformMakeScale(0.985, 0.985);
        cell.contentView.alpha = 0.85;
    } completion:nil];
}

- (void)tableView:(UITableView *)tableView didUnhighlightRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView != self.tableView || LSMotionReduceMotion()) return;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    if (!cell) return;
    [LSPlusMotion animateRole:LSMotionRolePressOut animations:^{
        cell.contentView.transform = CGAffineTransformIdentity;
        cell.contentView.alpha = 1.0;
    } completion:nil];
}

- (UITableViewCell *)ls_createMenuCellWithTitle:(NSString *)title
                                       subtitle:(nullable NSString *)subtitle
                                     symbolName:(NSString *)symbolName
                                      tintColor:(UIColor *)tintColor {
    return [LSPlusUI listCellWithTitle:title subtitle:subtitle symbolName:symbolName
                         tintColor:tintColor accessoryView:nil disclosure:YES];
}

- (void)ls_refreshLocationMenuCell:(UITableViewCell *)cell
                             title:(NSString *)title
                          subtitle:(nullable NSString *)subtitle
                        symbolName:(NSString *)symbolName
                         tintColor:(UIColor *)tintColor {
    [LSPlusUI configureListCell:cell title:title subtitle:subtitle symbolName:symbolName
                      tintColor:tintColor accessoryView:nil disclosure:YES];
}

#pragma mark - Location tab actions

- (void)handleFloatingButtonToggled:(UISwitch *)sender {
    [self ls_playTaptic:UIImpactFeedbackStyleLight];
    [PersistenceManager shared].showFloatingButton = sender.on;
    [LSOverlayManager syncFloatingButton];
}

- (void)handleAutoReturnToggled:(UISwitch *)sender {
    [self ls_playTaptic:UIImpactFeedbackStyleMedium];
    LSQuickSlots *slots = [LSQuickSlots shared];
    slots.autoReturnEnabled = sender.on;
    if (sender.on && !slots.hasSafeCoordinate) {
        CLLocation *real = LSLastRealLocation();
        if (real && CLLocationCoordinate2DIsValid(real.coordinate)) {
            [slots setSafeZoneWithCoordinate:real.coordinate radiusMeters:slots.safeRadiusMeters];
        }
    }
    [self.tableView reloadData];
}

- (void)handleAutoReturnBackgroundToggled:(UISwitch *)sender {
    [LSQuickSlots shared].autoReturnOnBackground = sender.on;
}

- (void)handleWanderPatternTapped {
    [self ls_playTaptic:UIImpactFeedbackStyleLight];
    [LSPlusUI presentActionMenuFrom:self
                              title:@"Drift Pattern"
                            message:@"How a held spot moves inside the drift radius."
                            options:@[@"Still (exact)", @"Natural drift", @"Orbit", @"Patrol"]
                         completion:^(NSInteger choice) {
        [LSQuickSlots shared].wanderPattern = (LSWanderPattern)choice;
        [self.tableView reloadData];
    }];
}

- (void)handleUnitsTapped {
    [self ls_playTaptic:UIImpactFeedbackStyleLight];
    NSArray *names = @[@"Automatic (region)", @"Metric (km, km/h)", @"Imperial (mi, mph)"];
    [LSPlusUI presentActionMenuFrom:self
                              title:@"Units"
                            message:@"Distances, speeds and altitudes across the app."
                            options:names
                         completion:^(NSInteger choice) {
        [PersistenceManager shared].unitSystem = (LSUnitSystem)choice;
        [self.tableView reloadData];
    }];
}

- (void)handleScheduleLocationTapped {
    CLLocationCoordinate2D target = self.selectedCoordinate;
    if (!CLLocationCoordinate2DIsValid(target) ||
        (target.latitude == 0.0 && target.longitude == 0.0)) {
        target = [PersistenceManager shared].spoofCoordinate;
    }
    BOOL valid = CLLocationCoordinate2DIsValid(target) &&
                 (target.latitude != 0.0 || target.longitude != 0.0);
    NSString *summary = valid ? LSFormatCoordinate(target) : @"Drop a pin on the map first";

    LSScheduleCenterViewController *center = [[LSScheduleCenterViewController alloc]
        initWithDefaultKind:LSScheduleKindLocation
                       name:summary
                 coordinate:target
               routeArchive:nil
             targetSummary:summary];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:center];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent,
                                                    UISheetPresentationControllerDetent.mediumDetent];
        nav.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
        nav.sheetPresentationController.prefersGrabberVisible = YES;
        nav.sheetPresentationController.preferredCornerRadius = 20.0;
    }
    nav.overrideUserInterfaceStyle = [self ls_effectiveTraitCollection].userInterfaceStyle;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)handleSafeZoneLocationTapped {
    LSQuickSlots *slots = [LSQuickSlots shared];
    NSArray<LSBookmark *> *allBookmarks = [BookmarksManager shared].allBookmarks;
    NSUInteger maxBookmarks = MIN(allBookmarks.count, 12);
    NSArray<LSBookmark *> *bookmarks = [allBookmarks subarrayWithRange:NSMakeRange(0, maxBookmarks)];

    // One action sheet only. Presenting a second UIAlertController from the
    // completion handler of the first crashed the host app on iOS 17/18.
    NSMutableArray<NSString *> *titles = [NSMutableArray arrayWithObject:@"Use My Real Location"];
    NSMutableArray<void (^)(void)> *handlers = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;
    [handlers addObject:^{
        typeof(self) strongSelf = weakSelf;
        CLLocation *real = LSLastRealLocation();
        if (!real || !CLLocationCoordinate2DIsValid(real.coordinate)) {
            [strongSelf showSimpleAlertWithTitle:@"No real fix"
                                        message:@"Wait for the app to receive a real GPS fix, or pick a saved bookmark."];
            return;
        }
        [[LSQuickSlots shared] setSafeZoneWithCoordinate:real.coordinate
                                            radiusMeters:[LSQuickSlots shared].safeRadiusMeters];
        [strongSelf.tableView reloadData];
    }];

    for (LSBookmark *bookmark in bookmarks) {
        [titles addObject:[NSString stringWithFormat:@"Use %@", bookmark.name]];
        CLLocationCoordinate2D coord = bookmark.coordinate;
        [handlers addObject:^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            [[LSQuickSlots shared] setSafeZoneWithCoordinate:coord
                                                radiusMeters:[LSQuickSlots shared].safeRadiusMeters];
            [strongSelf.tableView reloadData];
        }];
    }
    if (slots.hasSafeCoordinate) {
        [titles addObject:@"Clear Safe Zone"];
        [handlers addObject:^{
            typeof(self) strongSelf = weakSelf;
            [[LSQuickSlots shared] clearSafeZone];
            [strongSelf.tableView reloadData];
        }];
    }

    [LSPlusUI presentActionMenuFrom:self
                              title:@"Safe Zone Location"
                            message:slots.hasSafeCoordinate
                                    ? [NSString stringWithFormat:@"Current: %@", LSFormatCoordinate(slots.safeCoordinate)]
                                    : @"Spoofing turns off when your phone enters this spot."
                            options:[titles copy]
                         completion:^(NSInteger index) {
        if (index < 0 || (NSUInteger)index >= handlers.count) return;
        handlers[(NSUInteger)index]();
    }];
}

- (void)handleSafeZoneRadiusTapped {
    LSQuickSlots *slots = [LSQuickSlots shared];
    BOOL miles = LSUsesMiles([PersistenceManager shared].unitSystem);
    NSString *unitLabel = miles ? @"ft" : @"m";
    double shownValue = miles ? slots.safeRadiusMeters * 3.28084 : slots.safeRadiusMeters;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Safe Zone Radius"
                                                                   message:[NSString stringWithFormat:@"Enter the distance in %@.", unitLabel]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeDecimalPad;
        field.text = [NSString stringWithFormat:@"%.0f", shownValue];
        field.placeholder = unitLabel;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        double entered = [alert.textFields.firstObject.text doubleValue];
        double meters = miles ? entered / 3.28084 : entered;
        if (meters <= 0.0) meters = miles ? 45.72 : 150.0;
        if (slots.hasSafeCoordinate) {
            [slots setSafeZoneWithCoordinate:slots.safeCoordinate radiusMeters:meters];
        } else {
            [slots setSafeRadiusMeters:meters];
        }
        [self.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)handleJoystickTapped {
    [self ls_playTaptic:UIImpactFeedbackStyleMedium];
    [self dismissViewControllerAnimated:YES completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [LSOverlayManager showJoystick];
    });
}

- (void)showSimpleAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Document picker (tracks & backups)

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    (void)controller;
    NSURL *url = urls.firstObject;
    if (!url) return;
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (!data) return;
    if (self.importKind == 1) {
        self.importKind = 0;
        [self ls_confirmBackupRestore:data];
        return;
    }
    NSString *error = nil;
    LSTrack *track = [LSTrackIO trackFromData:data fileName:url.lastPathComponent error:&error];
    LSRoutePlan *plan = [LSRoutePlan planFromTrack:track];
    if (!plan) {
        [self showSimpleAlertWithTitle:@"Import failed" message:error ?: @"The file contains no usable route points."];
        return;
    }
    plan.name = url.URLByDeletingPathExtension.lastPathComponent ?: @"Imported Track";
    self.routePlan = plan;
    self.startAnnotation.coordinate = plan.stops.firstObject.coordinate;
    self.destinationAnnotation.coordinate = plan.stops.lastObject.coordinate;
    [self ls_syncStopAnnotations];
    self.panelTab = LSMapPickerPanelTabRoute;
    self.coordinateMode = LSMapPickerCoordinateModeRoute;
    self.panelTabSegment.selectedSegmentIndex = 1;
    [self updatePanelTabVisibility];
    [self.tableView reloadData];
}

@end
