// LSpoof+ v2.0.1 — Route planner model, stops, motion and Route Tools.
#import "MapPickerViewController+RouteTools.h"
#import "RouteGeometry.h"
#import "LSPlusActions.h"
#import "LSPlusUI.h"
#import "LSPlusMotion.h"
#import "LSPlusUnits.h"
#import "LSScheduleCenter.h"
#import "LSMapLinks.h"
#import "LSTrackIO.h"
#import "PersistenceManager.h"
#import "LSRouteRecorder.h"
#import "LSScheduler.h"
#import "LSBackup.h"
#import "LSPlusRoadLookup.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <math.h>

static NSString * const kLSRouteToolsCell = @"LSRouteToolsCell";

@implementation LSRouteStopAnnotation
@end

@implementation MapPickerViewController (LSRouteTools)

- (LSRoutePlan *)ls_currentRoutePlan {
    PersistenceManager *store = [PersistenceManager shared];
    CLLocationCoordinate2D start = CLLocationCoordinate2DIsValid(self.startAnnotation.coordinate)
        ? self.startAnnotation.coordinate : self.selectedCoordinate;
    CLLocationCoordinate2D dest = CLLocationCoordinate2DIsValid(self.destinationAnnotation.coordinate)
        ? self.destinationAnnotation.coordinate : start;

    LSRoutePlan *plan = self.routePlan;
    if (!plan || plan.stops.count < 2) {
        plan = [[LSRoutePlan alloc] initWithStart:start destination:dest];
        plan.name = @"Route";
        plan.routeSpeedKmh = store.routeSpeedKmh;
        plan.motionProfile = (LSRouteMotionProfile)store.motionProfile;
        plan.smoothMotion = store.smoothMotion;
        plan.defaultDwell = store.defaultDwell;
        plan.simulateTrafficLights = store.simulateTrafficLights;
        self.routePlan = plan;
    } else {
        // Sync endpoints in place so directions/snapping never wipe intermediate stops.
        CLLocationCoordinate2D oldStart = plan.stops.firstObject.coordinate;
        CLLocationCoordinate2D oldDest = plan.stops.lastObject.coordinate;
        plan.stops.firstObject.coordinate = start;
        plan.stops.lastObject.coordinate = dest;
        if (fabs(oldStart.latitude - start.latitude) > 1e-6 || fabs(oldStart.longitude - start.longitude) > 1e-6) {
            NSMutableArray *legs = [plan.legCoordinates mutableCopy] ?: [NSMutableArray array];
            if (legs.count > 0) legs[0] = @[];
            plan.legCoordinates = [legs copy];
        }
        if (fabs(oldDest.latitude - dest.latitude) > 1e-6 || fabs(oldDest.longitude - dest.longitude) > 1e-6) {
            NSMutableArray *legs = [plan.legCoordinates mutableCopy] ?: [NSMutableArray array];
            if (legs.count > 0) legs[legs.count - 1] = @[];
            plan.legCoordinates = [legs copy];
        }
    }

    NSInteger segment = self.transportModeSegment.selectedSegmentIndex;
    double speed = store.routeSpeedKmh;
    if (segment == 0) speed = 5.0;
    else if (segment == 1) speed = 15.0;
    else if (segment == 2) speed = 50.0;
    else {
        double typed = [self ls_parsedCoordinateComponentFromText:self.customSpeedField.text].doubleValue;
        if (typed > 0.0) speed = typed;
    }
    plan.routeSpeedKmh = speed > 0.0 ? speed : 50.0;
    plan.defaultDwell = store.defaultDwell;
    plan.simulateTrafficLights = store.simulateTrafficLights;
    plan.motionProfile = (LSRouteMotionProfile)store.motionProfile;
    plan.smoothMotion = store.smoothMotion;

    if (plan.legCoordinates.count == 0 && self.fetchedRoute.polyline.pointCount >= 2) {
        MKPolyline *polyline = self.fetchedRoute.polyline;
        NSUInteger count = polyline.pointCount;
        CLLocationCoordinate2D *raw = malloc(sizeof(CLLocationCoordinate2D) * count);
        if (raw) {
            [polyline getCoordinates:raw range:NSMakeRange(0, count)];
            NSMutableArray<CLLocation *> *points = [NSMutableArray arrayWithCapacity:count];
            for (NSUInteger i = 0; i < count; i++) {
                [points addObject:[[CLLocation alloc] initWithLatitude:raw[i].latitude longitude:raw[i].longitude]];
            }
            free(raw);
            plan.legCoordinates = @[[points copy]];
        }
    }
    return plan;
}

- (void)ls_startRoute {
    CLLocationCoordinate2D start = self.startAnnotation ? self.startAnnotation.coordinate : kCLLocationCoordinate2DInvalid;
    CLLocationCoordinate2D dest = self.destinationAnnotation ? self.destinationAnnotation.coordinate : kCLLocationCoordinate2DInvalid;
    if (!CLLocationCoordinate2DIsValid(start) || !CLLocationCoordinate2DIsValid(dest) ||
        (start.latitude == 0.0 && start.longitude == 0.0) ||
        (dest.latitude == 0.0 && dest.longitude == 0.0)) {
        [self showSimpleAlertWithTitle:@"Set Start and Destination" message:@"Place both pins on the map (or search for them) before starting a route."];
        return;
    }
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    if (!CLLocationCoordinate2DIsValid(plan.stops.firstObject.coordinate)) {
        [self playRouteFailureHaptic];
        return;
    }
    [self ls_syncStopAnnotations];
    [LSRouteSimulator shared].delegate = self;
    [LSPlusActions startRoutePlan:plan];
    [PersistenceManager shared].simulationWasActive = YES;
    if (!self.vehicleAnnotation) {
        self.vehicleAnnotation = [[LSSimulationVehicleAnnotation alloc] init];
        self.vehicleAnnotation.title = @"Current Position";
        [self.mapView addAnnotation:self.vehicleAnnotation];
    }
    self.vehicleAnnotation.coordinate = [LSRouteSimulator shared].currentCoordinate;
    [self playRouteSuccessHaptic];
    [self ls_updateRoutePlaybackCell];
    [self refreshStatusPill];
    [self.tableView reloadData];
}

