#import "MapPickerViewController.h"
#import "RouteSimulator.h"
#import "LSRoutePlan.h"

#import <MapKit/MapKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LSMapPickerPanelTab) {
    LSMapPickerPanelTabLocation = 0,
    LSMapPickerPanelTabRoute = 1,
    LSMapPickerPanelTabSaved = 2,
    LSMapPickerPanelTabMap = 0,
    LSMapPickerPanelTabBookmarks = 2
};

typedef NS_ENUM(NSInteger, LSMapPickerCoordinateMode) {
    LSMapPickerCoordinateModeStatic = 0,
    LSMapPickerCoordinateModeRoute = 1
};

typedef NS_ENUM(NSInteger, LSRoutePlacementPhase) {
    LSRoutePlacementPhaseStart = 0,
    LSRoutePlacementPhaseDestination = 1
};

typedef NS_ENUM(NSInteger, LSPlusRouteSection) {
    LSPlusRouteSectionWaypoints = 0,
    LSPlusRouteSectionControls = 1,
    LSPlusRouteSectionMotionSpeed = 2,
    LSPlusRouteSectionTools = 3,
    LSPlusRouteSectionCount = 4
};

typedef NS_ENUM(NSInteger, LSWaypointRowKind) {
    LSWaypointRowStart = 0,
    LSWaypointRowStop,
    LSWaypointRowStopPath,
    LSWaypointRowStopWait,
    LSWaypointRowStopPlace,
    LSWaypointRowGarageFloor,
    LSWaypointRowGarageDirection,
    LSWaypointRowDestination,
    LSWaypointRowAddStop,
    LSWaypointRowClearRoute
};

typedef NS_ENUM(NSInteger, LSRouteWaypointTarget) {
    LSRouteWaypointTargetStart = 0,
    LSRouteWaypointTargetDestination = 1,
    LSRouteWaypointTargetStop = 2
};

@interface LSStartAnnotation : MKPointAnnotation
@end

@interface LSDestinationAnnotation : MKPointAnnotation
@end

@interface LSRouteStopAnnotation : MKPointAnnotation
@property (nonatomic, assign) NSUInteger stopIndex;
@end

@interface LSSimulationVehicleAnnotation : MKPointAnnotation
@end

@interface MapPickerViewController () <UIGestureRecognizerDelegate, UITextFieldDelegate, UIDocumentPickerDelegate>

@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *tableHeaderContainer;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIView *statusPill;
@property (nonatomic, strong) UIStackView *statusStackView;
@property (nonatomic, strong) UIView *statusDot;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UILabel *pillStopLabel;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UIActivityIndicatorView *searchSpinner;
@property (nonatomic, strong) MKLocalSearchCompleter *searchCompleter;
@property (nonatomic, strong) NSArray<MKLocalSearchCompletion *> *searchCompletions;
@property (nonatomic, strong) UIView *suggestionsPanel;
@property (nonatomic, strong) UITableView *suggestionsTableView;
@property (nonatomic, strong) NSLayoutConstraint *suggestionsHeightConstraint;
@property (nonatomic, strong) NSLayoutConstraint *searchBarHeightConstraint;
@property (nonatomic, strong) NSLayoutConstraint *searchBarBottomConstraint;
@property (nonatomic, strong) NSLayoutConstraint *coordinateModeHeightConstraint;
@property (nonatomic, strong) NSLayoutConstraint *coordinateModeBottomConstraint;
@property (nonatomic, assign) BOOL searchSuggestionsVisible;
@property (nonatomic, assign) NSUInteger searchQueryGeneration;
@property (nonatomic, strong) UIView *mapContainer;
@property (nonatomic, strong) MKMapView *mapView;
@property (nonatomic, strong) UILabel *mapHintLabel;
@property (nonatomic, strong) UIActivityIndicatorView *mapSpinner;
@property (nonatomic, strong) UISegmentedControl *panelTabSegment;
@property (nonatomic, strong) UISegmentedControl *coordinateModeSegment;
@property (nonatomic, strong) UITapGestureRecognizer *mapTapGesture;
@property (nonatomic, strong) UILongPressGestureRecognizer *mapLongPressGesture;

