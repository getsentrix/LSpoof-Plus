#import "MapPickerViewController+Private.h"
#import "MapPickerViewController+RouteTools.h"
#import "LSPlusActions.h"
#import "LSPlusUI.h"
#import "LSPlusMotion.h"
#import "LSPlusRoadSnap.h"
#import <math.h>
#import "PersistenceManager.h"
#import "RouteSimulator.h"

@implementation LSStartAnnotation
@end

@implementation LSDestinationAnnotation
@end

@implementation LSSimulationVehicleAnnotation
@end

@implementation MapPickerViewController (LSRouteUI)

- (void)buildRouteControls {
    // Get Route Button
    self.getRouteButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.getRouteButton.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController configureActionButton:self.getRouteButton
                                             title:@"Get Route Directions"
                                        symbolName:@"arrow.triangle.turn.up.right.diamond.fill"
                                        symbolSize:16.0
                                              font:[UIFont systemFontOfSize:16.0 weight:UIFontWeightBold]
                                   foregroundColor:UIColor.whiteColor];
    [MapPickerViewController makeButtonTactileNeumorphic:self.getRouteButton
                                               baseColor:UIColor.systemBlueColor
                                          highlightColor:[UIColor colorWithWhite:1.0 alpha:0.35]
                                             shadowColor:[UIColor colorWithRed:0.02 green:0.25 blue:0.65 alpha:0.45]
                                            cornerRadius:18.0];
    [self.getRouteButton addTarget:self action:@selector(handleGetRouteTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.getRouteButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.getRouteButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    self.routeSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.routeSpinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.routeSpinner.hidesWhenStopped = YES;
    self.routeSpinner.color = UIColor.whiteColor;
    [self.getRouteButton addSubview:self.routeSpinner];
    [NSLayoutConstraint activateConstraints:@[
        [self.routeSpinner.centerYAnchor constraintEqualToAnchor:self.getRouteButton.centerYAnchor],
        [self.routeSpinner.trailingAnchor constraintEqualToAnchor:self.getRouteButton.trailingAnchor constant:-16.0]
    ]];

    // Transport Mode Segment
    self.transportModeSegment = [[UISegmentedControl alloc] initWithItems:@[@"Walk", @"Cycle", @"Drive", @"Custom"]];
    self.transportModeSegment.translatesAutoresizingMaskIntoConstraints = NO;
    self.transportModeSegment.selectedSegmentIndex = 0;
    self.transportModeSegment.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:0.95]
            : [UIColor colorWithRed:0.86 green:0.88 blue:0.92 alpha:0.95];
    }];
    self.transportModeSegment.selectedSegmentTintColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithRed:0.20 green:0.20 blue:0.24 alpha:1.0]
            : [UIColor colorWithWhite:1.0 alpha:0.98];
    }];
    self.transportModeSegment.layer.cornerRadius = 8.0;
    self.transportModeSegment.layer.cornerCurve = kCACornerCurveContinuous;
    self.transportModeSegment.layer.borderWidth = 0.5;
    self.transportModeSegment.layer.borderColor = [MapPickerViewController neumorphicHighlightColor].CGColor;
    [self.transportModeSegment addTarget:self action:@selector(handleTransportModeChanged:) forControlEvents:UIControlEventValueChanged];

    // Custom speed text field
    self.customSpeedField = [[UITextField alloc] init];
    self.customSpeedField.translatesAutoresizingMaskIntoConstraints = NO;
    self.customSpeedField.placeholder = @"e.g. 25";
    self.customSpeedField.keyboardType = UIKeyboardTypeDecimalPad;
    self.customSpeedField.text = @"30 km/h";
    self.customSpeedField.textAlignment = NSTextAlignmentRight;
    self.customSpeedField.font = [UIFont monospacedDigitSystemFontOfSize:15.0 weight:UIFontWeightRegular];
    self.customSpeedField.textColor = UIColor.labelColor;
    self.customSpeedField.delegate = self;
    [MapPickerViewController applyDebossedWellStyleToField:self.customSpeedField];
    [self.customSpeedField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];

    UIToolbar *speedToolbar = [[UIToolbar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    speedToolbar.items = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],
        [[UIBarButtonItem alloc] initWithTitle:@"Done" style:UIBarButtonItemStyleDone target:self action:@selector(dismissCustomSpeedKeyboard)]
    ];
    [speedToolbar sizeToFit];
    self.customSpeedField.inputAccessoryView = speedToolbar;

    // Pause Route Button
    self.pauseRouteButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.pauseRouteButton.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController configureActionButton:self.pauseRouteButton
                                             title:@"Pause"
                                        symbolName:@"pause.fill"
                                        symbolSize:15.0
                                              font:[UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold]
                                   foregroundColor:UIColor.labelColor];
    [MapPickerViewController makeButtonTactileNeumorphic:self.pauseRouteButton
                                               baseColor:[MapPickerViewController neumorphicSurfaceColor]
                                          highlightColor:[MapPickerViewController neumorphicHighlightColor]
                                             shadowColor:[MapPickerViewController neumorphicShadowColor]
                                            cornerRadius:18.0];
    [self.pauseRouteButton addTarget:self action:@selector(handlePauseRouteTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.pauseRouteButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.pauseRouteButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    // Stop Route Button
    self.stopRouteButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.stopRouteButton.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController configureActionButton:self.stopRouteButton
                                             title:@"Stop Route"
                                        symbolName:@"stop.fill"
                                        symbolSize:15.0
                                              font:[UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold]
                                   foregroundColor:UIColor.systemRedColor];
    [MapPickerViewController makeButtonTactileNeumorphic:self.stopRouteButton
                                               baseColor:[UIColor.systemRedColor colorWithAlphaComponent:0.14]
                                          highlightColor:[UIColor colorWithWhite:1.0 alpha:0.20]
                                             shadowColor:[UIColor colorWithRed:0.65 green:0.0 blue:0.0 alpha:0.35]
                                            cornerRadius:18.0];
    [self.stopRouteButton addTarget:self action:@selector(handleStopRouteTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.stopRouteButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.stopRouteButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    // Secondary playback controls (Slower / Faster / Hold Here)
    self.slowerRouteButton = [self ls_makeSecondaryControlWithTitle:@"Slower" symbolName:@"tortoise.fill"];
    [self.slowerRouteButton addTarget:self action:@selector(handleSlowerRouteTapped) forControlEvents:UIControlEventTouchUpInside];
    self.fasterRouteButton = [self ls_makeSecondaryControlWithTitle:@"Faster" symbolName:@"hare.fill"];
    [self.fasterRouteButton addTarget:self action:@selector(handleFasterRouteTapped) forControlEvents:UIControlEventTouchUpInside];
    self.holdRouteButton = [self ls_makeSecondaryControlWithTitle:@"Hold Here" symbolName:@"mappin.circle.fill"];
    [self.holdRouteButton addTarget:self action:@selector(handleHoldRouteTapped) forControlEvents:UIControlEventTouchUpInside];

    // Build Retained Route Static Cells
    // Start cell
    self.routeStartCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    self.routeStartCell.selectionStyle = UITableViewCellSelectionStyleDefault;
    [MapPickerViewController applyGroupedCellStyleToCell:self.routeStartCell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *startBadge = [MapPickerViewController iconBadgeWithSymbolName:@"flag.fill" backgroundColor:UIColor.systemGreenColor];
    [self.routeStartCell.contentView addSubview:startBadge];

    UILabel *startTitle = [[UILabel alloc] init];
    startTitle.translatesAutoresizingMaskIntoConstraints = NO;
    startTitle.text = @"Start Point";
    startTitle.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    startTitle.textColor = UIColor.labelColor;
    [self.routeStartCell.contentView addSubview:startTitle];

    self.routeStartSubLabel = [[UILabel alloc] init];
    self.routeStartSubLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.routeStartSubLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightRegular];
    self.routeStartSubLabel.textColor = UIColor.secondaryLabelColor;
    self.routeStartSubLabel.numberOfLines = 0;
    self.routeStartSubLabel.text = @"Tap to search or tap map";
    [self.routeStartCell.contentView addSubview:self.routeStartSubLabel];

    UIImageSymbolConfiguration *searchConfig = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIFontWeightSemibold];
    self.searchStartButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.searchStartButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImage *searchImg = [MapPickerViewController systemImageNamedWithFallback:@"magnifyingglass" configuration:searchConfig];
    [self.searchStartButton setImage:searchImg forState:UIControlStateNormal];
    self.searchStartButton.tintColor = UIColor.systemGreenColor;
    self.searchStartButton.backgroundColor = [UIColor.systemGreenColor colorWithAlphaComponent:0.12];
    self.searchStartButton.layer.cornerRadius = 18.0;
    self.searchStartButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.searchStartButton addTarget:self action:@selector(handleSearchStartTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.searchStartButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.searchStartButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.routeStartCell.contentView addSubview:self.searchStartButton];

    self.snapStartButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.snapStartButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *reticleConfig = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIFontWeightSemibold];
    UIImage *reticleImg = [UIImage systemImageNamed:@"location.fill.viewfinder" withConfiguration:reticleConfig];
    if (!reticleImg) reticleImg = [UIImage systemImageNamed:@"location.circle.fill" withConfiguration:reticleConfig];
    [self.snapStartButton setImage:reticleImg forState:UIControlStateNormal];
    self.snapStartButton.tintColor = UIColor.systemGreenColor;
    self.snapStartButton.backgroundColor = [UIColor.systemGreenColor colorWithAlphaComponent:0.12];
    self.snapStartButton.layer.cornerRadius = 18.0;
    self.snapStartButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.snapStartButton addTarget:self action:@selector(handleSnapStartToCurrentLocation) forControlEvents:UIControlEventTouchUpInside];
    [self.snapStartButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.snapStartButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.routeStartCell.contentView addSubview:self.snapStartButton];

    [NSLayoutConstraint activateConstraints:@[
        [startBadge.leadingAnchor constraintEqualToAnchor:self.routeStartCell.contentView.leadingAnchor constant:16.0],
        [startBadge.centerYAnchor constraintEqualToAnchor:self.routeStartCell.contentView.centerYAnchor],

        [self.searchStartButton.trailingAnchor constraintEqualToAnchor:self.routeStartCell.contentView.trailingAnchor constant:-16.0],
        [self.searchStartButton.centerYAnchor constraintEqualToAnchor:self.routeStartCell.contentView.centerYAnchor],
        [self.searchStartButton.widthAnchor constraintEqualToConstant:34.0],
        [self.searchStartButton.heightAnchor constraintEqualToConstant:34.0],

        [self.snapStartButton.trailingAnchor constraintEqualToAnchor:self.searchStartButton.leadingAnchor constant:-8.0],
        [self.snapStartButton.centerYAnchor constraintEqualToAnchor:self.routeStartCell.contentView.centerYAnchor],
        [self.snapStartButton.widthAnchor constraintEqualToConstant:34.0],
        [self.snapStartButton.heightAnchor constraintEqualToConstant:34.0],

        [startTitle.leadingAnchor constraintEqualToAnchor:startBadge.trailingAnchor constant:12.0],
        [startTitle.topAnchor constraintEqualToAnchor:self.routeStartCell.contentView.topAnchor constant:12.0],
        [startTitle.trailingAnchor constraintLessThanOrEqualToAnchor:self.snapStartButton.leadingAnchor constant:-8.0],

        [self.routeStartSubLabel.leadingAnchor constraintEqualToAnchor:startTitle.leadingAnchor],
        [self.routeStartSubLabel.topAnchor constraintEqualToAnchor:startTitle.bottomAnchor constant:4.0],
        [self.routeStartSubLabel.bottomAnchor constraintEqualToAnchor:self.routeStartCell.contentView.bottomAnchor constant:-12.0],
        [self.routeStartSubLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.snapStartButton.leadingAnchor constant:-8.0]
    ]];

    // Dest cell
    self.routeDestCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    self.routeDestCell.selectionStyle = UITableViewCellSelectionStyleDefault;
    [MapPickerViewController applyGroupedCellStyleToCell:self.routeDestCell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *destBadge = [MapPickerViewController iconBadgeWithSymbolName:@"flag.checkered" backgroundColor:UIColor.systemRedColor];
    [self.routeDestCell.contentView addSubview:destBadge];

    UILabel *destTitle = [[UILabel alloc] init];
    destTitle.translatesAutoresizingMaskIntoConstraints = NO;
    destTitle.text = @"Destination";
    destTitle.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    destTitle.textColor = UIColor.labelColor;
    [self.routeDestCell.contentView addSubview:destTitle];

    self.routeDestSubLabel = [[UILabel alloc] init];
    self.routeDestSubLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.routeDestSubLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightRegular];
    self.routeDestSubLabel.textColor = UIColor.secondaryLabelColor;
    self.routeDestSubLabel.numberOfLines = 0;
    self.routeDestSubLabel.text = @"Tap to search or tap map";
    [self.routeDestCell.contentView addSubview:self.routeDestSubLabel];

    self.searchDestButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.searchDestButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImage *destSearchImg = [MapPickerViewController systemImageNamedWithFallback:@"magnifyingglass" configuration:searchConfig];
    [self.searchDestButton setImage:destSearchImg forState:UIControlStateNormal];
    self.searchDestButton.tintColor = UIColor.systemRedColor;
    self.searchDestButton.backgroundColor = [UIColor.systemRedColor colorWithAlphaComponent:0.12];
    self.searchDestButton.layer.cornerRadius = 18.0;
    self.searchDestButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.searchDestButton addTarget:self action:@selector(handleSearchDestinationTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.searchDestButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [self.searchDestButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.routeDestCell.contentView addSubview:self.searchDestButton];

    [NSLayoutConstraint activateConstraints:@[
        [destBadge.leadingAnchor constraintEqualToAnchor:self.routeDestCell.contentView.leadingAnchor constant:16.0],
        [destBadge.centerYAnchor constraintEqualToAnchor:self.routeDestCell.contentView.centerYAnchor],

        [self.searchDestButton.trailingAnchor constraintEqualToAnchor:self.routeDestCell.contentView.trailingAnchor constant:-16.0],
        [self.searchDestButton.centerYAnchor constraintEqualToAnchor:self.routeDestCell.contentView.centerYAnchor],
        [self.searchDestButton.widthAnchor constraintEqualToConstant:34.0],
        [self.searchDestButton.heightAnchor constraintEqualToConstant:34.0],

        [destTitle.leadingAnchor constraintEqualToAnchor:destBadge.trailingAnchor constant:12.0],
        [destTitle.topAnchor constraintEqualToAnchor:self.routeDestCell.contentView.topAnchor constant:12.0],
        [destTitle.trailingAnchor constraintLessThanOrEqualToAnchor:self.searchDestButton.leadingAnchor constant:-8.0],

        [self.routeDestSubLabel.leadingAnchor constraintEqualToAnchor:destTitle.leadingAnchor],
        [self.routeDestSubLabel.topAnchor constraintEqualToAnchor:destTitle.bottomAnchor constant:4.0],
        [self.routeDestSubLabel.bottomAnchor constraintEqualToAnchor:self.routeDestCell.contentView.bottomAnchor constant:-12.0],
        [self.routeDestSubLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.searchDestButton.leadingAnchor constant:-8.0]
    ]];

    // Get directions cell
    self.routeGetDirectionsCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.routeGetDirectionsCell.backgroundColor = UIColor.clearColor;
    self.routeGetDirectionsCell.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
    self.routeGetDirectionsCell.selectionStyle = UITableViewCellSelectionStyleNone;
    self.routeGetDirectionsCell.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);

    [self.routeGetDirectionsCell.contentView addSubview:self.getRouteButton];
    [NSLayoutConstraint activateConstraints:@[
        [self.getRouteButton.leadingAnchor constraintEqualToAnchor:self.routeGetDirectionsCell.contentView.leadingAnchor constant:4.0],
        [self.getRouteButton.trailingAnchor constraintEqualToAnchor:self.routeGetDirectionsCell.contentView.trailingAnchor constant:-4.0],
        [self.getRouteButton.topAnchor constraintEqualToAnchor:self.routeGetDirectionsCell.contentView.topAnchor constant:11.0],
        [self.getRouteButton.bottomAnchor constraintEqualToAnchor:self.routeGetDirectionsCell.contentView.bottomAnchor constant:-17.0],
        [self.getRouteButton.heightAnchor constraintEqualToConstant:52.0]
    ]];

    // Big tactile Start Route button cell
    self.routeStartRouteCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.routeStartRouteCell.backgroundColor = UIColor.clearColor;
    self.routeStartRouteCell.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
    self.routeStartRouteCell.selectionStyle = UITableViewCellSelectionStyleNone;
    self.routeStartRouteCell.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);

    UIButton *startRouteButton = [UIButton buttonWithType:UIButtonTypeCustom];
    startRouteButton.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController configureActionButton:startRouteButton
                                             title:@"Start Route"
                                        symbolName:@"play.circle.fill"
                                        symbolSize:20.0
                                              font:[UIFont systemFontOfSize:18.0 weight:UIFontWeightBold]
                                   foregroundColor:UIColor.whiteColor];
    [MapPickerViewController makeButtonTactileNeumorphic:startRouteButton
                                              baseColor:UIColor.systemGreenColor
                                         highlightColor:[UIColor colorWithWhite:1.0 alpha:0.35]
                                            shadowColor:[UIColor colorWithRed:0.0 green:0.35 blue:0.15 alpha:0.40]
                                           cornerRadius:18.0];
    [startRouteButton addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [startRouteButton addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    [startRouteButton addTarget:self action:@selector(ls_startRoute) forControlEvents:UIControlEventTouchUpInside];
    [self.routeStartRouteCell.contentView addSubview:startRouteButton];
    [NSLayoutConstraint activateConstraints:@[
        [startRouteButton.leadingAnchor constraintEqualToAnchor:self.routeStartRouteCell.contentView.leadingAnchor constant:4.0],
        [startRouteButton.trailingAnchor constraintEqualToAnchor:self.routeStartRouteCell.contentView.trailingAnchor constant:-4.0],
        [startRouteButton.topAnchor constraintEqualToAnchor:self.routeStartRouteCell.contentView.topAnchor constant:11.0],
        [startRouteButton.bottomAnchor constraintEqualToAnchor:self.routeStartRouteCell.contentView.bottomAnchor constant:-17.0],
        [startRouteButton.heightAnchor constraintEqualToConstant:52.0]
    ]];

    // Transport mode cell
    self.routeTransportCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.routeTransportCell.selectionStyle = UITableViewCellSelectionStyleNone;
    [MapPickerViewController applyGroupedCellStyleToCell:self.routeTransportCell traitCollection:[self ls_effectiveTraitCollection]];

    [self.routeTransportCell.contentView addSubview:self.transportModeSegment];
    [NSLayoutConstraint activateConstraints:@[
        [self.transportModeSegment.leadingAnchor constraintEqualToAnchor:self.routeTransportCell.contentView.leadingAnchor constant:16.0],
        [self.transportModeSegment.trailingAnchor constraintEqualToAnchor:self.routeTransportCell.contentView.trailingAnchor constant:-16.0],
        [self.transportModeSegment.topAnchor constraintEqualToAnchor:self.routeTransportCell.contentView.topAnchor constant:8.0],
        [self.transportModeSegment.bottomAnchor constraintEqualToAnchor:self.routeTransportCell.contentView.bottomAnchor constant:-8.0],
        [self.transportModeSegment.heightAnchor constraintEqualToConstant:32.0]
    ]];

    // Custom speed cell
    self.routeCustomSpeedCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.routeCustomSpeedCell.selectionStyle = UITableViewCellSelectionStyleNone;
    [MapPickerViewController applyGroupedCellStyleToCell:self.routeCustomSpeedCell traitCollection:[self ls_effectiveTraitCollection]];

    UIView *spdBadge = [MapPickerViewController iconBadgeWithSymbolName:@"speedometer" backgroundColor:UIColor.systemOrangeColor];
    [self.routeCustomSpeedCell.contentView addSubview:spdBadge];

    UILabel *spdLbl = [[UILabel alloc] init];
    spdLbl.translatesAutoresizingMaskIntoConstraints = NO;
    spdLbl.text = @"Speed";
    spdLbl.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    spdLbl.textColor = UIColor.labelColor;
    [self.routeCustomSpeedCell.contentView addSubview:spdLbl];

    [self.routeCustomSpeedCell.contentView addSubview:self.customSpeedField];
    [NSLayoutConstraint activateConstraints:@[
        [spdBadge.leadingAnchor constraintEqualToAnchor:self.routeCustomSpeedCell.contentView.leadingAnchor constant:16.0],
        [spdBadge.centerYAnchor constraintEqualToAnchor:self.routeCustomSpeedCell.contentView.centerYAnchor],

        [spdLbl.leadingAnchor constraintEqualToAnchor:spdBadge.trailingAnchor constant:12.0],
        [spdLbl.centerYAnchor constraintEqualToAnchor:self.routeCustomSpeedCell.contentView.centerYAnchor],
        [spdLbl.widthAnchor constraintEqualToConstant:90.0],

        [self.customSpeedField.leadingAnchor constraintEqualToAnchor:spdLbl.trailingAnchor constant:8.0],
        [self.customSpeedField.trailingAnchor constraintEqualToAnchor:self.routeCustomSpeedCell.contentView.trailingAnchor constant:-16.0],
        [self.customSpeedField.centerYAnchor constraintEqualToAnchor:self.routeCustomSpeedCell.contentView.centerYAnchor],
        [self.customSpeedField.topAnchor constraintEqualToAnchor:self.routeCustomSpeedCell.contentView.topAnchor constant:6.0],
        [self.customSpeedField.bottomAnchor constraintEqualToAnchor:self.routeCustomSpeedCell.contentView.bottomAnchor constant:-6.0],
        [self.customSpeedField.heightAnchor constraintGreaterThanOrEqualToConstant:36.0]
    ]];

    // Playback cell — built ONCE with static constraints; only text/titles change at runtime.
    self.routePlaybackCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.routePlaybackCell.backgroundColor = UIColor.clearColor;
    self.routePlaybackCell.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
    self.routePlaybackCell.selectionStyle = UITableViewCellSelectionStyleNone;
    self.routePlaybackCell.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);

    self.playbackStatusLabel = [[UILabel alloc] init];
    self.playbackStatusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.playbackStatusLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.playbackStatusLabel.textColor = UIColor.secondaryLabelColor;
    self.playbackStatusLabel.textAlignment = NSTextAlignmentCenter;
    [self.routePlaybackCell.contentView addSubview:self.playbackStatusLabel];

    UIStackView *playbackStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.pauseRouteButton, self.stopRouteButton]];
    playbackStack.translatesAutoresizingMaskIntoConstraints = NO;
    playbackStack.axis = UILayoutConstraintAxisHorizontal;
    playbackStack.spacing = 12.0;
    playbackStack.distribution = UIStackViewDistributionFillEqually;
    [self.routePlaybackCell.contentView addSubview:playbackStack];

    [NSLayoutConstraint activateConstraints:@[
        [self.playbackStatusLabel.topAnchor constraintEqualToAnchor:self.routePlaybackCell.contentView.topAnchor constant:11.0],
        [self.playbackStatusLabel.leadingAnchor constraintEqualToAnchor:self.routePlaybackCell.contentView.leadingAnchor constant:12.0],
        [self.playbackStatusLabel.trailingAnchor constraintEqualToAnchor:self.routePlaybackCell.contentView.trailingAnchor constant:-12.0],
        [self.playbackStatusLabel.heightAnchor constraintEqualToConstant:18.0],
        [playbackStack.topAnchor constraintEqualToAnchor:self.playbackStatusLabel.bottomAnchor constant:6.0],
        [playbackStack.leadingAnchor constraintEqualToAnchor:self.routePlaybackCell.contentView.leadingAnchor constant:4.0],
        [playbackStack.trailingAnchor constraintEqualToAnchor:self.routePlaybackCell.contentView.trailingAnchor constant:-4.0],
        [playbackStack.bottomAnchor constraintEqualToAnchor:self.routePlaybackCell.contentView.bottomAnchor constant:-17.0],
        [playbackStack.heightAnchor constraintEqualToConstant:52.0]
    ]];

    // Speed variation cell — built once so the level label updates live while sliding.
    self.speedVariationCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.speedVariationCell.selectionStyle = UITableViewCellSelectionStyleNone;
    UIView *variationBadge = [MapPickerViewController iconBadgeWithSymbolName:@"chart.bar.fill"
                                                             backgroundColor:UIColor.systemPurpleColor];
    variationBadge.translatesAutoresizingMaskIntoConstraints = NO;
    [self.speedVariationCell.contentView addSubview:variationBadge];
    self.speedVariationValueLabel = [[UILabel alloc] init];
    self.speedVariationValueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedVariationValueLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    self.speedVariationValueLabel.textColor = UIColor.secondaryLabelColor;
    [self.speedVariationCell.contentView addSubview:self.speedVariationValueLabel];
    UISlider *variationSlider = [[UISlider alloc] init];
    variationSlider.translatesAutoresizingMaskIntoConstraints = NO;
    variationSlider.minimumValue = 0.0f;
    variationSlider.maximumValue = 5.0f;
    variationSlider.tag = 104;
    variationSlider.tintColor = UIColor.systemPurpleColor;
    variationSlider.accessibilityLabel = @"Speed Variation";
    variationSlider.accessibilityHint = @"Lets the simulated speed drift slightly so movement looks like a real person rather than a constant speed.";
    [variationSlider addTarget:self action:@selector(handleMotionVariationChanged:) forControlEvents:UIControlEventValueChanged];
    [variationSlider addTarget:self action:@selector(handleVariationSliderTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.speedVariationCell.contentView addSubview:variationSlider];
    UILabel *variationTitle = [[UILabel alloc] init];
    variationTitle.translatesAutoresizingMaskIntoConstraints = NO;
    variationTitle.text = @"Speed Variation";
    variationTitle.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    variationTitle.textColor = UIColor.labelColor;
    [self.speedVariationCell.contentView addSubview:variationTitle];
    [NSLayoutConstraint activateConstraints:@[
        [variationBadge.leadingAnchor constraintEqualToAnchor:self.speedVariationCell.contentView.leadingAnchor constant:16.0],
        [variationBadge.centerYAnchor constraintEqualToAnchor:self.speedVariationCell.contentView.centerYAnchor],
        [variationBadge.widthAnchor constraintEqualToConstant:30.0],
        [variationBadge.heightAnchor constraintEqualToConstant:30.0],
        [variationTitle.leadingAnchor constraintEqualToAnchor:variationBadge.trailingAnchor constant:10.0],
        [variationTitle.topAnchor constraintEqualToAnchor:self.speedVariationCell.contentView.topAnchor constant:10.0],
        [self.speedVariationValueLabel.leadingAnchor constraintEqualToAnchor:variationTitle.leadingAnchor],
        [self.speedVariationValueLabel.topAnchor constraintEqualToAnchor:variationTitle.bottomAnchor constant:2.0],
        [variationSlider.topAnchor constraintEqualToAnchor:self.speedVariationCell.contentView.topAnchor constant:12.0],
        [variationSlider.trailingAnchor constraintEqualToAnchor:self.speedVariationCell.contentView.trailingAnchor constant:-14.0],
        [variationSlider.widthAnchor constraintEqualToConstant:140.0],
        [variationSlider.bottomAnchor constraintEqualToAnchor:self.speedVariationCell.contentView.bottomAnchor constant:-12.0]
    ]];

    // Draw-on-map toolbar (Undo / Done), shown only while drawing a direct path.
    self.drawUndoButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.drawUndoButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.drawUndoButton setTitle:@"Undo" forState:UIControlStateNormal];
    self.drawUndoButton.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    self.drawUndoButton.backgroundColor = [MapPickerViewController neumorphicSurfaceColor];
    self.drawUndoButton.layer.cornerRadius = 11.0;
    self.drawUndoButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.drawUndoButton addTarget:self action:@selector(handleDrawUndoTapped) forControlEvents:UIControlEventTouchUpInside];

    self.drawDoneButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.drawDoneButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.drawDoneButton setTitle:@"Done" forState:UIControlStateNormal];
    self.drawDoneButton.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
    self.drawDoneButton.tintColor = UIColor.systemGreenColor;
    self.drawDoneButton.backgroundColor = [MapPickerViewController neumorphicSurfaceColor];
    self.drawDoneButton.layer.cornerRadius = 11.0;
    self.drawDoneButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.drawDoneButton addTarget:self action:@selector(handleDrawDoneTapped) forControlEvents:UIControlEventTouchUpInside];

    [self.mapContainer addSubview:self.drawUndoButton];
    [self.mapContainer addSubview:self.drawDoneButton];
    [NSLayoutConstraint activateConstraints:@[
        [self.drawUndoButton.trailingAnchor constraintEqualToAnchor:self.mapContainer.trailingAnchor constant:-12.0],
        [self.drawUndoButton.bottomAnchor constraintEqualToAnchor:self.mapHintLabel.topAnchor constant:-8.0],
        [self.drawUndoButton.widthAnchor constraintEqualToConstant:72.0],
        [self.drawUndoButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0],
        [self.drawDoneButton.trailingAnchor constraintEqualToAnchor:self.drawUndoButton.leadingAnchor constant:-8.0],
        [self.drawDoneButton.bottomAnchor constraintEqualToAnchor:self.drawUndoButton.bottomAnchor],
        [self.drawDoneButton.widthAnchor constraintEqualToConstant:72.0],
        [self.drawDoneButton.heightAnchor constraintEqualToAnchor:self.drawUndoButton.heightAnchor]
    ]];
    self.drawUndoButton.hidden = YES;
    self.drawDoneButton.hidden = YES;

    // One-finger freehand paint while drawing; two-finger pan still belongs to MKMapView.
    self.drawPanGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleDrawPan:)];
    self.drawPanGesture.minimumNumberOfTouches = 1;
    self.drawPanGesture.maximumNumberOfTouches = 1;
    self.drawPanGesture.delegate = self;
    [self.mapView addGestureRecognizer:self.drawPanGesture];
    for (UIGestureRecognizer *gesture in self.mapView.gestureRecognizers) {
        if ([gesture isKindOfClass:[UIPanGestureRecognizer class]] && gesture != self.drawPanGesture) {
            [gesture requireGestureRecognizerToFail:self.drawPanGesture];
        }
    }

    // Secondary controls cell — also built once.
    self.routeSecondaryControlsCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.routeSecondaryControlsCell.backgroundColor = UIColor.clearColor;
    self.routeSecondaryControlsCell.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
    self.routeSecondaryControlsCell.selectionStyle = UITableViewCellSelectionStyleNone;
    self.routeSecondaryControlsCell.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);
    UIStackView *secondaryStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.slowerRouteButton, self.fasterRouteButton, self.holdRouteButton]];
    secondaryStack.translatesAutoresizingMaskIntoConstraints = NO;
    secondaryStack.axis = UILayoutConstraintAxisHorizontal;
    secondaryStack.spacing = 8.0;
    secondaryStack.distribution = UIStackViewDistributionFillEqually;
    [self.routeSecondaryControlsCell.contentView addSubview:secondaryStack];
    [NSLayoutConstraint activateConstraints:@[
        [secondaryStack.topAnchor constraintEqualToAnchor:self.routeSecondaryControlsCell.contentView.topAnchor constant:11.0],
        [secondaryStack.leadingAnchor constraintEqualToAnchor:self.routeSecondaryControlsCell.contentView.leadingAnchor constant:4.0],
        [secondaryStack.trailingAnchor constraintEqualToAnchor:self.routeSecondaryControlsCell.contentView.trailingAnchor constant:-4.0],
        [secondaryStack.bottomAnchor constraintEqualToAnchor:self.routeSecondaryControlsCell.contentView.bottomAnchor constant:-17.0],
        [secondaryStack.heightAnchor constraintEqualToConstant:52.0]
    ]];

    // Cancel cell
    self.routeCancelCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.routeCancelCell.backgroundColor = UIColor.clearColor;
    self.routeCancelCell.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
    self.routeCancelCell.selectionStyle = UITableViewCellSelectionStyleNone;
    self.routeCancelCell.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);

    [self ls_updateRoutePlaybackCell];
}