- (void)ls_refreshRouteTools {
    self.routePlan.smoothMotion = [PersistenceManager shared].smoothMotion;
    self.routePlan.motionProfile = (LSRouteMotionProfile)[PersistenceManager shared].motionProfile;
    self.routePlan.defaultDwell = [PersistenceManager shared].defaultDwell;
    self.routePlan.simulateTrafficLights = [PersistenceManager shared].simulateTrafficLights;
}

- (NSString *)ls_routeStopsRowTitle {
    NSUInteger stops = self.routePlan ? MAX(0, (NSInteger)self.routePlan.stops.count - 2) : 0;
    return stops == 0 ? @"Add Stops" : [NSString stringWithFormat:@"%lu Stop%@", (unsigned long)stops, stops == 1 ? @"" : @"s"];
}

#pragma mark - Route Tools section

- (NSArray<NSString *> *)ls_routeToolsIdentifiers {
    [self ls_currentRoutePlan]; // Materialize once so row counts never change mid-reload.
    NSMutableArray *rows = [NSMutableArray array];
    if ([[PersistenceManager shared] lastRouteCheckpoint] && ![LSRouteSimulator shared].isSimulating) [rows addObject:@"resume"];
    if ([LSRouteSimulator shared].isSimulating) [rows addObject:@"controls"];
    [rows addObject:@"save"];
    [rows addObject:@"schedule"];
    [rows addObject:@"record"];
    [rows addObject:@"draw"];
    [rows addObject:@"import"];
    [rows addObject:@"export"];
    [rows addObject:@"background"];
    [rows addObject:@"roads"];
    if (self.routePlan.roadData) {
        [rows addObject:@"limits"];
        [rows addObject:@"lights"];
        [rows addObject:@"tunnels"];
    }
    return [rows copy];
}

- (NSInteger)ls_routeToolsRowCount {
    return [self ls_routeToolsIdentifiers].count;
}

- (UITableViewCell *)ls_routeToolsCellForRow:(NSInteger)row {
    NSArray *identifiers = [self ls_routeToolsIdentifiers];
    if (row < 0 || (NSUInteger)row >= identifiers.count) return [[UITableViewCell alloc] init];
    NSString *identifier = identifiers[row];
    PersistenceManager *store = [PersistenceManager shared];
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    LSRouteSimulator *simulator = [LSRouteSimulator shared];

    NSString *title = @"";
    NSString *subtitle = @"";
    NSString *symbol = @"";
    UIColor *tint = UIColor.systemBlueColor;
    UIView *accessory = nil;
    BOOL disclosure = YES;

    if ([identifier isEqualToString:@"resume"]) {
        NSDictionary *checkpoint = store.lastRouteCheckpoint;
        double covered = [checkpoint[@"covered"] respondsToSelector:@selector(doubleValue)] ? [checkpoint[@"covered"] doubleValue] : 0.0;
        title = @"Resume Saved Route";
        subtitle = [NSString stringWithFormat:@"From %@", LSFormatDistance(covered, store.unitSystem)];
        symbol = @"arrow.clockwise.circle.fill";
        tint = UIColor.systemIndigoColor;
    } else if ([identifier isEqualToString:@"controls"]) {
        title = [simulator isWaiting] ? (simulator.waitReason ?: @"Waiting") :
                [NSString stringWithFormat:@"%@ · %@ left",
                 LSFormatSpeed(simulator.currentSpeedMetersPerSecond * 3.6, store.unitSystem),
                 LSFormatDuration(simulator.remainingTime)];
        subtitle = self.appleExpectedTravelTime > 0.0
            ? [NSString stringWithFormat:@"Apple Maps traffic · %@ · Slower / Pause / Faster",
               LSFormatDuration(self.appleExpectedTravelTime)]
            : @"Slower · Pause · Faster · Hold here";
        symbol = @"speedometer";
        tint = UIColor.systemOrangeColor;
    } else if ([identifier isEqualToString:@"save"]) {
        title = @"Save Route";
        subtitle = [NSString stringWithFormat:@"%lu of 50 saved", (unsigned long)store.savedRouteArchives.count];
        symbol = @"bookmark.fill";
        tint = UIColor.systemYellowColor;
    } else if ([identifier isEqualToString:@"schedule"]) {
        NSArray<LSSchedule *> *schedules = [[LSScheduler shared] upcomingSchedules];
        title = schedules.count > 0
            ? [NSString stringWithFormat:@"Schedules (%lu)", (unsigned long)schedules.count]
            : @"Schedule Route";
        subtitle = schedules.count > 0 ? schedules.firstObject.summary
                                       : @"Start later, stop at a time, or repeat daily";
        symbol = @"clock.fill";
        tint = UIColor.systemBlueColor;
    } else if ([identifier isEqualToString:@"import"]) {
        title = @"Import Track or Map Link";
        subtitle = @"GPX, TCX, FIT, Apple / Google / Waze links";
        symbol = @"square.and.arrow.down.fill";
        tint = UIColor.systemTealColor;
    } else if ([identifier isEqualToString:@"export"]) {
        title = @"Export or Share Route";
        subtitle = @"GPX, TCX, FIT or a map link";
        symbol = @"square.and.arrow.up.fill";
        tint = UIColor.systemIndigoColor;
    } else if ([identifier isEqualToString:@"record"]) {
        BOOL recording = [LSRouteRecorder shared].isRecording;
        title = recording ? @"Stop Recording Real Route" : @"Record Real Route";
        subtitle = recording
            ? [NSString stringWithFormat:@"%@ · %@", LSFormatDuration([LSRouteRecorder shared].elapsed),
               LSFormatDistance([LSRouteRecorder shared].distanceMeters, store.unitSystem)]
            : @"Save where the phone really goes";
        symbol = recording ? @"stop.circle.fill" : @"dot.circle.fill";
        tint = UIColor.systemRedColor;
    } else if ([identifier isEqualToString:@"draw"]) {
        title = self.isDrawingDirectPath ? @"Finish Drawing" : @"Draw Direct Path";
        subtitle = self.isDrawingDirectPath
            ? [NSString stringWithFormat:@"%lu points · tap map to add, Undo or Done",
               (unsigned long)self.drawnPathPoints.count]
            : @"Tap points on the map to shape a direct leg";
        symbol = @"scribble.variable";
        tint = UIColor.systemTealColor;
    } else if ([identifier isEqualToString:@"roads"]) {
        LSRoadData *road = plan.roadData;
        title = road ? @"Real Roads · Refresh" : @"Look Up Real Roads";
        if (road) {
            double minLimit = INFINITY, maxLimit = 0.0;
            NSUInteger limitCount = road.limits.length / sizeof(LSRoadLimit);
            const LSRoadLimit *limits = (const LSRoadLimit *)road.limits.bytes;
            for (NSUInteger i = 0; i < limitCount; i++) {
                if (limits[i].posted && limits[i].kmh > 0.0) {
                    minLimit = fmin(minLimit, limits[i].kmh);
                    maxLimit = fmax(maxLimit, limits[i].kmh);
                }
            }
            NSString *limitText = isfinite(minLimit) && maxLimit > 0.0
                ? [NSString stringWithFormat:@"%@–%@", LSFormatSpeed(minLimit, store.unitSystem), LSFormatSpeed(maxLimit, store.unitSystem)]
                : @"no posted limits";
            subtitle = [NSString stringWithFormat:@"%lu lights · %lu signs · %lu tunnels · %@",
                        (unsigned long)[road countOfKind:LSMotionHaltLight], (unsigned long)[road countOfKind:LSMotionHaltStopSign],
                        (unsigned long)road.tunnelCount, limitText];
        } else {
            subtitle = @"OpenStreetMap limits, lights, signs and tunnels";
        }
        symbol = @"road.lanes";
        tint = UIColor.systemGreenColor;
    } else if ([identifier isEqualToString:@"limits"] ||
               [identifier isEqualToString:@"lights"] ||
               [identifier isEqualToString:@"tunnels"]) {
        UISwitch *toggle = [[UISwitch alloc] init];
        if ([identifier isEqualToString:@"limits"]) {
            toggle.on = plan.followsLimits;
            [toggle addTarget:self action:@selector(handleRoadLimitsToggle:) forControlEvents:UIControlEventValueChanged];
            title = @"Follow Speed Limits";
            subtitle = @"Drive at the posted road limits";
        } else if ([identifier isEqualToString:@"lights"]) {
            toggle.on = plan.stopsAtLights;
            [toggle addTarget:self action:@selector(handleRoadLightsToggle:) forControlEvents:UIControlEventValueChanged];
            title = @"Stops at Lights & Signs";
            subtitle = @"Pause at red lights, stop signs and gates";
        } else {
            toggle.on = plan.signalLossInTunnels;
            [toggle addTarget:self action:@selector(handleRoadTunnelsToggle:) forControlEvents:UIControlEventValueChanged];
            title = @"Signal Loss in Tunnels";
            subtitle = @"Host apps lose GPS while underground";
        }
        symbol = [identifier isEqualToString:@"limits"] ? @"speedometer" :
                 ([identifier isEqualToString:@"lights"] ? @"traffic.light.fill" : @"tunnel.fill");
        tint = UIColor.systemOrangeColor;
        accessory = toggle;
        disclosure = NO;
    } else {
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = store.keepRoutesMovingInBackground;
        [toggle addTarget:self action:@selector(handleBackgroundRoutesToggle:) forControlEvents:UIControlEventValueChanged];
        title = @"Keep Moving in Background";
        subtitle = @"Continue while iOS allows the app to run";
        symbol = @"arrow.triangle.2.circlepath";
        tint = UIColor.systemBlueColor;
        accessory = toggle;
        disclosure = NO;
    }
    return [LSPlusUI dequeueListCellFromTableView:self.tableView title:title subtitle:subtitle symbolName:symbol
                                        tintColor:tint accessoryView:accessory disclosure:disclosure];
}