@property (nonatomic, strong) UIButton *bookmarkSaveButton;

@property (nonatomic, strong) UISwitch *fluctuationSwitch;
@property (nonatomic, strong) UISlider *fluctuationRadiusSlider;
@property (nonatomic, strong) UILabel *fluctuationRadiusLabel;
@property (nonatomic, strong) UISwitch *keepLastSpoofSwitch;
@property (nonatomic, strong) UISwitch *showRealLocationSwitch;
@property (nonatomic, strong) UISwitch *darkModeSwitch;
@property (nonatomic, strong) UITableViewCell *darkModeCell;
@property (nonatomic, strong) UISegmentedControl *themeSegmentedControl;
@property (nonatomic, strong) UITableViewCell *themeSelectionCell;
@property (nonatomic, strong, nullable) MKCircle *driftCircleOverlay;
@property (nonatomic, strong) UIButton *snapStartButton;
@property (nonatomic, strong) NSLayoutConstraint *mapHeightConstraint;

@property (nonatomic, strong) UITextField *latitudeField;
@property (nonatomic, strong) UITextField *longitudeField;
@property (nonatomic, strong) UITextField *altitudeField;
@property (nonatomic, strong) UISlider *headingSlider;
@property (nonatomic, strong) UILabel *headingValueLabel;
@property (nonatomic, strong) UILabel *headingDirectionLabel;

@property (nonatomic, strong) UIButton *applyButton;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) UIButton *stopButton;

// Hero Status Card (Big Active/Inactive indicator & switch)
@property (nonatomic, strong) UITableViewCell *heroStatusCell;
@property (nonatomic, strong) UIView *heroStatusDot;
@property (nonatomic, strong) UILabel *heroStatusTitleLabel;
@property (nonatomic, strong) UILabel *heroStatusSubtitleLabel;
@property (nonatomic, strong) UISwitch *heroStatusSwitch;

// Retained static cells for Static Mode
@property (nonatomic, strong) UITableViewCell *previewCell;
@property (nonatomic, strong) UILabel *previewCoordLabel;
@property (nonatomic, strong) UITableViewCell *latitudeCell;
@property (nonatomic, strong) UITableViewCell *longitudeCell;
@property (nonatomic, strong) UITableViewCell *altitudeCell;
@property (nonatomic, strong) UITableViewCell *headingCell;
@property (nonatomic, strong) UITableViewCell *fluctuationCell;
@property (nonatomic, strong) UITableViewCell *fluctuationRadiusCell;
@property (nonatomic, strong) UITableViewCell *keepLastSpoofCell;
@property (nonatomic, strong) UITableViewCell *showRealLocationCell;
@property (nonatomic, strong) UITableViewCell *wanderPatternCell;
@property (nonatomic, strong) UITableViewCell *unitsCell;
@property (nonatomic, strong) UITableViewCell *floatingButtonCell;
@property (nonatomic, strong) UISwitch *floatingButtonSwitch;
@property (nonatomic, strong) UITableViewCell *autoReturnCell;
@property (nonatomic, strong) UISwitch *autoReturnSwitch;
@property (nonatomic, strong) UITableViewCell *safeZoneCell;
@property (nonatomic, strong) UITableViewCell *safeZoneRadiusCell;
@property (nonatomic, strong) UITableViewCell *autoReturnBackgroundCell;
@property (nonatomic, strong) UISwitch *autoReturnBackgroundSwitch;
@property (nonatomic, strong) UITableViewCell *scheduleLocationCell;
@property (nonatomic, strong) UITableViewCell *joystickCell;
@property (nonatomic, strong) UITableViewCell *applyButtonCell;
@property (nonatomic, strong) UITableViewCell *stopButtonCell;
@property (nonatomic, strong) UITableViewCell *cancelButtonCell;


// Retained static cells for Route Mode
@property (nonatomic, strong) UITableViewCell *routeStartCell;
@property (nonatomic, strong) UILabel *routeStartSubLabel;
@property (nonatomic, strong) UITableViewCell *routeDestCell;
@property (nonatomic, strong) UILabel *routeDestSubLabel;
@property (nonatomic, strong) UITableViewCell *routeGetDirectionsCell;
@property (nonatomic, strong) UITableViewCell *routeStartRouteCell;
@property (nonatomic, strong) UITableViewCell *routeTransportCell;
@property (nonatomic, strong) UITableViewCell *routeCustomSpeedCell;
@property (nonatomic, strong) UITableViewCell *routePlaybackCell;
@property (nonatomic, strong) UITableViewCell *routeCancelCell;