- (UIButton *)ls_makeSecondaryControlWithTitle:(NSString *)title symbolName:(NSString *)symbolName {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [MapPickerViewController configureActionButton:button
                                             title:title
                                        symbolName:symbolName
                                        symbolSize:14.0
                                              font:[UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold]
                                   foregroundColor:UIColor.labelColor];
    [MapPickerViewController makeButtonTactileNeumorphic:button
                                              baseColor:[MapPickerViewController neumorphicSurfaceColor]
                                         highlightColor:[MapPickerViewController neumorphicHighlightColor]
                                            shadowColor:[MapPickerViewController neumorphicShadowColor]
                                           cornerRadius:12.0];
    [button addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [button addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    return button;
}

- (void)handleSlowerRouteTapped {
    [LSPlusHaptics impactLight];
    [LSPlusActions nudgeSpeed:-1];
    [self ls_updateRoutePlaybackCell];
}

- (void)handleFasterRouteTapped {
    [LSPlusHaptics impactLight];
    [LSPlusActions nudgeSpeed:1];
    [self ls_updateRoutePlaybackCell];
}

- (void)handleHoldRouteTapped {
    [LSPlusHaptics impactMedium];
    [LSPlusActions holdHere];
    [self.tableView reloadData];
}

- (void)ls_updateRoutePlaybackCell {
    // Update labels and titles only — never remove views or create constraints here.
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    LSUnitSystem units = [PersistenceManager shared].unitSystem;
    if (simulator.isSimulating) {
        if (simulator.isPaused) {
            self.playbackStatusLabel.text = [NSString stringWithFormat:@"Paused · %@ left", LSFormatDuration(simulator.remainingTime)];
        } else if (simulator.isWaiting) {
            self.playbackStatusLabel.text = [NSString stringWithFormat:@"%@ · %@ left",
                                             simulator.waitReason ?: @"Waiting", LSFormatDuration(simulator.remainingTime)];
        } else {
            self.playbackStatusLabel.text = [NSString stringWithFormat:@"%@ left · %@",
                                             LSFormatDuration(simulator.remainingTime),
                                             LSFormatSpeed(simulator.currentSpeedMetersPerSecond * 3.6, units)];
        }
        [MapPickerViewController updateActionButton:self.pauseRouteButton
                                              title:simulator.isPaused ? @"Resume" : @"Pause"
                                         symbolName:simulator.isPaused ? @"play.fill" : @"pause.fill"];
    } else {
        self.playbackStatusLabel.text = @"Route stopped";
        [MapPickerViewController updateActionButton:self.pauseRouteButton title:@"Pause" symbolName:@"pause.fill"];
    }
}

- (void)ls_updateRouteWaypointLabels {
    if (self.startAnnotation && CLLocationCoordinate2DIsValid(self.startAnnotation.coordinate)) {
        if (self.startWaypointName.length > 0) {
            self.routeStartSubLabel.text = [NSString stringWithFormat:@"%@\n%.6f, %.6f",
                                            self.startWaypointName,
                                            self.startAnnotation.coordinate.latitude,
                                            self.startAnnotation.coordinate.longitude];
        } else {
            self.routeStartSubLabel.text = [NSString stringWithFormat:@"%.6f, %.6f",
                                            self.startAnnotation.coordinate.latitude,
                                            self.startAnnotation.coordinate.longitude];
        }
    } else {
        self.routeStartSubLabel.text = @"Tap to search or tap map";
    }

    if (self.destinationAnnotation && CLLocationCoordinate2DIsValid(self.destinationAnnotation.coordinate)) {
        if (self.destinationWaypointName.length > 0) {
            self.routeDestSubLabel.text = [NSString stringWithFormat:@"%@\n%.6f, %.6f",
                                            self.destinationWaypointName,
                                            self.destinationAnnotation.coordinate.latitude,
                                            self.destinationAnnotation.coordinate.longitude];
        } else {
            self.routeDestSubLabel.text = [NSString stringWithFormat:@"%.6f, %.6f",
                                            self.destinationAnnotation.coordinate.latitude,
                                            self.destinationAnnotation.coordinate.longitude];
        }
    } else {
        self.routeDestSubLabel.text = @"Tap to search or tap map";
    }
}

- (void)updateCoordinateModeVisibility {
    BOOL routeMode = self.coordinateMode == LSMapPickerCoordinateModeRoute;

    if (routeMode) {
        if (self.pinAnnotation) {
            [self.mapView removeAnnotation:self.pinAnnotation];
        }
        if (!self.startAnnotation) {
            self.routePlacementPhase = LSRoutePlacementPhaseStart;
            self.mapHintLabel.text = @"  Tap map for route start  ";
        }
    } else {
        if (![[LSRouteSimulator shared] isSimulating]) {
            [self ls_clearRouteAnnotationsAndOverlay];
            self.mapHintLabel.text = @"  Tap map or drag pin  ";
            if (self.pinAnnotation && self.mapConfigured && ![self.mapView.annotations containsObject:self.pinAnnotation]) {
                [self.mapView addAnnotation:self.pinAnnotation];
            }
        } else {
            if (self.pinAnnotation) {
                [self.mapView removeAnnotation:self.pinAnnotation];
            }
            self.mapHintLabel.text = @"  Simulation in progress  ";
        }
    }

    [self ls_updateRouteWaypointLabels];
    [self ls_updateRoutePlaybackCell];
    [self refreshStatusPill];
    [self.tableView reloadData];
}

- (void)ls_clearRouteAnnotationsAndOverlay {
    self.startWaypointName = nil;
    self.destinationWaypointName = nil;
    if (self.startAnnotation) {
        [self.mapView removeAnnotation:self.startAnnotation];
        self.startAnnotation = nil;
    }
    if (self.destinationAnnotation) {
        [self.mapView removeAnnotation:self.destinationAnnotation];
        self.destinationAnnotation = nil;
    }
    if (self.vehicleAnnotation) {
        [self.mapView removeAnnotation:self.vehicleAnnotation];
        self.vehicleAnnotation = nil;
    }
    if (self.routePolyline) {
        [self.mapView removeOverlay:self.routePolyline];
        self.routePolyline = nil;
    }
    self.fetchedRoute = nil;
}

#pragma mark - Freehand paint & road snapping

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.drawPanGesture) return self.isDrawingDirectPath;
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    (void)gestureRecognizer; (void)otherGestureRecognizer;
    return NO;
}