- (void)ls_routeToolsDidSelectRow:(NSInteger)row {
    NSArray *identifiers = [self ls_routeToolsIdentifiers];
    if (row < 0 || (NSUInteger)row >= identifiers.count) return;
    NSString *identifier = identifiers[row];
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    if ([identifier isEqualToString:@"resume"]) {
        [LSPlusActions resumeSavedRoute];
        [self restoreSimulationUIIfNeeded];
    } else if ([identifier isEqualToString:@"controls"]) {
        [self ls_presentPlaybackControls];
    } else if ([identifier isEqualToString:@"save"]) {
        [self ls_presentSaveRouteAlertForPlan:plan];
    } else if ([identifier isEqualToString:@"schedule"]) {
        [self ls_presentScheduleRouteAlert];
    } else if ([identifier isEqualToString:@"import"]) {
        [self ls_presentImportMenu];
    } else if ([identifier isEqualToString:@"export"]) {
        [self ls_presentExportMenuForPlan:plan];
    } else if ([identifier isEqualToString:@"record"]) {
        if ([LSRouteRecorder shared].isRecording) {
            LSTrack *track = [[LSRouteRecorder shared] stopRecording];
            LSRoutePlan *recordedPlan = [LSRoutePlan planFromTrack:track];
            if (recordedPlan) {
                UIAlertController *saveAlert = [UIAlertController alertControllerWithTitle:@"Save Recording"
                                                                                   message:@"Name this real route to save and replay it."
                                                                            preferredStyle:UIAlertControllerStyleAlert];
                [saveAlert addTextFieldWithConfigurationHandler:^(UITextField *field) {
                    field.text = track.name.length > 0 ? track.name : @"Real Route";
                    field.placeholder = @"Route name";
                }];
                [saveAlert addAction:[UIAlertAction actionWithTitle:@"Save & Load" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                    (void)action;
                    recordedPlan.name = saveAlert.textFields.firstObject.text.length > 0 ? saveAlert.textFields.firstObject.text : @"Real Route";
                    NSMutableArray *archives = [[PersistenceManager shared].savedRouteArchives mutableCopy];
                    [archives insertObject:[recordedPlan archiveRepresentation] atIndex:0];
                    [PersistenceManager shared].savedRouteArchives = [archives copy];
                    self.routePlan = recordedPlan;
                    [self.tableView reloadData];
                }]];
                [saveAlert addAction:[UIAlertAction actionWithTitle:@"Discard" style:UIAlertActionStyleDestructive handler:nil]];
                [self presentViewController:saveAlert animated:YES completion:nil];
            }
        } else if (![LSRouteRecorder shared].startRecording) {
            [self showSimpleAlertWithTitle:@"Recording unavailable" message:@"Precise Location is required to record your real route."];
        }
    } else if ([identifier isEqualToString:@"draw"]) {
        if (self.isDrawingDirectPath) [self ls_finishDrawingDirectPath:YES];
        else [self ls_beginDrawingDirectPath];
    } else if ([identifier isEqualToString:@"roads"]) {
        [self ls_requestRealRoads];
    }
    [self.tableView reloadData];
}