@property (nonatomic, strong) UIButton *searchStartButton;
@property (nonatomic, strong) UIButton *searchDestButton;
@property (nonatomic, copy, nullable) NSString *startWaypointName;
@property (nonatomic, copy, nullable) NSString *destinationWaypointName;
@property (nonatomic, assign) BOOL isRouteWaypointSearching;
@property (nonatomic, assign) LSRouteWaypointTarget routeSearchTarget;
@property (nonatomic, assign) NSUInteger targetStopIndex;
@property (nonatomic, assign) NSInteger expandedStopIndex;
@property (nonatomic, assign) BOOL motionExpanded;
@property (nonatomic, assign) BOOL isAwaitingStopPin;
@property (nonatomic, assign) BOOL isDrawingDirectPath;
@property (nonatomic, assign) NSUInteger drawnLegIndex;
@property (nonatomic, strong) NSMutableArray<CLLocation *> *drawnPathPoints;
@property (nonatomic, strong) NSMutableArray<CLLocation *> *drawRawPoints;
@property (nonatomic, strong, nullable) MKPolyline *drawnPathOverlay;
@property (nonatomic, strong) UIButton *drawUndoButton;
@property (nonatomic, strong) UIButton *drawDoneButton;
@property (nonatomic, strong) UIPanGestureRecognizer *drawPanGesture;
@property (nonatomic, strong) NSArray<CLLocation *> *snappedRoadCoords;
@property (nonatomic, assign) BOOL isSnappedToRoad;
@property (nonatomic, assign) NSUInteger snapRevision;
@property (nonatomic, assign) NSUInteger lastSnapRequestCount;
@property (nonatomic, assign) NSTimeInterval appleExpectedTravelTime;
typedef NS_ENUM(NSInteger, LSActivePlacementTarget) {
    LSActivePlacementNone = -1,
    LSActivePlacementStart = 0,
    LSActivePlacementDestination = 1
};

@property (nonatomic, assign) LSActivePlacementTarget activePlacementTarget;

@property (nonatomic, strong) MKPointAnnotation *pinAnnotation;
@property (nonatomic, strong, nullable) LSStartAnnotation *startAnnotation;
@property (nonatomic, strong, nullable) LSDestinationAnnotation *destinationAnnotation;
@property (nonatomic, strong, nullable) LSSimulationVehicleAnnotation *vehicleAnnotation;
@property (nonatomic, assign) LSRoutePlacementPhase routePlacementPhase;
@property (nonatomic, strong, nullable) MKRoute *fetchedRoute;
@property (nonatomic, strong, nullable) MKPolyline *routePolyline;
@property (nonatomic, strong) UIButton *getRouteButton;
@property (nonatomic, strong) UISegmentedControl *transportModeSegment;
@property (nonatomic, strong) UITextField *customSpeedField;
@property (nonatomic, strong) UIButton *playRouteButton;
@property (nonatomic, strong) UIActivityIndicatorView *routeSpinner;
@property (nonatomic, strong) UIButton *pauseRouteButton;
@property (nonatomic, strong) UIButton *stopRouteButton;
@property (nonatomic, strong) UIButton *slowerRouteButton;
@property (nonatomic, strong) UIButton *fasterRouteButton;
@property (nonatomic, strong) UIButton *holdRouteButton;
@property (nonatomic, strong) UILabel *playbackStatusLabel;
@property (nonatomic, strong) UITableViewCell *routeSecondaryControlsCell;
@property (nonatomic, strong) UITableViewCell *speedVariationCell;
@property (nonatomic, strong) UILabel *speedVariationValueLabel;