- (void)handleDrawPan:(UIPanGestureRecognizer *)gesture {
    if (!self.isDrawingDirectPath) return;
    CGPoint point = [gesture locationInView:self.mapView];
    CLLocationCoordinate2D coord = [self.mapView convertPoint:point toCoordinateFromView:self.mapView];
    if (!CLLocationCoordinate2DIsValid(coord)) return;
    CLLocation *location = [[CLLocation alloc] initWithLatitude:coord.latitude longitude:coord.longitude];

    if (gesture.state == UIGestureRecognizerStateBegan) {
        // Freehand paint: keep the existing stroke and append as soon as a finger
        // touches down again, so drawing mode stays active until two-finger pan
        // moves the map or you tap Done / Undo.
        if (!self.drawRawPoints || self.drawRawPoints.count == 0) {
            self.drawRawPoints = [NSMutableArray arrayWithObject:location];
            self.drawnPathPoints = [NSMutableArray arrayWithObject:location];
        } else {
            [self.drawRawPoints addObject:location];
            [self.drawnPathPoints addObject:location];
        }
        self.snappedRoadCoords = @[];
        self.isSnappedToRoad = NO;
        self.lastSnapRequestCount = 0;
        self.mapHintLabel.text = @"  Drag one finger to paint · two fingers to pan  ";
        [self ls_updateDrawOverlay];
        [LSPlusHaptics impactLight];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        CLLocation *last = self.drawRawPoints.lastObject;
        if (last && [last distanceFromLocation:location] < 4.0) return;
        [self.drawRawPoints addObject:location];
        [self ls_applyRoadSnapToStroke];
        [self ls_updateDrawOverlay];
        if (self.drawRawPoints.count - self.lastSnapRequestCount >= 8) {
            [self ls_requestRoadSnapForStroke];
        }
        return;
    }
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        [self ls_requestRoadSnapForStroke];
        self.mapHintLabel.text = @"  Drag one finger to paint · two fingers to pan · Undo or Done  ";
    }
}