- (void)handleBackgroundRoutesToggle:(UISwitch *)sender {
    [PersistenceManager shared].keepRoutesMovingInBackground = sender.on;
}

- (void)handleRoadLimitsToggle:(UISwitch *)sender {
    self.routePlan.followsLimits = sender.on;
    [LSPlusHaptics impactLight];
}

- (void)handleRoadLightsToggle:(UISwitch *)sender {
    self.routePlan.stopsAtLights = sender.on;
}

- (void)handleRoadTunnelsToggle:(UISwitch *)sender {
    self.routePlan.signalLossInTunnels = sender.on;
}

- (void)ls_requestRealRoads {
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    NSString *error = nil;
    LSMotionPath *path = [plan buildMotionPathWithError:&error];
    if (!path || path.totalDistance > 200000.0) {
        [self showSimpleAlertWithTitle:@"Real Roads" message:error ?: @"This route is too long for a road lookup."];
        return;
    }
    UIAlertController *consent = [UIAlertController alertControllerWithTitle:@"Look Up Real Roads?"
                                                                    message:@"Asks valhalla1.openstreetmap.de and overpass-api.de for speed limits, lights, signs and tunnels along this route. Only the route's coordinates are sent."
                                                             preferredStyle:UIAlertControllerStyleAlert];
    [consent addAction:[UIAlertAction actionWithTitle:@"Look Up" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        NSMutableData *coords = [NSMutableData dataWithCapacity:path.count * sizeof(CLLocationCoordinate2D)];
        for (CLLocation *location in path.points) {
            CLLocationCoordinate2D c = location.coordinate;
            [coords appendBytes:&c length:sizeof(c)];
        }
        __weak typeof(self) weakSelf = self;
        [[LSPlusRoadLookup shared] lookupCoordinates:[coords copy] completion:^(LSRoadData *road, NSString *lookupError) {
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (road) {
                strongSelf.routePlan.roadData = road;
                [strongSelf showSimpleAlertWithTitle:@"Real Roads Found"
                                            message:[NSString stringWithFormat:@"%lu lights · %lu signs · %lu tunnels",
                                                     (unsigned long)[road countOfKind:LSMotionHaltLight], (unsigned long)[road countOfKind:LSMotionHaltStopSign],
                                                     (unsigned long)road.tunnelCount]];
            } else {
                [strongSelf showSimpleAlertWithTitle:@"Road Lookup Failed" message:lookupError ?: @"No road data was found."];
            }
            [strongSelf.tableView reloadData];
        }];
    }]];
    [consent addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:consent animated:YES completion:nil];
}

- (void)ls_beginDrawingDirectPath {
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    if (!plan || plan.stops.count < 2) return;
    // Draw the leg arriving at the expanded stop, or the first leg if none is expanded.
    NSUInteger leg = (self.expandedStopIndex > 0 && (NSUInteger)self.expandedStopIndex < plan.stops.count)
        ? (NSUInteger)self.expandedStopIndex - 1 : 0;
    self.drawnLegIndex = leg;
    plan.stops[leg + 1].pathType = LSRoutePathTypeDirect;
    self.isDrawingDirectPath = YES;
    self.drawnPathPoints = @[];
    self.drawRawPoints = [NSMutableArray array];
    for (MKPolyline *line in self.drawnPathOverlays) [self.mapView removeOverlay:line];
    [self.drawnPathOverlays removeAllObjects];
    if (self.drawnPathOverlay) {
        [self.mapView removeOverlay:self.drawnPathOverlay];
        self.drawnPathOverlay = nil;
    }
    self.mapHintLabel.hidden = NO;
    [self ls_updateDrawToolbar];
    [self ls_announceDrawMessage:@"Drawing a direct path. Tap the map along the path, in order, then Done."];
    [LSPlusHaptics impactMedium];
    [self.tableView reloadData];
}

- (void)ls_addDrawPointAtCoordinate:(CLLocationCoordinate2D)coordinate {
    if (!self.isDrawingDirectPath || !CLLocationCoordinate2DIsValid(coordinate)) return;
    static const NSUInteger kLSMaxDrawnPoints = 500;
    if (self.drawRawPoints.count >= kLSMaxDrawnPoints) {
        [self ls_announceDrawMessage:@"That is the most points a drawn path can have"];
        [LSPlusHaptics impactLight];
        return;
    }
    if (!self.drawRawPoints) self.drawRawPoints = [NSMutableArray array];
    CLLocation *point = [[CLLocation alloc] initWithLatitude:coordinate.latitude longitude:coordinate.longitude];
    [self.drawRawPoints addObject:point];
    self.drawnPathPoints = [self.drawRawPoints copy];
    [self ls_updateDrawOverlay];
    [self ls_announceDrawMessage:[NSString stringWithFormat:@"Point %lu added", (unsigned long)self.drawRawPoints.count]];
    [LSPlusHaptics impactLight];
    [self.tableView reloadData];
}

- (void)ls_announceDrawMessage:(NSString *)message {
    if (message.length == 0) return;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
}