@property (nonatomic, assign) CLLocationCoordinate2D selectedCoordinate;
@property (nonatomic, assign) BOOL hasSelectedCoordinate;
@property (nonatomic, assign) BOOL mapConfigured;
@property (nonatomic, assign) BOOL suppressFieldSync;
@property (nonatomic, assign) LSMapPickerPanelTab panelTab;
@property (nonatomic, assign) LSMapPickerCoordinateMode coordinateMode;
@property (nonatomic, assign) BOOL bookmarksEditMode;
@property (nonatomic, copy, nullable) NSString *bookmarkFilter;
@property (nonatomic, strong, nullable) LSRoutePlan *routePlan;
@property (nonatomic, assign) NSInteger importKind;
@property (nonatomic, assign) BOOL lsStateRefreshPending;
@property (nonatomic, assign) BOOL lastSimulatingState;
@property (nonatomic, assign) NSInteger lastRouteToolsRowCount;
@property (nonatomic, strong, nullable) NSTimer *playbackRefreshTimer;
@property (nonatomic, copy, nullable) NSString *lastStatusLabelText;
@property (nonatomic, strong, nullable) NSDate *coordinateCommitDate;
@property (nonatomic, assign) CGFloat lastAppliedHeaderWidth;
@property (nonatomic, strong) NSMutableSet<NSString *> *pendingRecentGeocodeKeys;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, UIView *> *bookmarkHeaderCache;
@property (nonatomic, copy) NSString *bookmarkHeaderCacheKey;
@property (nonatomic, copy, nullable) NSString *lastHeaderLayoutSignature;
@property (nonatomic, assign) NSInteger lastAppliedAppearanceStyle;


+ (UIImage *)systemImageNamedWithFallback:(NSString *)name configuration:(nullable UIImageConfiguration *)config;
+ (UIView *)iconBadgeWithSymbolName:(NSString *)symbolName backgroundColor:(UIColor *)bgColor;
+ (UIColor *)neumorphicBaseColor;
+ (UIColor *)neumorphicSurfaceColor;
+ (UIColor *)neumorphicHighlightColor;
+ (UIColor *)neumorphicShadowColor;
+ (void)applyGroupedCellStyleToCell:(UITableViewCell *)cell traitCollection:(nullable UITraitCollection *)traitCollection;
+ (void)applyNeumorphicCardStyleToView:(UIView *)view cornerRadius:(CGFloat)radius;
+ (void)updateNeumorphicShadowPathForView:(UIView *)view cornerRadius:(CGFloat)radius;
+ (void)refreshNeumorphicStyleForView:(UIView *)view cornerRadius:(CGFloat)radius;
+ (void)refreshNeumorphicStyleForView:(UIView *)view cornerRadius:(CGFloat)radius traitCollection:(nullable UITraitCollection *)traitCollection;
+ (void)applyDebossedWellStyleToField:(UITextField *)field;
+ (void)applyDebossedWellStyleToField:(UITextField *)field traitCollection:(nullable UITraitCollection *)traitCollection;
+ (void)configureActionButton:(UIButton *)button
                        title:(NSString *)title
                   symbolName:(nullable NSString *)symbolName
                   symbolSize:(CGFloat)symbolSize
                         font:(UIFont *)font
              foregroundColor:(UIColor *)fgColor;
+ (void)updateActionButton:(UIButton *)button
                     title:(NSString *)title
                symbolName:(nullable NSString *)symbolName;
+ (void)refreshActionButton:(UIButton *)button
            foregroundColor:(UIColor *)fgColor
            traitCollection:(nullable UITraitCollection *)traitCollection;
+ (void)makeButtonTactileNeumorphic:(UIButton *)button
                          baseColor:(UIColor *)baseColor
                     highlightColor:(UIColor *)hiColor
                        shadowColor:(UIColor *)shColor
                       cornerRadius:(CGFloat)radius;