- (void)ls_requestRoadSnapForStroke {
    NSArray<CLLocation *> *raw = [self.drawRawPoints copy];
    if (raw.count < 2) return;
    self.lastSnapRequestCount = raw.count;
    NSUInteger revision = ++self.snapRevision;
    __weak typeof(self) weakSelf = self;
    [[LSPlusRoadSnap shared] snapCoordinates:raw completion:^(NSArray<CLLocation *> * _Nullable snapped, NSUInteger matchedCount) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf || revision != strongSelf.snapRevision || !strongSelf.isDrawingDirectPath) return;
        strongSelf.snappedRoadCoords = matchedCount > 0 ? (snapped ?: @[]) : @[];
        [strongSelf ls_applyRoadSnapToStroke];
        [strongSelf ls_updateDrawOverlay];
    }];
}

- (void)ls_applyRoadSnapToStroke {
    NSArray<CLLocation *> *raw = self.drawRawPoints;
    NSArray<CLLocation *> *road = self.snappedRoadCoords;
    if (raw.count == 0) return;
    NSMutableArray<CLLocation *> *blended = [NSMutableArray arrayWithCapacity:raw.count];
    // Hysteresis: lock onto a nearby road (25m), hold while within 45m,
    // release into freehand when the finger goes farther off-road.
    const double enterThreshold = 25.0;
    const double holdThreshold = 45.0;
    for (NSUInteger i = 0; i < raw.count; i++) {
        CLLocation *finger = raw[i];
        CLLocation *snapped = (i < road.count && [road[i] isKindOfClass:[CLLocation class]]) ? road[i] : nil;
        double distance = snapped ? [finger distanceFromLocation:snapped] : INFINITY;
        double threshold = self.isSnappedToRoad ? holdThreshold : enterThreshold;
        if (snapped && distance <= threshold) {
            self.isSnappedToRoad = YES;
            [blended addObject:snapped];
        } else {
            self.isSnappedToRoad = NO;
            [blended addObject:finger];
        }
    }
    self.drawnPathPoints = blended;
}

- (void)ls_handleRouteMapTap:(CLLocationCoordinate2D)coordinate {
    if (self.isDrawingDirectPath) {
        // Taps do not add points in freehand paint mode; drag one finger to draw.
        self.mapHintLabel.text = @"  Drag one finger to paint · two fingers to pan  ";
        [LSPlusHaptics selection];
        return;
    }
    if (self.isAwaitingStopPin) {
        [self ls_placeAwaitingStopAtCoordinate:coordinate];
        return;
    }
    if (self.activePlacementTarget == LSActivePlacementDestination) {
        [self applyRouteWaypointCoordinate:coordinate name:nil forTarget:LSRouteWaypointTargetDestination];
        return;
    }
    if (self.activePlacementTarget == LSActivePlacementStart) {
        [self applyRouteWaypointCoordinate:coordinate name:nil forTarget:LSRouteWaypointTargetStart];
        return;
    }
    if (self.expandedStopIndex >= 0 && self.routePlan &&
        (NSUInteger)self.expandedStopIndex < self.routePlan.stops.count) {
        [self ls_applyStopCoordinate:coordinate name:nil atIndex:(NSUInteger)self.expandedStopIndex];
        NSUInteger idx = (NSUInteger)self.expandedStopIndex;
        for (id<MKAnnotation> annotation in self.mapView.annotations) {
            if ([annotation isKindOfClass:[LSRouteStopAnnotation class]] &&
                ((LSRouteStopAnnotation *)annotation).stopIndex == idx) {
                MKAnnotationView *view = [self.mapView viewForAnnotation:annotation];
                if (view) {
                    view.alpha = 0.25;
                    [LSPlusMotion animateRole:LSMotionRoleEmphasis animations:^{
                        view.alpha = 1.0;
                    } completion:nil];
                }
                break;
            }
        }
        return;
    }

    BOOL isStart = (self.routePlacementPhase == LSRoutePlacementPhaseStart || !self.startAnnotation);
    MKAnnotationView *bounceView = nil;

    if (isStart) {
        if (!self.startAnnotation) {
            self.startAnnotation = [[LSStartAnnotation alloc] init];
            self.startAnnotation.title = @"Start";
            [self.mapView addAnnotation:self.startAnnotation];
        }
        self.startAnnotation.coordinate = coordinate;
        bounceView = [self.mapView viewForAnnotation:self.startAnnotation];
        self.startWaypointName = nil;
        self.routePlacementPhase = LSRoutePlacementPhaseDestination;
        self.mapHintLabel.text = @"  Tap map for destination  ";
    } else {
        if (!self.destinationAnnotation) {
            self.destinationAnnotation = [[LSDestinationAnnotation alloc] init];
            self.destinationAnnotation.title = @"Destination";
            [self.mapView addAnnotation:self.destinationAnnotation];
        }
        self.destinationAnnotation.coordinate = coordinate;
        bounceView = [self.mapView viewForAnnotation:self.destinationAnnotation];
        self.destinationWaypointName = nil;
        self.routePlacementPhase = LSRoutePlacementPhaseStart;
        self.mapHintLabel.text = @"  Tap map to move start  ";
    }

    if (bounceView) {
        bounceView.alpha = 0.25;
        [LSPlusMotion animateRole:LSMotionRoleEmphasis animations:^{
            bounceView.alpha = 1.0;
        } completion:nil];
    }

    self.fetchedRoute = nil;
    if (self.routePolyline) {
        [self.mapView removeOverlay:self.routePolyline];
        self.routePolyline = nil;
    }

    [self ls_updateRouteWaypointLabels];
    [self ls_updateRoutePlaybackCell];
    [self.tableView reloadData];
}

- (MKDirectionsTransportType)ls_directionsTransportType {
    switch (self.transportModeSegment.selectedSegmentIndex) {
        case 0:
        case 1:
            return MKDirectionsTransportTypeWalking;
        case 2:
        case 3:
        default:
            return MKDirectionsTransportTypeAutomobile;
    }
}

- (LSTransportMode)ls_selectedTransportMode {
    switch (self.transportModeSegment.selectedSegmentIndex) {
        case 0: return LSTransportModeWalking;
        case 1: return LSTransportModeCycling;
        case 2: return LSTransportModeDriving;
        default: return LSTransportModeCustom;
    }
}

- (void)handleGetRouteTapped {
    if (!self.startAnnotation || !self.destinationAnnotation) {
        [self playRouteFailureHaptic];
        return;
    }
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    BOOL wasReady = (self.fetchedRoute != nil) || (self.routePlan && self.routePlan.legCoordinates.count > 0);
    self.appleExpectedTravelTime = 0.0;
    [self.routeSpinner startAnimating];
    NSMutableArray *legPoints = [NSMutableArray arrayWithCapacity:MAX(1, plan.stops.count - 1)];
    [self ls_fetchLegsForPlan:plan index:0 legPoints:legPoints wasReady:wasReady];
}

- (void)ls_failDirections {
    [self.routeSpinner stopAnimating];
    [self playRouteFailureHaptic];
    self.statusLabel.text = @"Route fetch failed";
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshStatusPill];
    });
}

- (void)ls_fetchLegsForPlan:(LSRoutePlan *)plan
                      index:(NSUInteger)index
                  legPoints:(NSMutableArray *)legPoints
                   wasReady:(BOOL)wasReady {
    if (index >= plan.stops.count - 1) {
        [self ls_finishDirectionsForPlan:plan legPoints:legPoints wasReady:wasReady];
        return;
    }
    LSRouteStop *arriving = plan.stops[index + 1];
    if (arriving.pathType == LSRoutePathTypeDirect &&
        index < plan.legCoordinates.count && [plan.legCoordinates[index] count] >= 2) {
        [legPoints addObject:plan.legCoordinates[index]];
        [self ls_fetchLegsForPlan:plan index:index + 1 legPoints:legPoints wasReady:wasReady];
        return;
    }
    CLLocationCoordinate2D from = plan.stops[index].coordinate;
    CLLocationCoordinate2D to = arriving.coordinate;
    if (!CLLocationCoordinate2DIsValid(from) || !CLLocationCoordinate2DIsValid(to)) {
        [self ls_failDirections];
        return;
    }
    MKDirectionsRequest *request = [[MKDirectionsRequest alloc] init];
    request.source = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:from]];
    request.destination = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:to]];
    request.transportType = (arriving.pathType == LSRoutePathTypeWalking)
        ? MKDirectionsTransportTypeWalking : MKDirectionsTransportTypeAutomobile;
    __weak typeof(self) weakSelf = self;
    [[[MKDirections alloc] initWithRequest:request] calculateDirectionsWithCompletionHandler:^(MKDirectionsResponse * _Nullable response, NSError * _Nullable error) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || response.routes.count == 0) {
                [strongSelf ls_failDirections];
                return;
            }
            MKRoute *route = response.routes.firstObject;
            strongSelf.appleExpectedTravelTime += route.expectedTravelTime;
            NSUInteger count = route.polyline.pointCount;
            CLLocationCoordinate2D *raw = malloc(sizeof(CLLocationCoordinate2D) * count);
            NSMutableArray<CLLocation *> *points = [NSMutableArray arrayWithCapacity:count];
            if (raw) {
                [route.polyline getCoordinates:raw range:NSMakeRange(0, count)];
                for (NSUInteger i = 0; i < count; i++) {
                    [points addObject:[[CLLocation alloc] initWithLatitude:raw[i].latitude longitude:raw[i].longitude]];
                }
                free(raw);
            }
            [legPoints addObject:[points copy]];
            [strongSelf ls_fetchLegsForPlan:plan index:index + 1 legPoints:legPoints wasReady:wasReady];
        });
    }];
}

- (void)ls_finishDirectionsForPlan:(LSRoutePlan *)plan
                         legPoints:(NSArray *)legPoints
                          wasReady:(BOOL)wasReady {
    [self.routeSpinner stopAnimating];
    plan.legCoordinates = legPoints;
    self.fetchedRoute = nil;
    NSUInteger total = 0;
    for (NSArray *leg in legPoints) total += leg.count;
    CLLocationCoordinate2D *flat = total > 0 ? malloc(sizeof(CLLocationCoordinate2D) * total) : NULL;
    NSUInteger cursor = 0;
    for (NSArray<CLLocation *> *leg in legPoints) {
        for (CLLocation *location in leg) {
            if (cursor < total) flat[cursor++] = location.coordinate;
        }
    }
    if (self.routePolyline) [self.mapView removeOverlay:self.routePolyline];
    self.routePolyline = (flat && total >= 2) ? [MKPolyline polylineWithCoordinates:flat count:total] : nil;
    free(flat);
    if (self.routePolyline) {
        [self.mapView addOverlay:self.routePolyline];
        [self.mapView setVisibleMapRect:self.routePolyline.boundingMapRect edgePadding:UIEdgeInsetsMake(48, 48, 48, 48) animated:YES];
    }
    [self ls_updateRouteWaypointLabels];
    [self ls_updateRoutePlaybackCell];
    [self ls_syncStopAnnotations];
    if (!wasReady) {
        [self.tableView beginUpdates];
        [self.tableView insertRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:0 inSection:LSPlusRouteSectionControls]]
                            withRowAnimation:UITableViewRowAnimationAutomatic];
        [self.tableView endUpdates];
    } else {
        [self.tableView reloadData];
    }
    [self refreshStatusPill];
    [LSPlusHaptics success];
}

- (void)handleTransportModeChanged:(UISegmentedControl *)sender {
    (void)sender;
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    simulator.transportMode = [self ls_selectedTransportMode];
    if (simulator.transportMode == LSTransportModeCustom) {
        NSNumber *parsed = [self ls_parsedCoordinateComponentFromText:self.customSpeedField.text];
        simulator.customSpeedKmh = parsed ? parsed.doubleValue : 30.0;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.customSpeedField becomeFirstResponder];
        });
    } else {
        [self.customSpeedField resignFirstResponder];
    }
    [self.tableView reloadData];
}

- (void)dismissCustomSpeedKeyboard {
    [self.customSpeedField resignFirstResponder];
    NSNumber *parsed = [self ls_parsedCoordinateComponentFromText:self.customSpeedField.text];
    double speedVal = parsed ? parsed.doubleValue : 30.0;
    if (speedVal < 1.0) speedVal = 1.0;
    if (speedVal > 300.0) speedVal = 300.0;
    self.customSpeedField.text = [NSString stringWithFormat:@"%.1f km/h", speedVal];
    [LSRouteSimulator shared].customSpeedKmh = speedVal;
}

- (void)handleSnapStartToCurrentLocation {
    [self ls_animateButtonBounce:self.snapStartButton];
    CLLocationCoordinate2D snapCoordinate = kCLLocationCoordinate2DInvalid;
    if ([[PersistenceManager shared] isSpoofingEnabled] && [[PersistenceManager shared] hasStoredCoordinate]) {
        snapCoordinate = [[PersistenceManager shared] spoofCoordinate];
    } else if (self.pinAnnotation && CLLocationCoordinate2DIsValid(self.pinAnnotation.coordinate)) {
        snapCoordinate = self.pinAnnotation.coordinate;
    } else if ([PersistenceManager shared].hasRealCoordinate) {
        snapCoordinate = [PersistenceManager shared].lastRealCoordinate;
    } else if (self.mapView.userLocation && CLLocationCoordinate2DIsValid(self.mapView.userLocation.coordinate) &&
               fabs(self.mapView.userLocation.coordinate.latitude) > 0.0001) {
        snapCoordinate = self.mapView.userLocation.coordinate;
    }

    if (!CLLocationCoordinate2DIsValid(snapCoordinate)) {
        [self playRouteFailureHaptic];
        return;
    }

    if (!self.startAnnotation) {
        self.startAnnotation = [[LSStartAnnotation alloc] init];
        self.startAnnotation.title = @"Start";
        [self.mapView addAnnotation:self.startAnnotation];
    }
    self.startAnnotation.coordinate = snapCoordinate;
    self.startWaypointName = @"Current Location";
    self.routePlacementPhase = self.destinationAnnotation ? LSRoutePlacementPhaseStart : LSRoutePlacementPhaseDestination;
    self.mapHintLabel.text = self.destinationAnnotation ? @"  Tap Get Route Directions  " : @"  Tap map for destination  ";

    [self ls_updateRouteWaypointLabels];

    [LSPlusHaptics impactMedium];

    self.mapHintLabel.text = self.destinationAnnotation ? @"  Tap Get Route Directions  " : @"  Tap map for destination  ";
    [self.mapView setCenterCoordinate:snapCoordinate animated:YES];
}