- (void)ls_updateDrawOverlay {
    for (MKPolyline *old in self.drawnPathOverlays) [self.mapView removeOverlay:old];
    self.drawnPathOverlays = [NSMutableArray array];
    if (self.drawnPathOverlay) {
        [self.mapView removeOverlay:self.drawnPathOverlay];
        self.drawnPathOverlay = nil;
    }
    NSArray *points = self.drawnPathPoints;
    if (points.count < 2) return;

    NSMutableArray<CLLocation *> *segment = [NSMutableArray array];
    for (id obj in points) {
        if ([obj isKindOfClass:[CLLocation class]]) [segment addObject:obj];
    }
    NSUInteger count = segment.count;
    if (count < 2) return;
    CLLocationCoordinate2D *coords = malloc(sizeof(CLLocationCoordinate2D) * count);
    if (!coords) return;
    for (NSUInteger i = 0; i < count; i++) coords[i] = segment[i].coordinate;
    MKPolyline *line = [MKPolyline polylineWithCoordinates:coords count:count];
    free(coords);
    if (line) {
        [self.mapView addOverlay:line level:MKOverlayLevelAboveRoads];
        self.drawnPathOverlays = [NSMutableArray arrayWithObject:line];
    }
}

- (void)ls_finishDrawingDirectPath:(BOOL)save {
    NSMutableArray<CLLocation *> *flatPoints = [NSMutableArray array];
    for (id obj in self.drawnPathPoints) {
        if ([obj isKindOfClass:[CLLocation class]]) [flatPoints addObject:obj];
    }
    if (save && flatPoints.count >= 2 && self.routePlan &&
        self.drawnLegIndex < self.routePlan.legCoordinates.count + 1) {
        NSMutableArray *legs = [self.routePlan.legCoordinates mutableCopy] ?: [NSMutableArray array];
        while (legs.count <= self.drawnLegIndex) [legs addObject:@[]];
        legs[self.drawnLegIndex] = [flatPoints copy];
        self.routePlan.legCoordinates = [legs copy];
        self.fetchedRoute = nil;
        if (self.routePolyline) {
            [self.mapView removeOverlay:self.routePolyline];
            self.routePolyline = nil;
        }
        [LSPlusHaptics success];
    }
    self.isDrawingDirectPath = NO;
    // Never mutate drawnPathPoints: it holds an immutable snapshot ([... copy]).
    self.drawnPathPoints = @[];
    self.drawRawPoints = [NSMutableArray array];
    for (MKPolyline *line in self.drawnPathOverlays) [self.mapView removeOverlay:line];
    [self.drawnPathOverlays removeAllObjects];
    if (self.drawnPathOverlay) {
        [self.mapView removeOverlay:self.drawnPathOverlay];
        self.drawnPathOverlay = nil;
    }
    self.mapHintLabel.hidden = YES;
    [self ls_updateDrawToolbar];
    [self.tableView reloadData];
}

- (void)ls_updateDrawToolbar {
    BOOL show = self.isDrawingDirectPath;
    self.drawUndoButton.hidden = !show;
    self.drawDoneButton.hidden = !show;
    self.drawCancelButton.hidden = !show;
    // mapTapGesture requires mapLongPressGesture to fail (0.5s), which made
    // every draw tap lag and swallowed rapid taps. Disable long-press while
    // drawing so each tap adds its point immediately.
    self.mapLongPressGesture.enabled = !show;
    if (show) self.mapHintLabel.text = @"  Tap the map along the path, in order · Undo or Done  ";
}

- (void)handleDrawUndoTapped {
    if (!self.isDrawingDirectPath || self.drawRawPoints.count == 0) return;
    [self.drawRawPoints removeLastObject];
    self.drawnPathPoints = [self.drawRawPoints copy];
    [self ls_updateDrawOverlay];
    [self ls_announceDrawMessage:[NSString stringWithFormat:@"Point %lu removed", (unsigned long)self.drawRawPoints.count]];
    [LSPlusHaptics impactLight];
    [self.tableView reloadData];
}

- (void)handleDrawDoneTapped {
    [self ls_finishDrawingDirectPath:YES];
}

- (void)handleDrawCancelTapped {
    [self ls_finishDrawingDirectPath:NO];
    [self ls_announceDrawMessage:@"Drawing canceled. The path is as it was."];
}

- (void)ls_clearRouteToFresh {
    [self ls_finishDrawingDirectPath:NO];
    LSRouteSimulator *simulator = [LSRouteSimulator shared];
    if (simulator.isSimulating) {
        [LSPlusActions stopSpoofing];
    } else {
        [simulator stopAndDiscardCheckpoint];
    }

    [[LSPlusRoadLookup shared] cancel];
    self.routePlan = nil;
    self.fetchedRoute = nil;
    self.expandedStopIndex = -1;
    self.motionExpanded = NO;
    self.isAwaitingStopPin = NO;
    self.activePlacementTarget = LSActivePlacementNone;
    self.targetStopIndex = 0;
    self.isRouteWaypointSearching = NO;
    self.startWaypointName = nil;
    self.destinationWaypointName = nil;
    self.startAnnotation.coordinate = kCLLocationCoordinate2DInvalid;
    self.destinationAnnotation.coordinate = kCLLocationCoordinate2DInvalid;

    for (id<MKAnnotation> annotation in [self.mapView.annotations copy]) {
        if ([annotation isKindOfClass:[LSRouteStopAnnotation class]] ||
            annotation == self.vehicleAnnotation) {
            [self.mapView removeAnnotation:annotation];
        }
    }
    self.vehicleAnnotation = nil;
    if (self.routePolyline) {
        [self.mapView removeOverlay:self.routePolyline];
        self.routePolyline = nil;
    }
    self.routeStartSubLabel.text = @"Tap to search or tap map";
    self.routeDestSubLabel.text = @"Tap to search or tap map";
    self.mapHintLabel.hidden = YES;
    [self foldRouteWaypointSearchAnimated:NO];
    [self.tableView reloadData];

    [LSPlusHaptics impactMedium];
}

#pragma mark - Stops (first-class map & table elements)

- (LSRoutePlan *)ls_ensureRoutePlan {
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    return plan;
}