- (UITraitCollection *)ls_effectiveTraitCollection;
- (void)handleButtonTouchDown:(UIButton *)sender;
- (void)handleButtonTouchUp:(UIButton *)sender;
- (void)refreshNeumorphicColors;
- (void)refreshNeumorphicColorsForTraitCollection:(UITraitCollection *)traitCollection;
- (void)refreshStatusPill;
- (void)handleStatusPillTapped;
- (void)syncFieldsFromCoordinate;
- (void)updateCoordinateLabel;
- (void)movePinToCoordinate:(CLLocationCoordinate2D)coordinate animated:(BOOL)animated;
- (void)updatePinOnMapAnimated:(BOOL)animated;
- (nullable NSNumber *)ls_parsedCoordinateComponentFromText:(NSString *)text;
- (BOOL)applyFieldsToCoordinate;
- (BOOL)applyAltitudeField;
- (void)updateHeadingLabel;
- (void)showInvalidCoordinateFeedback;
- (void)playApplyHaptic;
- (void)playRouteSuccessHaptic;
- (void)playRouteFailureHaptic;
- (void)playBookmarkSavedHaptic;
- (void)playSimulationStopHaptic;
- (void)dismissKeyboard;
- (void)toggleSignForActiveField;
- (void)handleMapTap:(UITapGestureRecognizer *)gesture;
- (void)handleMapLongPress:(UILongPressGestureRecognizer *)gesture;
- (void)handleHeadingSliderChanged:(UISlider *)sender;
- (void)handleApply;
- (void)handleCancel;
- (void)handleStopSpoofing;
- (void)updateHeroStatusCell;
- (void)handleHeroStatusSwitchToggled:(UISwitch *)sender;
- (void)handleFluctuationRadiusSliderChanged:(UISlider *)sender;
- (void)handleFluctuationSliderTouchEnded:(UISlider *)sender;
- (void)handleCheckForUpdatesTapped;
- (void)handleDarkModeToggled:(UISwitch *)sender;
- (void)handleThemeChanged:(UISegmentedControl *)sender;
- (void)showSimpleAlertWithTitle:(NSString *)title message:(NSString *)message;
- (void)updateDriftRadiusOverlay;
- (void)ls_updateTableHeaderLayout;
- (void)hideSearchSuggestions;
- (void)updateSearchQueryFragment:(NSString *)query;
- (void)handleResolvedMapItem:(MKMapItem *)item queryTitle:(NSString *)queryTitle isRouteSearch:(BOOL)isRouteSearch target:(LSRouteWaypointTarget)target;

@end

@interface MapPickerViewController (LSRouteUI) <LSRouteSimulatorDelegate>

- (void)buildRouteControls;
- (void)ls_updateRoutePlaybackCell;
- (void)ls_updateRouteWaypointLabels;
- (void)handleGetRouteTapped;
- (void)handleSnapStartToCurrentLocation;
- (void)handleSearchStartTapped;
- (void)handleSearchDestinationTapped;
- (void)unfoldRouteWaypointSearchForTarget:(LSRouteWaypointTarget)target;
- (void)foldRouteWaypointSearchAnimated:(BOOL)animated;
- (void)applyRouteWaypointCoordinate:(CLLocationCoordinate2D)coord name:(nullable NSString *)name forTarget:(LSRouteWaypointTarget)target;
- (void)dismissCustomSpeedKeyboard;
- (void)ls_handleRouteMapTap:(CLLocationCoordinate2D)coordinate;
- (void)handleDrawPan:(UIPanGestureRecognizer *)gesture;
- (void)ls_applyRoadSnapToStroke;
- (void)ls_requestRoadSnapForStroke;
- (void)updateCoordinateModeVisibility;
- (void)restoreSimulationUIIfNeeded;
- (void)restoreRouteUIFromSimulator;
- (MKOverlayRenderer *)ls_rendererForMapOverlay:(id<MKOverlay>)overlay;
- (nullable MKAnnotationView *)ls_viewForRouteAnnotation:(id<MKAnnotation>)annotation;
- (void)ls_routeAnnotationDragEnded:(MKAnnotationView *)view;

- (NSDictionary *)ls_waypointDescriptorForRow:(NSInteger)row;
- (NSInteger)ls_routeNumberOfSections;
- (NSInteger)ls_routeNumberOfRowsInSection:(NSInteger)section;
- (nullable NSString *)ls_routeTitleForHeaderInSection:(NSInteger)section;
- (UITableViewCell *)ls_routeCellForRowAtIndexPath:(NSIndexPath *)indexPath;
- (void)ls_routeDidSelectRowAtIndexPath:(NSIndexPath *)indexPath;
- (void)ls_startPlaybackRefreshTimer;
- (void)ls_stopPlaybackRefreshTimer;
- (void)ls_reloadCellContainingView:(UIView *)view;
- (void)ls_refreshRouteNeumorphicStyles;
- (void)ls_refreshRouteNeumorphicStylesForTraitCollection:(nullable UITraitCollection *)traitCollection;