- (void)handlePauseRouteTapped {
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    if (simulator.isPaused) {
        [simulator resume];
        [MapPickerViewController updateActionButton:self.pauseRouteButton title:@"Pause" symbolName:@"pause.fill"];
    } else {
        [simulator pause];
        [MapPickerViewController updateActionButton:self.pauseRouteButton title:@"Resume" symbolName:@"play.fill"];
        CLLocationCoordinate2D coord = simulator.currentCoordinate;
        if (CLLocationCoordinate2DIsValid(coord)) {
            [[PersistenceManager shared] setSpoofCoordinate:coord enabled:YES];
        }
    }
}

- (void)handleStopRouteTapped {
    [self ls_stopPlaybackRefreshTimer];
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    CLLocationCoordinate2D coord = simulator.currentCoordinate;
    [LSPlusActions holdHere];
    if (CLLocationCoordinate2DIsValid(coord)) {
        self.selectedCoordinate = coord;
        [self syncFieldsFromCoordinate];
    }
    [PersistenceManager shared].simulationWasActive = NO;
    if (self.vehicleAnnotation) {
        [self.mapView removeAnnotation:self.vehicleAnnotation];
        self.vehicleAnnotation = nil;
    }
    [self playSimulationStopHaptic];
    [self ls_updateRoutePlaybackCell];
    [self refreshStatusPill];
    [self.tableView reloadData];
}

- (void)restoreSimulationUIIfNeeded {
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    if (simulator.isSimulating) {
        [self restoreRouteUIFromSimulator];
        return;
    }

    if (![PersistenceManager shared].simulationWasActive) {
        return;
    }

    [PersistenceManager shared].simulationWasActive = NO;
    self.statusLabel.text = @"Previous route checkpoint expired";
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshStatusPill];
    });
}

- (void)restoreRouteUIFromSimulator {
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    NSArray<LSRoutePoint *> *points = simulator.routePoints;
    if (points.count < 2) return;

    self.startAnnotation = [[LSStartAnnotation alloc] init];
    self.startAnnotation.title = @"Start";
    self.startAnnotation.coordinate = simulator.startCoordinate;
    [self.mapView addAnnotation:self.startAnnotation];

    self.destinationAnnotation = [[LSDestinationAnnotation alloc] init];
    self.destinationAnnotation.title = @"Destination";
    self.destinationAnnotation.coordinate = simulator.destinationCoordinate;
    [self.mapView addAnnotation:self.destinationAnnotation];

    NSUInteger count = points.count;
    CLLocationCoordinate2D *coords = malloc(sizeof(CLLocationCoordinate2D) * count);
    if (!coords) return;
    for (NSUInteger i = 0; i < count; i++) {
        coords[i] = points[i].coordinate;
    }
    self.routePolyline = [MKPolyline polylineWithCoordinates:coords count:count];
    free(coords);
    [self.mapView addOverlay:self.routePolyline];

    [self.mapView setVisibleMapRect:self.routePolyline.boundingMapRect
                        edgePadding:UIEdgeInsetsMake(48.0, 48.0, 48.0, 48.0)
                           animated:NO];

    if (self.pinAnnotation) {
        [self.mapView removeAnnotation:self.pinAnnotation];
    }

    if (simulator.isSimulating) {
        self.vehicleAnnotation = [[LSSimulationVehicleAnnotation alloc] init];
        self.vehicleAnnotation.title = @"Current Position";
        self.vehicleAnnotation.coordinate = simulator.currentCoordinate;
        [self.mapView addAnnotation:self.vehicleAnnotation];
    }

    self.coordinateMode = LSMapPickerCoordinateModeRoute;
    self.panelTab = LSMapPickerPanelTabRoute;
    self.panelTabSegment.selectedSegmentIndex = 1;
    self.coordinateModeSegment.selectedSegmentIndex = LSMapPickerCoordinateModeRoute;
    self.mapHintLabel.text = @"";

    self.selectedCoordinate = simulator.currentCoordinate;
    [self syncFieldsFromCoordinate];

    switch (simulator.transportMode) {
        case LSTransportModeWalking: self.transportModeSegment.selectedSegmentIndex = 0; break;
        case LSTransportModeCycling: self.transportModeSegment.selectedSegmentIndex = 1; break;
        case LSTransportModeDriving: self.transportModeSegment.selectedSegmentIndex = 2; break;
        case LSTransportModeCustom: self.transportModeSegment.selectedSegmentIndex = 3; break;
    }

    [self ls_updateRouteWaypointLabels];
    [self ls_updateRoutePlaybackCell];
    [self refreshStatusPill];
    [self.tableView reloadData];
}

#pragma mark - Table View Data Source for Route Mode

- (NSDictionary *)ls_waypointDescriptorForRow:(NSInteger)row {
    NSArray *rows = [self ls_waypointRowDescriptors];
    return (row >= 0 && (NSUInteger)row < rows.count) ? rows[row] : nil;
}

- (NSInteger)ls_routeBaseSections {
    return (self.fetchedRoute != nil || [[LSRouteSimulator shared] isSimulating]) ? 4 : 2;
}

- (NSArray<NSDictionary *> *)ls_waypointRowDescriptors {
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    NSUInteger stopCount = plan.stops.count > 2 ? plan.stops.count - 2 : 0;
    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject:@{@"kind": @(LSWaypointRowStart), @"stop": @(0)}];
    for (NSUInteger i = 1; i <= stopCount; i++) {
        [rows addObject:@{@"kind": @(LSWaypointRowStop), @"stop": @(i)}];
        if (self.expandedStopIndex == (NSInteger)i) {
            [rows addObject:@{@"kind": @(LSWaypointRowStopPath), @"stop": @(i)}];
            [rows addObject:@{@"kind": @(LSWaypointRowStopWait), @"stop": @(i)}];
            [rows addObject:@{@"kind": @(LSWaypointRowStopPlace), @"stop": @(i)}];
            if (plan.stops[i].placeType == LSStopPlaceTypeParkingGarage) {
                [rows addObject:@{@"kind": @(LSWaypointRowGarageFloor), @"stop": @(i)}];
                [rows addObject:@{@"kind": @(LSWaypointRowGarageDirection), @"stop": @(i)}];
            }
        }
    }
    [rows addObject:@{@"kind": @(LSWaypointRowDestination), @"stop": @(0)}];
    [rows addObject:@{@"kind": @(LSWaypointRowAddStop), @"stop": @(0)}];
    [rows addObject:@{@"kind": @(LSWaypointRowClearRoute), @"stop": @(0)}];
    return [rows copy];
}

- (NSArray<NSNumber *> *)ls_motionRowKinds {
    // 0 header, 1 speed mode, 2 custom speed, 3 smooth toggle, 4 profile,
    // 5 variation, 6 traffic lights, 7 default wait, 8 finish in
    if (!self.motionExpanded) return @[@0];
    BOOL smooth = self.routePlan ? self.routePlan.smoothMotion : [PersistenceManager shared].smoothMotion;
    BOOL custom = (self.transportModeSegment.selectedSegmentIndex == 3);
    NSMutableArray *rows = [NSMutableArray arrayWithObjects:@0, @1, nil];
    if (custom) [rows addObject:@2];
    [rows addObject:@3];
    if (smooth) [rows addObject:@4];
    [rows addObjectsFromArray:@[@5, @6, @7, @8]];
    return [rows copy];
}

- (NSInteger)ls_routeNumberOfSections {
    [self ls_currentRoutePlan];
    return LSPlusRouteSectionCount;
}

- (NSInteger)ls_routeNumberOfRowsInSection:(NSInteger)section {
    [self ls_currentRoutePlan];
    switch (section) {
        case LSPlusRouteSectionWaypoints: return [self ls_waypointRowDescriptors].count;
        case LSPlusRouteSectionControls: {
            if ([LSRouteSimulator shared].isSimulating) return 2;
            BOOL ready = (self.fetchedRoute != nil) || (self.routePlan && self.routePlan.legCoordinates.count > 0);
            return ready ? 2 : 1;
        }
        case LSPlusRouteSectionMotionSpeed: return [self ls_motionRowKinds].count;
        case LSPlusRouteSectionTools: return [self ls_routeToolsRowCount];
        default: return 0;
    }
}

- (nullable NSString *)ls_routeTitleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case LSPlusRouteSectionWaypoints: return @"Route Waypoints";
        case LSPlusRouteSectionControls: return @"Route Controls";
        case LSPlusRouteSectionMotionSpeed: return @"Motion & Speed";
        case LSPlusRouteSectionTools: return @"Route Tools";
        default: return nil;
    }
}

- (NSString *)ls_placeNameForType:(LSStopPlaceType)type {
    switch (type) {
        case LSStopPlaceTypeGate: return @"Gate";
        case LSStopPlaceTypeParkingGarage: return @"Parking garage";
        case LSStopPlaceTypeDriveThru: return @"Drive-thru";
        default: return @"None";
    }
}

- (NSString *)ls_pathNameForType:(LSRoutePathType)type {
    switch (type) {
        case LSRoutePathTypeWalking: return @"Walking";
        case LSRoutePathTypeDriving: return @"Driving";
        case LSRoutePathTypeDirect: return @"Direct";
    }
    return @"Driving";
}