- (void)ls_invalidateLegsAroundStop:(NSUInteger)index {
    LSRoutePlan *plan = self.routePlan;
    if (!plan) return;
    NSMutableArray *legs = [plan.legCoordinates mutableCopy] ?: [NSMutableArray array];
    NSUInteger legCount = plan.stops.count > 0 ? plan.stops.count - 1 : 0;
    while (legs.count < legCount) [legs addObject:@[]];
    if (index > 0 && index - 1 < legs.count) legs[index - 1] = @[];
    if (index < legs.count) legs[index] = @[];
    plan.legCoordinates = [legs copy];
    self.fetchedRoute = nil;
    if (self.routePolyline) {
        [self.mapView removeOverlay:self.routePolyline];
        self.routePolyline = nil;
    }
    [self ls_updateRouteWaypointLabels];
    [self ls_updateRoutePlaybackCell];
}

- (void)ls_addStopAnimated {
    LSRoutePlan *plan = [self ls_ensureRoutePlan];
    if (plan.stops.count >= 12) {
        [self showSimpleAlertWithTitle:@"Maximum stops" message:@"You can add up to 10 stops between Start and Destination."];
        return;
    }
    // Enter placement mode: wait for the user to tap the map where the stop belongs.
    // Never guess a midpoint or move the user's location on its own.
    self.isAwaitingStopPin = YES;
    self.expandedStopIndex = -1;
    NSUInteger nextStopNumber = plan.stops.count - 1;
    self.mapHintLabel.text = [NSString stringWithFormat:@"  Tap the map to place Stop %lu  ", (unsigned long)nextStopNumber];
    self.mapHintLabel.hidden = NO;
    [self.tableView reloadData];
    [LSPlusHaptics impactMedium];
}