@end

@interface MapPickerViewController (LSBookmarksUI)

- (void)buildBookmarksPanel;
- (void)updatePanelTabVisibility;
- (void)handlePanelTabChanged:(UISegmentedControl *)sender;
- (void)handleCoordinateModeChanged:(UISegmentedControl *)sender;
- (void)handleBookmarkSaveTapped;
- (void)presentSaveBookmarkAlertWithSuggestedName:(nullable NSString *)name coordinate:(CLLocationCoordinate2D)coordinate;
- (NSInteger)ls_bookmarksNumberOfSections;
- (NSInteger)ls_bookmarksNumberOfRowsInSection:(NSInteger)section;
- (nullable NSString *)ls_bookmarksTitleForHeaderInSection:(NSInteger)section;
- (UITableViewCell *)ls_bookmarksCellForRowAtIndexPath:(NSIndexPath *)indexPath;
- (void)ls_bookmarksDidSelectRowAtIndexPath:(NSIndexPath *)indexPath;
- (BOOL)ls_bookmarksCanEditRowAtIndexPath:(NSIndexPath *)indexPath;
- (void)ls_bookmarksCommitDeleteAtIndexPath:(NSIndexPath *)indexPath;
- (BOOL)ls_bookmarksCanMoveRowAtIndexPath:(NSIndexPath *)indexPath;
- (void)ls_bookmarksMoveFromIndexPath:(NSIndexPath *)source toIndexPath:(NSIndexPath *)destination;
- (nullable UIView *)ls_bookmarksHeaderForSection:(NSInteger)section;
- (void)ls_presentStaticMapActionSheetAtCoordinate:(CLLocationCoordinate2D)coordinate;
- (void)ls_refreshBookmarksNeumorphicStyles;
- (void)ls_refreshBookmarksNeumorphicStylesForTraitCollection:(nullable UITraitCollection *)traitCollection;

@end

@interface MapPickerViewController (LSBackupUI)
- (void)ls_presentBackupMenu;
- (void)ls_confirmBackupRestore:(NSData *)data;
@end

@interface MapPickerViewController (LSRouteTools)
- (LSRoutePlan *)ls_currentRoutePlan;
- (void)ls_startRoute;
- (void)ls_clearRouteToFresh;
- (void)ls_beginDrawingDirectPath;
- (void)ls_handleDrawMapTap:(CLLocationCoordinate2D)coordinate;
- (void)ls_finishDrawingDirectPath:(BOOL)save;
- (void)ls_updateDrawOverlay;
- (void)ls_addStopAnimated;
- (void)ls_placeAwaitingStopAtCoordinate:(CLLocationCoordinate2D)coordinate;
- (void)ls_removeStopAtIndex:(NSUInteger)index;
- (void)ls_invalidateLegsAroundStop:(NSUInteger)index;
- (void)ls_presentFinishInAlertForPlan:(LSRoutePlan *)plan;
- (void)ls_syncStopAnnotations;
- (void)ls_updateStopAnnotation:(NSUInteger)index coordinate:(CLLocationCoordinate2D)coordinate;
- (void)ls_handleStopDragEnded:(LSRouteStopAnnotation *)annotation;
- (void)ls_beginSearchForStopAtIndex:(NSUInteger)index;
- (void)ls_applyStopCoordinate:(CLLocationCoordinate2D)coordinate name:(nullable NSString *)name atIndex:(NSUInteger)index;
- (void)ls_showStopPlaceOptionsForIndex:(NSUInteger)index;
- (void)ls_presentScheduleRouteAlert;
- (void)ls_presentImportMenu;
- (NSInteger)ls_routeToolsRowCount;
- (UITableViewCell *)ls_routeToolsCellForRow:(NSInteger)row;
- (void)ls_routeToolsDidSelectRow:(NSInteger)row;
- (void)ls_refreshRouteTools;
@end

NS_ASSUME_NONNULL_END