- (UITableViewCell *)ls_routeCellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LSRoutePlan *plan = [self ls_currentRoutePlan];

    if (indexPath.section == 0) {
        NSArray *descriptors = [self ls_waypointRowDescriptors];
        if (indexPath.row < 0 || (NSUInteger)indexPath.row >= descriptors.count) return [[UITableViewCell alloc] init];
        NSDictionary *descriptor = descriptors[indexPath.row];
        LSWaypointRowKind kind = (LSWaypointRowKind)[descriptor[@"kind"] integerValue];
        NSUInteger stopIndex = [descriptor[@"stop"] unsignedIntegerValue];

        if (kind == LSWaypointRowStart) return self.routeStartCell;
        if (kind == LSWaypointRowDestination) return self.routeDestCell;
        if (kind == LSWaypointRowAddStop) {
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:self.isAwaitingStopPin ? @"Tap Map to Place Stop" : @"Add Stop"
                                      subtitle:self.isAwaitingStopPin ? @"Choose the spot on the map, then drag or search" : @"Tap, then place the pin on the map"
                                    symbolName:self.isAwaitingStopPin ? @"hand.tap.fill" : @"plus.circle.fill"
                                     tintColor:UIColor.systemGreenColor
                                accessoryView:nil
                                    disclosure:NO];
        }
        if (kind == LSWaypointRowClearRoute) {
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Clear Route"
                                      subtitle:@"Start fresh — clear waypoints, stops and road data"
                                    symbolName:@"trash.fill"
                                     tintColor:UIColor.systemRedColor
                                accessoryView:nil
                                    disclosure:NO];
        }

        if (stopIndex == 0 || stopIndex >= plan.stops.count) return [[UITableViewCell alloc] init];
        LSRouteStop *stop = plan.stops[stopIndex];

        if (kind == LSWaypointRowStop) {
            UIView *accessory = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 72, 36)];
            UIButton *searchBtn = [UIButton buttonWithType:UIButtonTypeSystem];
            searchBtn.frame = CGRectMake(0, 2, 34, 32);
            [searchBtn setImage:[UIImage systemImageNamed:@"magnifyingglass"] forState:UIControlStateNormal];
            searchBtn.tintColor = UIColor.systemBlueColor;
            searchBtn.tag = (NSInteger)stopIndex;
            [searchBtn addTarget:self action:@selector(handleStopSearchTapped:) forControlEvents:UIControlEventTouchUpInside];
            [accessory addSubview:searchBtn];

            UIButton *expandBtn = [UIButton buttonWithType:UIButtonTypeSystem];
            expandBtn.frame = CGRectMake(38, 2, 34, 32);
            [expandBtn setImage:[UIImage systemImageNamed:self.expandedStopIndex == (NSInteger)stopIndex ? @"chevron.up" : @"chevron.down"]
                       forState:UIControlStateNormal];
            expandBtn.tintColor = UIColor.secondaryLabelColor;
            expandBtn.tag = (NSInteger)stopIndex;
            [expandBtn addTarget:self action:@selector(handleStopExpandTapped:) forControlEvents:UIControlEventTouchUpInside];
            [accessory addSubview:expandBtn];

            NSString *subtitle = stop.name.length > 0
                ? [NSString stringWithFormat:@"%@ · %@", stop.name, LSFormatCoordinate(stop.coordinate)]
                : LSFormatCoordinate(stop.coordinate);
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:[NSString stringWithFormat:@"Stop %lu", (unsigned long)stopIndex]
                                      subtitle:subtitle
                                    symbolName:[NSString stringWithFormat:@"%lu.circle.fill", (unsigned long)stopIndex]
                                     tintColor:UIColor.systemBlueColor
                                accessoryView:accessory
                                    disclosure:NO];
        }

        if (kind == LSWaypointRowStopPath) {
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Walk", @"Drive", @"Direct"]];
            seg.frame = CGRectMake(0, 0, 165, 30);
            seg.selectedSegmentIndex = (NSInteger)stop.pathType;
            seg.tag = (NSInteger)stopIndex;
            [seg addTarget:self action:@selector(handleStopPathChanged:) forControlEvents:UIControlEventValueChanged];
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Next Leg"
                                      subtitle:@"How the route arrives at this stop"
                                    symbolName:@"arrow.turn.down.right"
                                     tintColor:UIColor.systemBlueColor
                                accessoryView:seg
                                    disclosure:NO];
        }

        if (kind == LSWaypointRowStopWait) {
            NSInteger waitIndex = 0;
            if (stop.waitSeconds == 30.0) waitIndex = 1;
            else if (stop.waitSeconds == 60.0) waitIndex = 2;
            else if (stop.waitSeconds == 180.0) waitIndex = 3;
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Off", @"30s", @"1m", @"3m"]];
            seg.frame = CGRectMake(0, 0, 170, 30);
            seg.selectedSegmentIndex = waitIndex;
            seg.tag = (NSInteger)stopIndex;
            [seg addTarget:self action:@selector(handleStopWaitChanged:) forControlEvents:UIControlEventValueChanged];
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Wait Here"
                                      subtitle:@"Pause before continuing"
                                    symbolName:@"clock.fill"
                                     tintColor:UIColor.systemOrangeColor
                                accessoryView:seg
                                    disclosure:NO];
        }

        if (kind == LSWaypointRowGarageFloor) {
            UIStepper *stepper = [[UIStepper alloc] init];
            stepper.minimumValue = 1.0;
            stepper.maximumValue = 10.0;
            stepper.value = (double)MAX(1, stop.garageFloor);
            stepper.tag = (NSInteger)stopIndex;
            [stepper addTarget:self action:@selector(handleGarageFloorChanged:) forControlEvents:UIControlEventValueChanged];
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Garage Floor"
                                      subtitle:[NSString stringWithFormat:@"Floor %ld of 10", (long)stop.garageFloor]
                                    symbolName:@"building.2.fill"
                                     tintColor:UIColor.systemPurpleColor
                                accessoryView:stepper
                                    disclosure:NO];
        }

        if (kind == LSWaypointRowGarageDirection) {
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Counterclockwise", @"Clockwise"]];
            seg.frame = CGRectMake(0, 0, 190, 30);
            seg.selectedSegmentIndex = stop.counterclockwise ? 0 : 1;
            seg.tag = (NSInteger)stopIndex;
            [seg addTarget:self action:@selector(handleGarageDirectionChanged:) forControlEvents:UIControlEventValueChanged];
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Spiral Direction"
                                      subtitle:@"How the ramp winds up the garage"
                                    symbolName:@"arrow.triangle.2.circlepath"
                                     tintColor:UIColor.systemPurpleColor
                                accessoryView:seg
                                    disclosure:NO];
        }

        NSString *placeName = [self ls_placeNameForType:stop.placeType];
        NSString *placeDescription = @"No special arrival behaviour";
        switch (stop.placeType) {
            case LSStopPlaceTypeGate:
                placeDescription = [NSString stringWithFormat:@"%@ · waits at the gate before continuing", placeName];
                break;
            case LSStopPlaceTypeParkingGarage:
                placeDescription = [NSString stringWithFormat:@"%@ · slow ramp to floor %ld", placeName, (long)stop.garageFloor];
                break;
            case LSStopPlaceTypeDriveThru:
                placeDescription = [NSString stringWithFormat:@"%@ · creeps through speaker and window", placeName];
                break;
            default:
                break;
        }
        return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Place Type"
                                  subtitle:placeDescription
                                symbolName:@"building.2.fill"
                                 tintColor:UIColor.systemPurpleColor
                            accessoryView:nil
                                disclosure:YES];
    }

    if (indexPath.section == LSPlusRouteSectionControls) {
        BOOL simulating = [LSRouteSimulator shared].isSimulating;
        if (simulating) {
            if (indexPath.row == 0) {
                [self ls_updateRoutePlaybackCell];
                return self.routePlaybackCell;
            }
            return self.routeSecondaryControlsCell;
        }
        BOOL ready = (self.fetchedRoute != nil) || (self.routePlan && self.routePlan.legCoordinates.count > 0);
        if (ready && indexPath.row == 0) return self.routeStartRouteCell;
        return self.routeGetDirectionsCell;
    }

    if (indexPath.section == LSPlusRouteSectionMotionSpeed) {
        NSArray<NSNumber *> *motionRows = [self ls_motionRowKinds];
        if (indexPath.row < 0 || (NSUInteger)indexPath.row >= motionRows.count) return [[UITableViewCell alloc] init];
        NSInteger kind = motionRows[indexPath.row].integerValue;
        if (kind == 0) {
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Motion & Speed"
                                      subtitle:[NSString stringWithFormat:@"%@ · %@ · lights %@",
                                                LSFormatSpeed(plan.routeSpeedKmh, [PersistenceManager shared].unitSystem),
                                                plan.smoothMotion ? @"Smooth" : @"Steady",
                                                plan.simulateTrafficLights ? @"on" : @"off"]
                                    symbolName:@"waveform.path.ecg"
                                     tintColor:UIColor.systemPurpleColor
                                accessoryView:nil
                                    disclosure:YES];
        }
        if (kind == 1) return self.routeTransportCell;
        if (kind == 2) return self.routeCustomSpeedCell;
        if (kind == 3) {
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = plan.smoothMotion;
            toggle.tag = 102;
            [toggle addTarget:self action:@selector(handleMotionToggle:) forControlEvents:UIControlEventValueChanged];
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Smooth Motion"
                                      subtitle:@"Accelerate, brake and take corners naturally"
                                    symbolName:@"figure.walk"
                                     tintColor:UIColor.systemPurpleColor
                                accessoryView:toggle
                                    disclosure:NO];
        }
        if (kind == 4) {
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Gentle", @"Normal", @"Sporty"]];
            seg.frame = CGRectMake(0, 0, 180, 30);
            seg.selectedSegmentIndex = (NSInteger)plan.motionProfile;
            seg.tag = 103;
            [seg addTarget:self action:@selector(handleMotionProfileChanged:) forControlEvents:UIControlEventValueChanged];
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Motion Style"
                                      subtitle:@"How quickly the location speeds up and brakes"
                                    symbolName:@"waveform.path"
                                     tintColor:UIColor.systemPurpleColor
                                accessoryView:seg
                                    disclosure:NO];
        }
        if (kind == 5) {
            UISlider *slider = (UISlider *)[self.speedVariationCell viewWithTag:104];
            slider.value = (float)plan.speedVariationLevel;
            [self ls_updateSpeedVariationLabel];
            [MapPickerViewController applyGroupedCellStyleToCell:self.speedVariationCell
                                                 traitCollection:[self ls_effectiveTraitCollection]];
            return self.speedVariationCell;
        }
        if (kind == 6) {
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = plan.simulateTrafficLights;
            toggle.tag = 105;
            [toggle addTarget:self action:@selector(handleMotionToggle:) forControlEvents:UIControlEventValueChanged];
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Synthetic Traffic Lights"
                                      subtitle:plan.roadData ? @"Off when Real Roads lights are loaded"
                                                             : @"Adds red lights when Real Roads isn't used"
                                    symbolName:@"traffic.light.fill"
                                     tintColor:UIColor.systemOrangeColor
                                accessoryView:toggle
                                    disclosure:NO];
        }
        if (kind == 7) {
            NSInteger waitIndex = 0;
            if (plan.defaultDwell == 30.0) waitIndex = 1;
            else if (plan.defaultDwell == 60.0) waitIndex = 2;
            else if (plan.defaultDwell == 180.0) waitIndex = 3;
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Off", @"30s", @"1m", @"3m"]];
            seg.frame = CGRectMake(0, 0, 170, 30);
            seg.selectedSegmentIndex = waitIndex;
            seg.tag = 106;
            [seg addTarget:self action:@selector(handleMotionWaitChanged:) forControlEvents:UIControlEventValueChanged];
            return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Default Stop Wait"
                                      subtitle:@"Applied to stops unless overridden"
                                    symbolName:@"clock.fill"
                                     tintColor:UIColor.systemOrangeColor
                                accessoryView:seg
                                    disclosure:NO];
        }
        return [LSPlusUI dequeueListCellFromTableView:self.tableView title:@"Finish In…"
                                  subtitle:@"Let LSpoof+ compute the speed for a total trip time"
                                symbolName:@"timer"
                                 tintColor:UIColor.systemIndigoColor
                            accessoryView:nil
                                disclosure:YES];
    }

    if (indexPath.section == LSPlusRouteSectionTools) {
        return [self ls_routeToolsCellForRow:indexPath.row];
    }
    return [[UITableViewCell alloc] init];
}

- (void)ls_routeDidSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [self.tableView deselectRowAtIndexPath:indexPath animated:YES];
    LSRoutePlan *plan = [self ls_currentRoutePlan];

    if (indexPath.section == 0) {
        NSArray *descriptors = [self ls_waypointRowDescriptors];
        if (indexPath.row < 0 || (NSUInteger)indexPath.row >= descriptors.count) return;
        NSDictionary *descriptor = descriptors[indexPath.row];
        LSWaypointRowKind kind = (LSWaypointRowKind)[descriptor[@"kind"] integerValue];
        NSUInteger stopIndex = [descriptor[@"stop"] unsignedIntegerValue];
        if (kind == LSWaypointRowStart) {
            self.activePlacementTarget = LSActivePlacementStart;
            self.expandedStopIndex = -1;
            [self handleSearchStartTapped];
        } else if (kind == LSWaypointRowDestination) {
            self.activePlacementTarget = LSActivePlacementDestination;
            self.expandedStopIndex = -1;
            [self handleSearchDestinationTapped];
        } else if (kind == LSWaypointRowAddStop) {
            if (self.isAwaitingStopPin) {
                self.isAwaitingStopPin = NO;
                self.mapHintLabel.hidden = YES;
                [self.tableView reloadData];
            } else {
                [self ls_addStopAnimated];
            }
        } else if (kind == LSWaypointRowClearRoute) {
            [self ls_clearRouteToFresh];
        }
        else if (kind == LSWaypointRowStop) {
            self.activePlacementTarget = LSActivePlacementNone;
            self.expandedStopIndex = (self.expandedStopIndex == (NSInteger)stopIndex) ? -1 : (NSInteger)stopIndex;
            [self ls_animateStopExpansionForIndex:(NSInteger)stopIndex];
        } else if (kind == LSWaypointRowStopPlace) {
            [self ls_showStopPlaceOptionsForIndex:stopIndex];
        }
        return;
    }
    if (indexPath.section == LSPlusRouteSectionControls) {
        if ([LSRouteSimulator shared].isSimulating) return;
        BOOL ready = (self.fetchedRoute != nil) || (self.routePlan && self.routePlan.legCoordinates.count > 0);
        if (ready && indexPath.row == 0) {
            [self ls_startRoute];
        } else {
            [self handleGetRouteTapped];
        }
        return;
    }
    if (indexPath.section == LSPlusRouteSectionMotionSpeed) {
        NSArray<NSNumber *> *motionRows = [self ls_motionRowKinds];
        if (indexPath.row < 0 || (NSUInteger)indexPath.row >= motionRows.count) return;
        NSInteger kind = motionRows[indexPath.row].integerValue;
        if (kind == 0) {
            NSArray *beforeKinds = [self ls_motionRowKinds];
            self.motionExpanded = !self.motionExpanded;
            NSArray *afterKinds = [self ls_motionRowKinds];
            [LSPlusHaptics impactMedium];
            NSMutableArray *changedPaths = [NSMutableArray array];
            NSUInteger maxCount = MAX(beforeKinds.count, afterKinds.count);
            for (NSUInteger i = 1; i < maxCount; i++) {
                [changedPaths addObject:[NSIndexPath indexPathForRow:i inSection:LSPlusRouteSectionMotionSpeed]];
            }
            [self.tableView beginUpdates];
            if (afterKinds.count > beforeKinds.count) {
                [self.tableView insertRowsAtIndexPaths:changedPaths withRowAnimation:UITableViewRowAnimationAutomatic];
            } else {
                [self.tableView deleteRowsAtIndexPaths:changedPaths withRowAnimation:UITableViewRowAnimationAutomatic];
            }
            [self.tableView endUpdates];
        } else if (kind == 8) {
            [self ls_presentFinishInAlertForPlan:plan];
        }
        return;
    }
    if (indexPath.section == LSPlusRouteSectionTools) {
        [self ls_routeToolsDidSelectRow:indexPath.row];
    }
}

#pragma mark - Inline control handlers

- (void)handleStopSearchTapped:(UIButton *)sender {
    self.activePlacementTarget = 2 + sender.tag;
    self.expandedStopIndex = -1;
    [self ls_beginSearchForStopAtIndex:(NSUInteger)sender.tag];
}