- (void)ls_placeAwaitingStopAtCoordinate:(CLLocationCoordinate2D)coordinate {
    if (!self.isAwaitingStopPin || !CLLocationCoordinate2DIsValid(coordinate)) return;
    LSRoutePlan *plan = [self ls_ensureRoutePlan];
    if (plan.stops.count >= 12) {
        self.isAwaitingStopPin = NO;
        return;
    }
    NSUInteger insertIndex = plan.stops.count - 1;
    LSRouteStop *stop = [[LSRouteStop alloc] initWithCoordinate:coordinate name:nil];
    stop.pathType = LSRoutePathTypeDriving;
    [plan insertStop:stop atIndex:insertIndex];

    NSMutableArray *legs = [plan.legCoordinates mutableCopy] ?: [NSMutableArray array];
    while (legs.count < plan.stops.count - 2) [legs addObject:@[]];
    [legs insertObject:@[] atIndex:MIN(insertIndex - 1, legs.count)];
    plan.legCoordinates = [legs copy];

    self.isAwaitingStopPin = NO;
    self.expandedStopIndex = (NSInteger)insertIndex;
    NSIndexPath *insertPath = [NSIndexPath indexPathForRow:insertIndex inSection:0];
    [self.tableView reloadData];
    [self.tableView scrollToRowAtIndexPath:insertPath atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    [self ls_syncStopAnnotations];
    self.mapHintLabel.text = [NSString stringWithFormat:@"  Drag Stop %lu pin or tap search  ", (unsigned long)insertIndex];
    [self playBookmarkSavedHaptic];
}

- (void)ls_removeStopAtIndex:(NSUInteger)index {
    LSRoutePlan *plan = self.routePlan;
    if (!plan || index == 0 || index >= plan.stops.count) return;
    [plan removeStopAtIndex:index];
    NSMutableArray *legs = [plan.legCoordinates mutableCopy] ?: [NSMutableArray array];
    if (index > 0 && index - 1 < legs.count) [legs removeObjectAtIndex:index - 1];
    else if (legs.count > 0) [legs removeLastObject];
    plan.legCoordinates = [legs copy];
    self.expandedStopIndex = -1;
    [self.tableView reloadData];
    [self ls_syncStopAnnotations];
    [self ls_invalidateLegsAroundStop:index];
}

- (void)ls_syncStopAnnotations {
    for (id<MKAnnotation> annotation in [self.mapView.annotations copy]) {
        if ([annotation isKindOfClass:[LSRouteStopAnnotation class]]) {
            [self.mapView removeAnnotation:annotation];
        }
    }
    LSRoutePlan *plan = self.routePlan;
    if (!plan) return;
    for (NSUInteger i = 1; i + 1 < plan.stops.count; i++) {
        LSRouteStopAnnotation *annotation = [[LSRouteStopAnnotation alloc] init];
        annotation.stopIndex = i;
        annotation.coordinate = plan.stops[i].coordinate;
        annotation.title = [NSString stringWithFormat:@"Stop %lu", (unsigned long)i];
        annotation.subtitle = plan.stops[i].name.length > 0 ? plan.stops[i].name : @"Drag to adjust";
        [self.mapView addAnnotation:annotation];
    }
}

- (void)ls_updateStopAnnotation:(NSUInteger)index coordinate:(CLLocationCoordinate2D)coordinate {
    for (id<MKAnnotation> annotation in self.mapView.annotations) {
        if ([annotation isKindOfClass:[LSRouteStopAnnotation class]] &&
            ((LSRouteStopAnnotation *)annotation).stopIndex == index) {
            ((LSRouteStopAnnotation *)annotation).coordinate = coordinate;
            break;
        }
    }
}

- (void)ls_handleStopDragEnded:(LSRouteStopAnnotation *)annotation {
    NSUInteger index = annotation.stopIndex;
    LSRoutePlan *plan = self.routePlan;
    if (!plan || index == 0 || index >= plan.stops.count) return;
    plan.stops[index].coordinate = annotation.coordinate;
    [self ls_invalidateLegsAroundStop:index];
    [self.tableView reloadData];
    self.mapHintLabel.text = @"  Tap Get Route Directions  ";
}

- (void)ls_beginSearchForStopAtIndex:(NSUInteger)index {
    self.targetStopIndex = index;
    [self unfoldRouteWaypointSearchForTarget:LSRouteWaypointTargetStop];
}

- (void)ls_applyStopCoordinate:(CLLocationCoordinate2D)coordinate name:(NSString *)name atIndex:(NSUInteger)index {
    LSRoutePlan *plan = self.routePlan;
    if (!plan || index == 0 || index >= plan.stops.count || !CLLocationCoordinate2DIsValid(coordinate)) return;
    plan.stops[index].coordinate = coordinate;
    if (name.length > 0) plan.stops[index].name = name;
    [self ls_updateStopAnnotation:index coordinate:coordinate];
    [self ls_invalidateLegsAroundStop:index];
    [self.tableView reloadData];
    [self.mapView setCenterCoordinate:coordinate animated:YES];
    self.mapHintLabel.text = @"  Tap Get Route Directions  ";
}

- (void)ls_showStopPlaceOptionsForIndex:(NSUInteger)index {
    LSRoutePlan *plan = self.routePlan;
    if (!plan || index >= plan.stops.count) return;
    LSRouteStop *stop = plan.stops[index];
    [LSPlusUI presentActionMenuFrom:self
                              title:[NSString stringWithFormat:@"Place at Stop %lu", (unsigned long)index]
                            message:@"What happens when the route arrives here."
                            options:@[@"None", @"Gate", @"Parking garage", @"Drive-thru"]
                         completion:^(NSInteger choice) {
        stop.placeType = (LSStopPlaceType)choice;
        if (stop.placeType == LSStopPlaceTypeParkingGarage) {
            stop.pathType = LSRoutePathTypeDriving;
            if (stop.waitSeconds < 0) stop.waitSeconds = 45.0;
        } else if (stop.placeType == LSStopPlaceTypeDriveThru) {
            stop.pathType = LSRoutePathTypeDriving;
            if (stop.waitSeconds < 0) stop.waitSeconds = 90.0;
        } else if (stop.placeType == LSStopPlaceTypeGate && stop.waitSeconds < 0) {
            stop.waitSeconds = 60.0;
        }
        [self.tableView reloadData];
    }];
}

#pragma mark - Playback

- (void)ls_presentPlaybackControls {
    [LSPlusUI presentActionMenuFrom:self
                              title:@"Route Playback"
                            message:[NSString stringWithFormat:@"%@ left · %@",
                                     LSFormatDuration([LSRouteSimulator shared].remainingTime),
                                     LSFormatSpeed([LSRouteSimulator shared].currentSpeedMetersPerSecond * 3.6,
                                                   [PersistenceManager shared].unitSystem)]
                            options:@[@"Slower", @"Pause / Resume", @"Faster", @"Stop and Hold Here", @"Turn Off"]
                         completion:^(NSInteger index) {
        switch (index) {
            case 0: [LSPlusActions nudgeSpeed:-1]; break;
            case 1: [LSPlusActions togglePauseRoute]; break;
            case 2: [LSPlusActions nudgeSpeed:1]; break;
            case 3: [LSPlusActions holdHere]; break;
            default: [LSPlusActions stopSpoofing]; break;
        }
        [self.tableView reloadData];
    }];
}

- (void)ls_presentFinishInAlertForPlan:(LSRoutePlan *)plan {
    NSString *error = nil;
    LSMotionPath *path = [plan buildMotionPathWithError:&error];
    if (!path) {
        [self showSimpleAlertWithTitle:@"Finish in" message:error ?: @"Build a route first."];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Finish in"
                                                                   message:@"Total trip time in minutes, waits included."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.placeholder = @"Minutes";
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Apply" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        double minutes = [alert.textFields.firstObject.text doubleValue];
        if (minutes <= 0.0) return;
        double speed = [plan recommendedSpeedKmhForFinishInMinutes:minutes path:path];
        plan.routeSpeedKmh = fmax(1.0, fmin(500.0, speed));
        [PersistenceManager shared].routeSpeedKmh = plan.routeSpeedKmh;
        if ([LSRouteSimulator shared].isSimulating) [[LSRouteSimulator shared] setPlaybackSpeedKmh:plan.routeSpeedKmh];
        [self.tableView reloadData];
    }]];
    if (plan.useRecordedPace) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Replay at Recorded Pace" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            (void)action;
            plan.useRecordedPace = YES;
            plan.speedVariationLevel = 0;
            [self.tableView reloadData];
        }]];
    }
    if (self.appleExpectedTravelTime > 0.0 && path.totalDistance > 0.0) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Match Apple Maps Traffic" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            (void)action;
            double kmh = (path.totalDistance / 1000.0) / (self.appleExpectedTravelTime / 3600.0);
            plan.useRecordedPace = NO;
            plan.routeSpeedKmh = fmax(1.0, fmin(500.0, kmh));
            [PersistenceManager shared].routeSpeedKmh = plan.routeSpeedKmh;
            if ([LSRouteSimulator shared].isSimulating) [[LSRouteSimulator shared] setPlaybackSpeedKmh:plan.routeSpeedKmh];
            [self.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Import / export

- (void)ls_presentImportMenu {
    [LSPlusUI presentActionMenuFrom:self
                              title:@"Import"
                            message:@"Replay a recorded trip or paste a map link."
                            options:@[@"Open GPX / TCX / FIT file…", @"Paste map link or coordinates", @"Continue recovered recording"]
                         completion:^(NSInteger index) {
        if (index == 0) [self ls_openTrackPicker];
        else if (index == 1) [self ls_presentLinkImportAlert];
        else {
            LSTrack *track = [[LSRouteRecorder shared] recoveredTrack];
            LSRoutePlan *plan = [LSRoutePlan planFromTrack:track];
            if (plan) {
                self.routePlan = plan;
                [self.tableView reloadData];
            } else {
                [self showSimpleAlertWithTitle:@"No recovered recording" message:@"Start recording from Route Tools."];
            }
        }
    }];
}

- (void)ls_openTrackPicker {
    if (@available(iOS 14.0, *)) {
        NSArray<UTType *> *types = @[[UTType typeWithFilenameExtension:@"gpx"],
                                     [UTType typeWithFilenameExtension:@"tcx"],
                                     [UTType typeWithFilenameExtension:@"fit"]];
        NSMutableArray<UTType *> *contentTypes = [NSMutableArray array];
        for (UTType *type in types) if (type) [contentTypes addObject:type];
        UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:[contentTypes copy] asCopy:YES];
        picker.delegate = self;
        self.importKind = 0;
        [self presentViewController:picker animated:YES completion:nil];
    }
}