- (void)ls_animateStopExpansionForIndex:(NSInteger)index {
    // Stop i sits at row i (Start is row 0); its 3 inline setting rows follow immediately.
    NSInteger stopRow = index;
    NSIndexPath *stopPath = [NSIndexPath indexPathForRow:stopRow inSection:0];
    BOOL garage = (self.routePlan && (NSUInteger)index < self.routePlan.stops.count &&
                   self.routePlan.stops[index].placeType == LSStopPlaceTypeParkingGarage);
    NSUInteger settingRows = garage ? 5 : 3;
    NSMutableArray *settingPaths = [NSMutableArray arrayWithCapacity:settingRows];
    for (NSUInteger i = 1; i <= settingRows; i++) {
        [settingPaths addObject:[NSIndexPath indexPathForRow:stopRow + i inSection:0]];
    }
    BOOL expanding = (self.expandedStopIndex == index);
    [self.tableView beginUpdates];
    if (expanding) {
        [self.tableView insertRowsAtIndexPaths:settingPaths withRowAnimation:UITableViewRowAnimationAutomatic];
    } else {
        [self.tableView deleteRowsAtIndexPaths:settingPaths withRowAnimation:UITableViewRowAnimationAutomatic];
    }
    [self.tableView endUpdates];
    [self.tableView reloadRowsAtIndexPaths:@[stopPath] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)handleStopExpandTapped:(UIButton *)sender {
    NSInteger index = sender.tag;
    self.activePlacementTarget = LSActivePlacementNone;
    self.expandedStopIndex = (self.expandedStopIndex == index) ? -1 : index;
    [self ls_animateStopExpansionForIndex:index];
}

- (void)ls_reloadCellContainingView:(UIView *)view {
    UIView *candidate = view;
    while (candidate && ![candidate isKindOfClass:[UITableViewCell class]]) {
        candidate = candidate.superview;
    }
    if ([candidate isKindOfClass:[UITableViewCell class]]) {
        NSIndexPath *path = [self.tableView indexPathForCell:(UITableViewCell *)candidate];
        if (path) {
            [self.tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
            return;
        }
    }
    [self.tableView reloadData];
}

- (void)handleStopPathChanged:(UISegmentedControl *)sender {
    NSUInteger index = (NSUInteger)sender.tag;
    if (self.routePlan && index < self.routePlan.stops.count) {
        self.routePlan.stops[index].pathType = (LSRoutePathType)sender.selectedSegmentIndex;
        [self ls_invalidateLegsAroundStop:index];
    }
}

- (void)handleStopWaitChanged:(UISegmentedControl *)sender {
    NSUInteger index = (NSUInteger)sender.tag;
    static const NSTimeInterval waits[] = {-1.0, 30.0, 60.0, 180.0};
    if (self.routePlan && index < self.routePlan.stops.count &&
        sender.selectedSegmentIndex >= 0 && sender.selectedSegmentIndex < 4) {
        self.routePlan.stops[index].waitSeconds = waits[sender.selectedSegmentIndex];
        [self ls_reloadCellContainingView:sender];
    }
}

- (void)handleGarageFloorChanged:(UIStepper *)sender {
    NSUInteger index = (NSUInteger)sender.tag;
    if (self.routePlan && index < self.routePlan.stops.count) {
        self.routePlan.stops[index].garageFloor = (NSInteger)sender.value;
        [self ls_reloadCellContainingView:sender];
    }
}

- (void)handleGarageDirectionChanged:(UISegmentedControl *)sender {
    NSUInteger index = (NSUInteger)sender.tag;
    if (self.routePlan && index < self.routePlan.stops.count) {
        self.routePlan.stops[index].counterclockwise = (sender.selectedSegmentIndex == 0);
    }
}

- (void)handleMotionToggle:(UISwitch *)sender {
    if (!self.routePlan) return;
    if (sender.tag == 102) {
        self.routePlan.smoothMotion = sender.on;
        [PersistenceManager shared].smoothMotion = sender.on;
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:LSPlusRouteSectionMotionSpeed]
                      withRowAnimation:UITableViewRowAnimationNone];
    } else if (sender.tag == 105) {
        self.routePlan.simulateTrafficLights = sender.on;
        [PersistenceManager shared].simulateTrafficLights = sender.on;
    }
}

- (void)handleMotionProfileChanged:(UISegmentedControl *)sender {
    if (self.routePlan) {
        self.routePlan.motionProfile = (LSRouteMotionProfile)sender.selectedSegmentIndex;
        [PersistenceManager shared].motionProfile = sender.selectedSegmentIndex;
    }
}

- (void)ls_updateSpeedVariationLabel {
    NSInteger level = self.routePlan ? self.routePlan.speedVariationLevel : 0;
    NSString *description = level == 0 ? @"Off — constant speed" :
                            (level <= 2 ? [NSString stringWithFormat:@"Subtle (%ld of 5)", (long)level] :
                                          [NSString stringWithFormat:@"Natural (%ld of 5)", (long)level]);
    self.speedVariationValueLabel.text = description;
}

- (void)handleMotionVariationChanged:(UISlider *)sender {
    NSInteger level = lroundf(sender.value);
    if (self.routePlan) self.routePlan.speedVariationLevel = level;
    [self ls_updateSpeedVariationLabel];
}

- (void)handleVariationSliderTapped:(UISlider *)sender {
    [LSPlusHaptics selection];
    [self handleMotionVariationChanged:sender];
}

- (void)handleMotionWaitChanged:(UISegmentedControl *)sender {
    static const NSTimeInterval waits[] = {0.0, 30.0, 60.0, 180.0};
    if (self.routePlan && sender.selectedSegmentIndex >= 0 && sender.selectedSegmentIndex < 4) {
        self.routePlan.defaultDwell = waits[sender.selectedSegmentIndex];
        [PersistenceManager shared].defaultDwell = waits[sender.selectedSegmentIndex];
    }
}

#pragma mark - Route Waypoint Search

- (void)ls_animateButtonBounce:(UIButton *)button {
    if (!button) return;
    [LSPlusMotion animateRole:LSMotionRolePressIn animations:^{
        CGFloat scale = [LSPlusMotion scaleForRole:LSMotionRolePressIn];
        button.transform = CGAffineTransformMakeScale(scale, scale);
    } completion:^(BOOL finished) {
        (void)finished;
        [LSPlusMotion pressUp:button];
    }];
}

- (void)handleSearchStartTapped {
    self.activePlacementTarget = LSActivePlacementStart;
    self.expandedStopIndex = -1;
    [self ls_animateButtonBounce:self.searchStartButton];
    if (self.isRouteWaypointSearching && self.routeSearchTarget == LSRouteWaypointTargetStart) {
        [self foldRouteWaypointSearchAnimated:YES];
    } else {
        [self unfoldRouteWaypointSearchForTarget:LSRouteWaypointTargetStart];
    }
}

- (void)handleSearchDestinationTapped {
    self.activePlacementTarget = LSActivePlacementDestination;
    self.expandedStopIndex = -1;
    [self ls_animateButtonBounce:self.searchDestButton];
    if (self.isRouteWaypointSearching && self.routeSearchTarget == LSRouteWaypointTargetDestination) {
        [self foldRouteWaypointSearchAnimated:YES];
    } else {
        [self unfoldRouteWaypointSearchForTarget:LSRouteWaypointTargetDestination];
    }
}

- (void)unfoldRouteWaypointSearchForTarget:(LSRouteWaypointTarget)target {
    self.isRouteWaypointSearching = YES;
    self.routeSearchTarget = target;

    BOOL isStart = (target == LSRouteWaypointTargetStart);
    BOOL isStop = (target == LSRouteWaypointTargetStop);
    self.searchBar.placeholder = isStart ? @"Search Start: city, address, or landmark" :
                                (isStop ? [NSString stringWithFormat:@"Search Stop %lu: city, address, or landmark",
                                           (unsigned long)self.targetStopIndex]
                                        : @"Search Destination: city, address, or landmark");
    if (isStop) {
        LSRouteStop *stop = (self.routePlan && self.targetStopIndex < self.routePlan.stops.count)
            ? self.routePlan.stops[self.targetStopIndex] : nil;
        self.searchBar.text = stop && ![stop.name isEqualToString:@"New Stop"] ? stop.name : @"";
    } else {
        self.searchBar.text = isStart ? (self.startWaypointName ?: @"") : (self.destinationWaypointName ?: @"");
    }

    [LSPlusMotion animateRole:LSMotionRoleSelection animations:^{
        self.searchStartButton.backgroundColor = isStart ? [UIColor.systemGreenColor colorWithAlphaComponent:0.32] : [UIColor.systemGreenColor colorWithAlphaComponent:0.12];
        self.searchDestButton.backgroundColor = !isStart ? [UIColor.systemRedColor colorWithAlphaComponent:0.32] : [UIColor.systemRedColor colorWithAlphaComponent:0.12];
    } completion:nil];

    if (self.tableView.contentOffset.y > 0) {
        [self.tableView setContentOffset:CGPointZero animated:YES];
    }

    self.searchBar.hidden = NO;
    self.searchBarHeightConstraint.constant = 44.0;
    self.searchBarBottomConstraint.constant = 8.0;
    self.searchBar.alpha = 0.0;
    if (!LSMotionReduceMotion()) {
        self.searchBar.transform = CGAffineTransformMakeTranslation(0, -10.0);
    }
    [self ls_updateTableHeaderLayout];

    __weak typeof(self) weakSelf = self;
    [LSPlusMotion animateRole:LSMotionRoleReveal animations:^{
        weakSelf.searchBar.alpha = 1.0;
        weakSelf.searchBar.transform = CGAffineTransformIdentity;
        [weakSelf.tableHeaderContainer layoutIfNeeded];
    } completion:^(BOOL finished) {
        (void)finished;
        if (!weakSelf.isRouteWaypointSearching || !weakSelf.view.window) return;
        [weakSelf.searchBar becomeFirstResponder];
        if (weakSelf.searchBar.text.length > 0) {
            [weakSelf updateSearchQueryFragment:weakSelf.searchBar.text];
        }
    }];
}

- (void)foldRouteWaypointSearchAnimated:(BOOL)animated {
    self.isRouteWaypointSearching = NO;
    [self.searchBar resignFirstResponder];
    [self hideSearchSuggestions];

    [LSPlusMotion animateRole:LSMotionRoleSelection animations:^{
        self.searchStartButton.backgroundColor = [UIColor.systemGreenColor colorWithAlphaComponent:0.12];
        self.searchDestButton.backgroundColor = [UIColor.systemRedColor colorWithAlphaComponent:0.12];
    } completion:nil];

    void (^completionBlock)(BOOL) = ^(BOOL finished) {
        (void)finished;
        if (!self.isRouteWaypointSearching && (self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute)) {
            self.searchBar.hidden = YES;
        }
        self.searchBar.placeholder = @"Search city, address, or landmark";
        self.searchBar.text = @"";
    };

    self.searchBarHeightConstraint.constant = 0.0;
    self.searchBarBottomConstraint.constant = 0.0;
    [self ls_updateTableHeaderLayout];

    if (animated) {
        [LSPlusMotion animateRole:LSMotionRoleDismiss animations:^{
            self.searchBar.alpha = 0.0;
            if (!LSMotionReduceMotion()) {
                self.searchBar.transform = CGAffineTransformMakeTranslation(0, -10.0);
            }
            [self.tableHeaderContainer layoutIfNeeded];
        } completion:^(BOOL finished) {
            self.searchBar.transform = CGAffineTransformIdentity;
            completionBlock(finished);
        }];
    } else {
        self.searchBar.alpha = 0.0;
        completionBlock(YES);
    }
}

- (void)applyRouteWaypointCoordinate:(CLLocationCoordinate2D)coord name:(nullable NSString *)name forTarget:(LSRouteWaypointTarget)target {
    if (!CLLocationCoordinate2DIsValid(coord)) return;

    [LSPlusHaptics impactMedium];

    self.activePlacementTarget = LSActivePlacementNone;
    if (target == LSRouteWaypointTargetStop) {
        [self ls_applyStopCoordinate:coord name:name atIndex:self.targetStopIndex];
        [self foldRouteWaypointSearchAnimated:YES];
        return;
    } else if (target == LSRouteWaypointTargetStart) {
        self.startWaypointName = name;
        if (!self.startAnnotation) {
            self.startAnnotation = [[LSStartAnnotation alloc] init];
            self.startAnnotation.title = @"Start";
            [self.mapView addAnnotation:self.startAnnotation];
        }
        self.startAnnotation.coordinate = coord;
        self.routePlacementPhase = self.destinationAnnotation ? LSRoutePlacementPhaseStart : LSRoutePlacementPhaseDestination;
        self.mapHintLabel.text = self.destinationAnnotation ? @"  Tap Get Route Directions  " : @"  Tap map for destination  ";
    } else {
        self.destinationWaypointName = name;
        if (!self.destinationAnnotation) {
            self.destinationAnnotation = [[LSDestinationAnnotation alloc] init];
            self.destinationAnnotation.title = @"Destination";
            [self.mapView addAnnotation:self.destinationAnnotation];
        }
        self.destinationAnnotation.coordinate = coord;
        self.routePlacementPhase = self.startAnnotation ? LSRoutePlacementPhaseDestination : LSRoutePlacementPhaseStart;
        self.mapHintLabel.text = self.startAnnotation ? @"  Tap Get Route Directions  " : @"  Tap map for start point  ";
    }

    self.fetchedRoute = nil;
    if (self.routePolyline) {
        [self.mapView removeOverlay:self.routePolyline];
        self.routePolyline = nil;
    }

    [self ls_updateRouteWaypointLabels];
    [self ls_updateRoutePlaybackCell];
    // Do not snapshot-animate the tableView: its header hosts a live MKMapView.
    [self.tableView reloadData];

    if (self.startAnnotation && self.destinationAnnotation &&
        CLLocationCoordinate2DIsValid(self.startAnnotation.coordinate) &&
        CLLocationCoordinate2DIsValid(self.destinationAnnotation.coordinate)) {
        self.mapHintLabel.text = @"  Tap Get Route Directions  ";
    } else {
        [self.mapView setCenterCoordinate:coord animated:YES];
    }
}

#pragma mark - LSRouteSimulatorDelegate

- (void)ls_startPlaybackRefreshTimer {
    if (self.playbackRefreshTimer.valid) return;
    __weak typeof(self) weakSelf = self;
    self.playbackRefreshTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        (void)timer;
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf || ![LSRouteSimulator shared].isSimulating) {
            [strongSelf ls_stopPlaybackRefreshTimer];
            return;
        }
        [strongSelf ls_updateRoutePlaybackCell];
    }];
}

- (void)ls_stopPlaybackRefreshTimer {
    [self.playbackRefreshTimer invalidate];
    self.playbackRefreshTimer = nil;
}

- (void)routeSimulator:(LSRouteSimulator *)simulator didUpdateCoordinate:(CLLocationCoordinate2D)coordinate heading:(CLLocationDirection)heading {
    (void)heading;
    double kmh = [LSRouteSimulator speedMetersPerSecondForMode:simulator.transportMode customSpeedKmh:simulator.customSpeedKmh] * 3.6;
    NSString *statusText = [NSString stringWithFormat:@"Simulating · %@",
                            LSFormatSpeed(kmh, [PersistenceManager shared].unitSystem)];
    if (![statusText isEqualToString:self.lastStatusLabelText]) {
        self.lastStatusLabelText = statusText;
        self.statusLabel.text = statusText;
    }
    self.statusDot.backgroundColor = UIColor.systemGreenColor;
    [self ls_startPlaybackRefreshTimer];

    self.selectedCoordinate = coordinate;
    if (!self.vehicleAnnotation) {
        self.vehicleAnnotation = [[LSSimulationVehicleAnnotation alloc] init];
        self.vehicleAnnotation.title = @"Current Position";
        [self.mapView addAnnotation:self.vehicleAnnotation];
    }
    self.vehicleAnnotation.coordinate = coordinate;
    self.pinAnnotation.coordinate = coordinate;
    self.suppressFieldSync = YES;
    NSString *latText = [NSString stringWithFormat:@"%.6f", coordinate.latitude];
    NSString *lonText = [NSString stringWithFormat:@"%.6f", coordinate.longitude];
    if (![latText isEqualToString:self.latitudeField.text]) self.latitudeField.text = latText;
    if (![lonText isEqualToString:self.longitudeField.text]) self.longitudeField.text = lonText;
    self.suppressFieldSync = NO;
}

- (void)routeSimulatorDidFinish:(LSRouteSimulator *)simulator {
    (void)simulator;
    [self ls_stopPlaybackRefreshTimer];
    [PersistenceManager shared].simulationWasActive = NO;
    if (self.vehicleAnnotation) {
        [self.mapView removeAnnotation:self.vehicleAnnotation];
        self.vehicleAnnotation = nil;
    }

    CLLocationCoordinate2D finalCoord = kCLLocationCoordinate2DInvalid;
    if (self.routePolyline && self.routePolyline.pointCount > 0) {
        [self.routePolyline getCoordinates:&finalCoord range:NSMakeRange(self.routePolyline.pointCount - 1, 1)];
    }
    if (CLLocationCoordinate2DIsValid(finalCoord)) {
        PersistenceManager *store = [PersistenceManager shared];
        if ([store setSpoofCoordinate:finalCoord enabled:YES]) {
            self.selectedCoordinate = finalCoord;
            [self syncFieldsFromCoordinate];
        } else {
            [self playRouteFailureHaptic];
            self.statusLabel.text = @"Route complete · Spoofing is off";
        }
    }

    if (self.coordinateMode == LSMapPickerCoordinateModeStatic) {
        [self ls_clearRouteAnnotationsAndOverlay];
        self.mapHintLabel.text = @"  Tap map or drag pin  ";
        if (self.pinAnnotation && self.mapConfigured && ![self.mapView.annotations containsObject:self.pinAnnotation]) {
            self.pinAnnotation.coordinate = self.selectedCoordinate;
            [self.mapView addAnnotation:self.pinAnnotation];
        }
    }

    [self refreshStatusPill];
    self.statusLabel.text = @"Route complete";
    [self ls_updateRoutePlaybackCell];
    [self.tableView reloadData];
}

#pragma mark - Map Overlay & Annotation Views

- (MKOverlayRenderer *)ls_rendererForMapOverlay:(id<MKOverlay>)overlay {
    if (overlay == self.driftCircleOverlay) {
        MKCircleRenderer *renderer = [[MKCircleRenderer alloc] initWithCircle:(MKCircle *)overlay];
        renderer.fillColor = [UIColor.systemPurpleColor colorWithAlphaComponent:0.18];
        renderer.strokeColor = [UIColor.systemPurpleColor colorWithAlphaComponent:0.65];
        renderer.lineWidth = 1.5;
        renderer.lineDashPattern = @[@4, @4];
        return renderer;
    }
    if (overlay == self.drawnPathOverlay) {
        MKPolylineRenderer *renderer = [[MKPolylineRenderer alloc] initWithPolyline:(MKPolyline *)overlay];
        renderer.strokeColor = UIColor.systemTealColor;
        renderer.lineWidth = 5.0;
        return renderer;
    }
    if (overlay == self.routePolyline) {
        MKPolylineRenderer *renderer = [[MKPolylineRenderer alloc] initWithPolyline:(MKPolyline *)overlay];
        renderer.strokeColor = UIColor.systemBlueColor;
        renderer.lineWidth = 4.0;
        return renderer;
    }
    return nil;
}

- (nullable MKAnnotationView *)ls_viewForRouteAnnotation:(id<MKAnnotation>)annotation {
    if ([annotation isKindOfClass:[LSStartAnnotation class]]) {
        static NSString * const identifier = @"LSStartPin";
        MKMarkerAnnotationView *view = (MKMarkerAnnotationView *)[self.mapView dequeueReusableAnnotationViewWithIdentifier:identifier];
        if (!view) {
            view = [[MKMarkerAnnotationView alloc] initWithAnnotation:annotation reuseIdentifier:identifier];
            view.canShowCallout = YES;
            view.draggable = YES;
            view.glyphImage = [MapPickerViewController systemImageNamedWithFallback:@"flag.fill" configuration:nil];
        } else {
            view.annotation = annotation;
        }
        view.markerTintColor = UIColor.systemGreenColor;
        return view;
    }

    if ([annotation isKindOfClass:[LSDestinationAnnotation class]]) {
        static NSString * const identifier = @"LSDestinationPin";
        MKMarkerAnnotationView *view = (MKMarkerAnnotationView *)[self.mapView dequeueReusableAnnotationViewWithIdentifier:identifier];
        if (!view) {
            view = [[MKMarkerAnnotationView alloc] initWithAnnotation:annotation reuseIdentifier:identifier];
            view.canShowCallout = YES;
            view.draggable = YES;
            view.glyphImage = [MapPickerViewController systemImageNamedWithFallback:@"flag.checkered" configuration:nil];
        } else {
            view.annotation = annotation;
        }
        view.markerTintColor = UIColor.systemRedColor;
        return view;
    }

    if ([annotation isKindOfClass:[LSRouteStopAnnotation class]]) {
        LSRouteStopAnnotation *stopAnnotation = (LSRouteStopAnnotation *)annotation;
        static NSString * const identifier = @"LSRouteStopPin";
        MKMarkerAnnotationView *view = (MKMarkerAnnotationView *)[self.mapView dequeueReusableAnnotationViewWithIdentifier:identifier];
        if (!view) {
            view = [[MKMarkerAnnotationView alloc] initWithAnnotation:annotation reuseIdentifier:identifier];
            view.canShowCallout = YES;
            view.draggable = YES;
        } else {
            view.annotation = annotation;
        }
        view.glyphText = [NSString stringWithFormat:@"%lu", (unsigned long)(stopAnnotation.stopIndex)];
        view.markerTintColor = UIColor.systemBlueColor;
        return view;
    }

    if ([annotation isKindOfClass:[LSSimulationVehicleAnnotation class]]) {
        static NSString * const identifier = @"LSSimulationVehiclePin";
        MKMarkerAnnotationView *view = (MKMarkerAnnotationView *)[self.mapView dequeueReusableAnnotationViewWithIdentifier:identifier];
        if (!view) {
            view = [[MKMarkerAnnotationView alloc] initWithAnnotation:annotation reuseIdentifier:identifier];
            view.canShowCallout = YES;
            view.draggable = NO;
            view.glyphImage = [MapPickerViewController systemImageNamedWithFallback:@"car.fill" configuration:nil];
        } else {
            view.annotation = annotation;
        }
        view.markerTintColor = UIColor.systemBlueColor;
        return view;
    }

    return nil;
}

- (void)ls_routeAnnotationDragEnded:(MKAnnotationView *)view {
    if ([view.annotation isKindOfClass:[LSRouteStopAnnotation class]]) {
        [self ls_handleStopDragEnded:(LSRouteStopAnnotation *)view.annotation];
        return;
    }
    if (view.annotation == self.startAnnotation) {
        self.startWaypointName = nil;
    }
    if (view.annotation == self.destinationAnnotation) {
        self.destinationWaypointName = nil;
    }
    if (view.annotation == self.startAnnotation || view.annotation == self.destinationAnnotation) {
        self.fetchedRoute = nil;
        if (self.routePolyline) {
            [self.mapView removeOverlay:self.routePolyline];
            self.routePolyline = nil;
        }
        [self ls_updateRouteWaypointLabels];
        [self ls_updateRoutePlaybackCell];
        [self.tableView reloadData];
    }
}

- (void)ls_refreshRouteNeumorphicStyles {
    [self ls_refreshRouteNeumorphicStylesForTraitCollection:[self ls_effectiveTraitCollection]];
}

- (void)ls_refreshRouteNeumorphicStylesForTraitCollection:(nullable UITraitCollection *)traitCollection {
    UITraitCollection *tc = traitCollection ?: [self ls_effectiveTraitCollection];
    BOOL isDark = (tc.userInterfaceStyle == UIUserInterfaceStyleDark);
    if (self.routeStartCell) [MapPickerViewController applyGroupedCellStyleToCell:self.routeStartCell traitCollection:tc];
    if (self.routeDestCell) [MapPickerViewController applyGroupedCellStyleToCell:self.routeDestCell traitCollection:tc];
    if (self.routeTransportCell) [MapPickerViewController applyGroupedCellStyleToCell:self.routeTransportCell traitCollection:tc];
    if (self.routeCustomSpeedCell) [MapPickerViewController applyGroupedCellStyleToCell:self.routeCustomSpeedCell traitCollection:tc];
    if (self.customSpeedField) [MapPickerViewController applyDebossedWellStyleToField:self.customSpeedField traitCollection:tc];

    if (self.transportModeSegment) {
        self.transportModeSegment.backgroundColor = isDark
            ? [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:0.95]
            : [UIColor colorWithRed:0.86 green:0.88 blue:0.92 alpha:0.95];
        self.transportModeSegment.selectedSegmentTintColor = isDark
            ? [UIColor colorWithRed:0.20 green:0.20 blue:0.24 alpha:1.0]
            : [UIColor colorWithWhite:1.0 alpha:0.98];
        self.transportModeSegment.layer.borderColor = [[MapPickerViewController neumorphicHighlightColor] resolvedColorWithTraitCollection:tc].CGColor;
    }
    if (self.getRouteButton) {
        self.getRouteButton.backgroundColor = [UIColor.systemBlueColor resolvedColorWithTraitCollection:tc];
        self.getRouteButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
        self.getRouteButton.layer.shadowColor = [UIColor colorWithRed:0.02 green:0.25 blue:0.65 alpha:0.45].CGColor;
        [MapPickerViewController refreshActionButton:self.getRouteButton foregroundColor:UIColor.whiteColor traitCollection:tc];
        [MapPickerViewController updateNeumorphicShadowPathForView:self.getRouteButton cornerRadius:18.0];
    }
    if (self.playRouteButton) {
        self.playRouteButton.backgroundColor = [UIColor.systemGreenColor resolvedColorWithTraitCollection:tc];
        self.playRouteButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
        self.playRouteButton.layer.shadowColor = [UIColor colorWithRed:0.0 green:0.40 blue:0.10 alpha:0.45].CGColor;
        [MapPickerViewController refreshActionButton:self.playRouteButton foregroundColor:UIColor.whiteColor traitCollection:tc];
        [MapPickerViewController updateNeumorphicShadowPathForView:self.playRouteButton cornerRadius:18.0];
    }
    if (self.pauseRouteButton) {
        [MapPickerViewController refreshNeumorphicStyleForView:self.pauseRouteButton cornerRadius:18.0 traitCollection:tc];
        [MapPickerViewController refreshActionButton:self.pauseRouteButton foregroundColor:UIColor.labelColor traitCollection:tc];
    }
    if (self.stopRouteButton) {
        UIColor *red = [UIColor.systemRedColor resolvedColorWithTraitCollection:tc];
        self.stopRouteButton.backgroundColor = [red colorWithAlphaComponent:0.14];
        self.stopRouteButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.20].CGColor;
        self.stopRouteButton.layer.shadowColor = [UIColor colorWithRed:0.65 green:0.0 blue:0.0 alpha:0.35].CGColor;
        [MapPickerViewController refreshActionButton:self.stopRouteButton foregroundColor:UIColor.systemRedColor traitCollection:tc];
        [MapPickerViewController updateNeumorphicShadowPathForView:self.stopRouteButton cornerRadius:18.0];
    }
}

@end