- (void)ls_presentLinkImportAlert {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Paste Map Link or Coordinates"
                                                                   message:@"Apple Maps, Google Maps, Waze, geo: links or decimal / DMS coordinates"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Paste link or coordinates";
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Use" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        NSString *text = alert.textFields.firstObject.text ?: @"";
        CLLocationCoordinate2D coord = kCLLocationCoordinate2DInvalid;
        NSString *name = nil;
        if (LSParseCoordinateText(text, &coord, &name) && CLLocationCoordinate2DIsValid(coord)) {
            [self applyRouteWaypointCoordinate:coord name:name forTarget:LSRouteWaypointTargetDestination];
            [self showSimpleAlertWithTitle:@"Destination set" message:@"Tap Get Route Directions, then Start Route."];
            return;
        }
        LSMapLink *link = [LSMapLinks parseString:text];
        NSArray<LSMapLinkPlace *> *places = link.places;
        if (places.count >= 2) {
            LSMapLinkPlace *first = places.firstObject;
            LSMapLinkPlace *last = places.lastObject;
            LSRoutePlan *plan = [[LSRoutePlan alloc] initWithStart:CLLocationCoordinate2DMake(first.latitude, first.longitude)
                                                       destination:CLLocationCoordinate2DMake(last.latitude, last.longitude)];
            plan.name = name.length > 0 ? name : @"Imported Route";
            for (NSUInteger i = 1; i + 1 < places.count; i++) {
                LSMapLinkPlace *place = places[i];
                [plan addStopAtCoordinate:CLLocationCoordinate2DMake(place.latitude, place.longitude) name:place.name];
            }
            if ([link.mode isEqualToString:@"walking"]) plan.routeSpeedKmh = 5.0;
            else if ([link.mode isEqualToString:@"cycling"]) plan.routeSpeedKmh = 15.0;
            else if ([link.mode isEqualToString:@"driving"]) plan.routeSpeedKmh = 50.0;
            self.routePlan = plan;
            [self.tableView reloadData];
        } else {
            [self showSimpleAlertWithTitle:@"Could not read link" message:@"Paste a place or directions link from Apple Maps, Google Maps or Waze."];
        }
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)ls_presentExportMenuForPlan:(LSRoutePlan *)plan {
    [LSPlusUI presentActionMenuFrom:self
                              title:@"Export or Share Route"
                            message:@"Export a timed track or share a map link."
                            options:@[@"GPX", @"TCX (Garmin / Strava)", @"FIT activity", @"Apple Maps link", @"Google Maps link"]
                         completion:^(NSInteger index) {
        if (index <= 2) {
            NSData *data = [plan trackDataForFormat:index];
            if (!data) {
                [self showSimpleAlertWithTitle:@"Export failed" message:@"Could not build a track from this route."];
                return;
            }
            NSString *ext = index == 0 ? @"gpx" : (index == 1 ? @"tcx" : @"fit");
            NSString *fileName = [LSTrackIO safeFileName:plan.name.length > 0 ? plan.name : @"LSpoofPlus-route" extension:ext];
            NSURL *fileURL = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:fileName];
            if ([data writeToURL:fileURL atomically:YES]) {
                UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[fileURL] applicationActivities:nil];
                activity.popoverPresentationController.sourceView = self.view;
                [self presentViewController:activity animated:YES completion:nil];
            }
        } else {
            LSMapApp app = (index == 3) ? LSMapAppApple : LSMapAppGoogle;
            NSMutableArray<LSMapLinkPlace *> *places = [NSMutableArray array];
            for (LSRouteStop *stop in plan.stops) {
                [places addObject:[LSMapLinkPlace placeWithLatitude:stop.coordinate.latitude
                                                         longitude:stop.coordinate.longitude name:stop.name]];
            }
            NSURL *url = [LSMapLinks URLForApp:app places:places mode:@"driving" legacyApple:NO];
            if (url) {
                UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
                activity.popoverPresentationController.sourceView = self.view;
                [self presentViewController:activity animated:YES completion:nil];
            }
        }
    }];
}

#pragma mark - Save & schedule

- (void)ls_presentSaveRouteAlertForPlan:(LSRoutePlan *)plan {
    if ([PersistenceManager shared].savedRouteArchives.count >= 50) {
        [self showSimpleAlertWithTitle:@"Saved routes full" message:@"You can keep up to 50 routes. Delete one before saving another."];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Save Route"
                                                                   message:@"Saved routes appear in the Saved tab and replay offline."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = plan.name.length > 0 ? plan.name : @"Route";
        field.placeholder = @"Route name";
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        NSString *name = alert.textFields.firstObject.text;
        if (name.length == 0) return;
        plan.name = name;
        NSMutableArray *archives = [[PersistenceManager shared].savedRouteArchives mutableCopy];
        [archives insertObject:[plan archiveRepresentation] atIndex:0];
        [PersistenceManager shared].savedRouteArchives = [archives copy];
        [self playBookmarkSavedHaptic];
        [self.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)ls_presentScheduleRouteAlert {
    LSRoutePlan *plan = [self ls_currentRoutePlan];
    NSString *planName = plan.name.length > 0 ? plan.name : @"Route";
    NSString *planSummary = [NSString stringWithFormat:@"%@ · %lu stops", planName,
                             (unsigned long)plan.stops.count];
    LSScheduleCenterViewController *center = [[LSScheduleCenterViewController alloc]
        initWithDefaultKind:LSScheduleKindRoute
                       name:planName
                 coordinate:kCLLocationCoordinate2DInvalid
               routeArchive:[plan archiveRepresentation]
             targetSummary:planSummary];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:center];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent,
                                                    UISheetPresentationControllerDetent.mediumDetent];
        nav.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
        nav.sheetPresentationController.prefersGrabberVisible = YES;
        nav.sheetPresentationController.preferredCornerRadius = 20.0;
    }
    // Presented sheets do not inherit the picker's overrideUserInterfaceStyle,
    // so pass the dylib's resolved Light/Dark appearance explicitly.
    nav.overrideUserInterfaceStyle = [self ls_effectiveTraitCollection].userInterfaceStyle;
    [self presentViewController:nav animated:YES completion:nil];
}

@end
