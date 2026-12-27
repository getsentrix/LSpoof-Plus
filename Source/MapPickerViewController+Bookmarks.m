// LSpoof+ v2.0.1 — Saved tab: bookmarks, saved routes, recents and backup.
#import "MapPickerViewController+Private.h"
#import "LocationSpoofer.h"
#import "BookmarksManager.h"
#import "PersistenceManager.h"
#import "LSPlusActions.h"
#import "LSPlusUI.h"
#import "LSPlusMotion.h"
#import "LSPlusUnits.h"
#import "LSRoutePlan.h"
#import "LSBackup.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString * const kLSBookmarksCell = @"LSBookmarksCell";

typedef NS_ENUM(NSInteger, LSBookmarksSection) {
    LSBookmarksSectionSaved = 0,
    LSBookmarksSectionSavedRoutes = 1,
    LSBookmarksSectionRecents = 2,
    LSBookmarksSectionBackup = 3
};

@implementation MapPickerViewController (LSBookmarksUI)

- (void)buildBookmarksPanel {
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:kLSBookmarksCell];
}

- (void)updatePanelTabVisibility {
    // Leaving the Route tab clears route mode so Route-only footers/state never
    // leak into the Saved or Location tabs.
    if (self.panelTab != LSMapPickerPanelTabRoute) {
        self.coordinateMode = LSMapPickerCoordinateModeStatic;
        self.isAwaitingStopPin = NO;
        [self ls_finishDrawingDirectPath:NO];
    }
    BOOL isSaved = (self.panelTab == LSMapPickerPanelTabSaved);
    BOOL isRoute = (self.panelTab == LSMapPickerPanelTabRoute || self.coordinateMode == LSMapPickerCoordinateModeRoute);
    BOOL isLocation = !isSaved && !isRoute;

    if (isRoute) {
        self.isRouteWaypointSearching = NO;
        self.searchStartButton.backgroundColor = [UIColor.systemGreenColor colorWithAlphaComponent:0.12];
        self.searchDestButton.backgroundColor = [UIColor.systemRedColor colorWithAlphaComponent:0.12];
    } else if (isLocation) {
        self.isRouteWaypointSearching = NO;
        self.searchBar.placeholder = @"Search city, address, or landmark";
    }

    self.mapContainer.hidden = NO;
    if (isLocation) {
        self.searchBar.hidden = NO;
    }

    // Coordinated page transition: the map and search bar spring to their new
    // heights while incoming rows fade in. No tableView.transform (scaling a
    // live MKMapView re-rasterizes tiles and produces visible jank).
    CGFloat targetSearchHeight = isLocation ? 44.0 : 0.0;
    CGFloat targetSearchBottom = isLocation ? 8.0 : 0.0;
    CGFloat targetMapHeight = isLocation ? 246.0 : 220.0;
    self.searchBarHeightConstraint.constant = targetSearchHeight;
    self.searchBarBottomConstraint.constant = targetSearchBottom;
    [self.tableView setContentOffset:CGPointZero animated:NO];
    [self updateCoordinateModeVisibility]; // single reloadData + status refresh
    [self ls_updateTableHeaderLayout];

    self.tableView.alpha = LSMotionReduceMotion() ? 1.0 : 0.55;
    [LSPlusMotion animateRole:LSMotionRolePanel animations:^{
        self.mapHeightConstraint.constant = targetMapHeight;
        self.searchBar.alpha = isLocation ? 1.0 : 0.0;
        self.tableView.alpha = 1.0;
        [self.tableHeaderContainer layoutIfNeeded];
    } completion:^(BOOL finished) {
        (void)finished;
        self.searchBar.hidden = !isLocation;
        [self ls_updateTableHeaderLayout];
    }];
}

- (void)handlePanelTabChanged:(UISegmentedControl *)sender {
    [LSPlusHaptics selection];
    switch (sender.selectedSegmentIndex) {
        case 0:
            self.panelTab = LSMapPickerPanelTabLocation;
            self.coordinateMode = LSMapPickerCoordinateModeStatic;
            break;
        case 1:
            self.panelTab = LSMapPickerPanelTabRoute;
            self.coordinateMode = LSMapPickerCoordinateModeRoute;
            break;
        case 2:
        default:
            self.panelTab = LSMapPickerPanelTabSaved;
            break;
    }
    [self updatePanelTabVisibility];
}

- (void)handleCoordinateModeChanged:(UISegmentedControl *)sender {
    [LSPlusHaptics selection];
    self.coordinateMode = (LSMapPickerCoordinateMode)sender.selectedSegmentIndex;
    [self updateCoordinateModeVisibility];
}

- (void)handleBookmarkSaveTapped {
    [self presentSaveBookmarkAlertWithSuggestedName:nil coordinate:self.selectedCoordinate];
}

- (void)ls_presentBookmarkFilterAlert {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Filter Bookmarks"
                                                                   message:@"Leave empty to show all."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = self.bookmarkFilter;
        field.placeholder = @"Name contains…";
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Filter" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        NSString *text = alert.textFields.firstObject.text;
        self.bookmarkFilter = text.length > 0 ? text : nil;
        [self.tableView reloadData];
    }]];
    if (self.bookmarkFilter.length > 0) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Clear Filter" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            (void)action;
            self.bookmarkFilter = nil;
            [self.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView leadingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    if (indexPath.section != LSBookmarksSectionSaved || !self.bookmarksEditMode) return nil;
    UIContextualAction *apply = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                        title:@"Apply"
                                                                      handler:^(UIContextualAction *action, UIView *sourceView, void (^completion)(BOOL)) {
        (void)action; (void)sourceView;
        [self ls_applyBookmarkFromButton:nil atIndex:indexPath.row];
        completion(YES);
    }];
    apply.backgroundColor = UIColor.systemBlueColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[apply]];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    if (indexPath.section != LSBookmarksSectionSaved && indexPath.section != LSBookmarksSectionSavedRoutes) return nil;
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                         title:@"Delete"
                                                                       handler:^(UIContextualAction *action, UIView *sourceView, void (^completion)(BOOL)) {
        (void)action; (void)sourceView;
        [self ls_bookmarksCommitDeleteAtIndexPath:indexPath];
        completion(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[delete]];
}

- (void)presentSaveBookmarkAlertWithSuggestedName:(nullable NSString *)name coordinate:(CLLocationCoordinate2D)coordinate {
    NSString *suggested = name.length > 0 ? name : @"Location";

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Save Bookmark"
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.text = suggested;
        textField.placeholder = @"Name";
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.keyboardType = UIKeyboardTypeNumberPad;
        textField.placeholder = @"Wander radius in m (optional)";
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSString *entered = alert.textFields.firstObject.text;
        NSString *finalName = entered.length > 0 ? entered : suggested;
        double radius = alert.textFields.count > 1 ? [alert.textFields[1].text doubleValue] : 0.0;
        [[BookmarksManager shared] addBookmarkWithName:finalName coordinate:coordinate];
        if (radius > 0.0) {
            NSArray<LSBookmark *> *all = [BookmarksManager shared].allBookmarks;
            for (LSBookmark *bm in all) {
                if ([bm.name isEqualToString:finalName] && fabs(bm.coordinate.latitude - coordinate.latitude) < 1e-9 &&
                    fabs(bm.coordinate.longitude - coordinate.longitude) < 1e-9) {
                    [[BookmarksManager shared] updateBookmarkAtIndex:[all indexOfObject:bm]
                                                                name:finalName coordinate:coordinate
                                                 wanderRadiusOverride:radius];
                    break;
                }
            }
        }
        [[PersistenceManager shared] recordRecentCoordinate:coordinate name:finalName];
        [strongSelf playBookmarkSavedHaptic];
        [strongSelf.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Data source

- (NSArray<LSBookmark *> *)ls_filteredBookmarks {
    NSArray<LSBookmark *> *all = [BookmarksManager shared].allBookmarks;
    if (self.bookmarkFilter.length == 0) return all;
    NSString *query = self.bookmarkFilter.lowercaseString;
    NSMutableArray *result = [NSMutableArray array];
    for (LSBookmark *bookmark in all) {
        if ([bookmark.name.lowercaseString containsString:query]) [result addObject:bookmark];
    }
    return [result copy];
}

- (NSInteger)ls_bookmarksNumberOfSections {
    return 4;
}

- (NSInteger)ls_bookmarksNumberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case LSBookmarksSectionSaved:
            return (NSInteger)[self ls_filteredBookmarks].count;
        case LSBookmarksSectionSavedRoutes:
            return (NSInteger)[PersistenceManager shared].savedRouteArchives.count;
        case LSBookmarksSectionRecents:
            return (NSInteger)[PersistenceManager shared].recentLocations.count;
        case LSBookmarksSectionBackup:
            return 2;
        default:
            return 0;
    }
}

- (nullable NSString *)ls_bookmarksTitleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case LSBookmarksSectionSaved: return @"Saved Bookmarks";
        case LSBookmarksSectionSavedRoutes: return @"Saved Routes";
        case LSBookmarksSectionRecents: return @"Recent Locations";
        case LSBookmarksSectionBackup: return @"Backup";
        default: return nil;
    }
}

- (nullable UIView *)ls_bookmarksHeaderForSection:(NSInteger)section {
    if (section != LSBookmarksSectionSaved) {
        return nil;
    }
    NSString *cacheKey = [NSString stringWithFormat:@"%@-%d", self.bookmarkFilter ?: @"",
                          self.bookmarksEditMode];
    if (![cacheKey isEqualToString:self.bookmarkHeaderCacheKey]) {
        self.bookmarkHeaderCacheKey = cacheKey;
        [self.bookmarkHeaderCache removeAllObjects];
    }
    UIView *cached = self.bookmarkHeaderCache[@(section)];
    if (cached) return cached;

    UIView *header = [[UIView alloc] init];
    header.backgroundColor = UIColor.clearColor;

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"Saved Bookmarks";
    title.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    title.textColor = UIColor.secondaryLabelColor;
    [header addSubview:title];

    UIButton *searchButton = [UIButton buttonWithType:UIButtonTypeSystem];
    searchButton.translatesAutoresizingMaskIntoConstraints = NO;
    [searchButton setImage:[UIImage systemImageNamed:self.bookmarkFilter.length > 0 ? @"magnifyingglass.circle.fill" : @"magnifyingglass"]
                  forState:UIControlStateNormal];
    searchButton.tintColor = self.bookmarkFilter.length > 0 ? UIColor.systemBlueColor : UIColor.secondaryLabelColor;
    [searchButton addTarget:self action:@selector(ls_presentBookmarkFilterAlert) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:searchButton];

    UIButton *editButton = [UIButton buttonWithType:UIButtonTypeSystem];
    editButton.translatesAutoresizingMaskIntoConstraints = NO;
    [editButton setTitle:self.bookmarksEditMode ? @"Done" : @"Edit" forState:UIControlStateNormal];
    editButton.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    [editButton addTarget:self action:@selector(ls_toggleBookmarksEditMode) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:editButton];

    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20.0],
        [title.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [searchButton.trailingAnchor constraintEqualToAnchor:editButton.leadingAnchor constant:-8.0],
        [searchButton.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [searchButton.widthAnchor constraintGreaterThanOrEqualToConstant:44.0],
        [searchButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0],
        [editButton.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20.0],
        [editButton.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [header.heightAnchor constraintEqualToConstant:32.0]
    ]];
    self.bookmarkHeaderCache[@(section)] = header;
    return header;
}

- (void)ls_configureSavedCell:(UITableViewCell *)cell
                        title:(NSString *)title
                     subtitle:(nullable NSString *)subtitle
                   symbolName:(NSString *)symbolName
                    tintColor:(UIColor *)tintColor
                  accessoryView:(nullable UIView *)accessoryView {
    [LSPlusUI configureListCell:cell title:title subtitle:subtitle symbolName:symbolName
                      tintColor:tintColor accessoryView:accessoryView disclosure:(accessoryView == nil)];
}

- (UITableViewCell *)ls_bookmarksCellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:kLSBookmarksCell];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:kLSBookmarksCell];
    }
    switch (indexPath.section) {
        case LSBookmarksSectionSaved: {
            NSArray<LSBookmark *> *bookmarks = [self ls_filteredBookmarks];
            LSBookmark *bookmark = indexPath.row < (NSInteger)bookmarks.count ? bookmarks[indexPath.row] : nil;
            UIButton *applyBtn = [UIButton buttonWithType:UIButtonTypeCustom];
            applyBtn.frame = CGRectMake(0, 0, 72, 32);
            [MapPickerViewController configureActionButton:applyBtn
                                                     title:@"Select"
                                                symbolName:nil
                                                symbolSize:0.0
                                                      font:[UIFont systemFontOfSize:13.0 weight:UIFontWeightBold]
                                           foregroundColor:UIColor.whiteColor];
            [MapPickerViewController makeButtonTactileNeumorphic:applyBtn
                                                      baseColor:UIColor.systemBlueColor
                                                 highlightColor:[UIColor colorWithWhite:1.0 alpha:0.35]
                                                    shadowColor:[UIColor colorWithRed:0.02 green:0.25 blue:0.65 alpha:0.45]
                                                   cornerRadius:18.0];
            [applyBtn addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
            [applyBtn addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
            [applyBtn addTarget:self action:@selector(ls_applyBookmarkFromButton:) forControlEvents:UIControlEventTouchUpInside];
            NSString *sub = bookmark ? LSFormatCoordinate(bookmark.coordinate) : nil;
            if (bookmark && bookmark.wanderRadiusOverride > 0.0) {
                sub = [NSString stringWithFormat:@"%@ · %@ radius", sub,
                       LSFormatDistance(bookmark.wanderRadiusOverride, [PersistenceManager shared].unitSystem)];
            }
            [self ls_configureSavedCell:cell
                                  title:bookmark.name ?: @"Location"
                               subtitle:sub
                             symbolName:@"bookmark.fill"
                              tintColor:UIColor.systemYellowColor
                          accessoryView:applyBtn];
            break;
        }
        case LSBookmarksSectionSavedRoutes: {
            NSArray<NSDictionary *> *routes = [PersistenceManager shared].savedRouteArchives;
            NSDictionary *archive = indexPath.row < (NSInteger)routes.count ? routes[indexPath.row] : nil;
            NSArray *stops = [archive[@"stops"] isKindOfClass:[NSArray class]] ? archive[@"stops"] : @[];
            NSString *subtitle = [NSString stringWithFormat:@"%ld stop(s) · tap to open in Route", (long)MAX(0, (NSInteger)stops.count - 2)];
            [self ls_configureSavedCell:cell
                                  title:[archive[@"name"] isKindOfClass:[NSString class]] ? archive[@"name"] : @"Route"
                               subtitle:subtitle
                             symbolName:@"map.fill"
                              tintColor:UIColor.systemGreenColor
                          accessoryView:nil];
            break;
        }
        case LSBookmarksSectionRecents: {
            NSArray<NSDictionary *> *recents = [PersistenceManager shared].recentLocations;
            NSDictionary *entry = indexPath.row < (NSInteger)recents.count ? recents[indexPath.row] : nil;
            CLLocationCoordinate2D coordinate = CLLocationCoordinate2DMake([entry[@"LSRecentLat"] doubleValue],
                                                                           [entry[@"LSRecentLon"] doubleValue]);
            NSString *title = entry[@"LSRecentName"];
            if (title.length == 0 || [title isEqualToString:@"Location"] || [title isEqualToString:@"Resolving address..."]) {
                NSString *geocodeKey = [NSString stringWithFormat:@"%.5f,%.5f", coordinate.latitude, coordinate.longitude];
                if (![self.pendingRecentGeocodeKeys containsObject:geocodeKey]) {
                    [self.pendingRecentGeocodeKeys addObject:geocodeKey];
                    CLLocation *loc = [[CLLocation alloc] initWithLatitude:coordinate.latitude longitude:coordinate.longitude];
                    CLGeocoder *geocoder = [[CLGeocoder alloc] init];
                    __weak typeof(self) weakSelf = self;
                    [geocoder reverseGeocodeLocation:loc completionHandler:^(NSArray<CLPlacemark *> *placemarks, NSError *error) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            [weakSelf.pendingRecentGeocodeKeys removeObject:geocodeKey];
                        });
                        if (!error && placemarks.count > 0) {
                            CLPlacemark *pm = placemarks.firstObject;
                            NSString *resolved = pm.areasOfInterest.firstObject;
                            if (resolved.length == 0 && pm.thoroughfare.length > 0) {
                                resolved = pm.locality ? [NSString stringWithFormat:@"%@, %@", pm.thoroughfare, pm.locality] : pm.thoroughfare;
                            }
                            if (resolved.length == 0) resolved = pm.name;
                            if (resolved.length > 0) {
                                [[PersistenceManager shared] updateRecentCoordinateName:resolved forCoordinate:coordinate];
                                dispatch_async(dispatch_get_main_queue(), ^{
                                    [weakSelf.tableView reloadData];
                                });
                            }
                        }
                    }];
                }
                title = @"Pinned Location";
            }
            [self ls_configureSavedCell:cell title:title subtitle:LSFormatCoordinate(coordinate)
                             symbolName:@"clock.fill" tintColor:UIColor.systemBlueColor accessoryView:nil];
            break;
        }
        case LSBookmarksSectionBackup: {
            NSArray *titles = @[@"Export Backup", @"Restore Backup"];
            NSArray *subs = @[@"Save places, routes and settings to a file",
                              @"Restore from a file or the clipboard"];
            NSArray *symbols = @[@"square.and.arrow.up.fill", @"square.and.arrow.down.fill"];
            [self ls_configureSavedCell:cell title:titles[indexPath.row] subtitle:subs[indexPath.row]
                             symbolName:symbols[indexPath.row]
                              tintColor:indexPath.row == 0 ? UIColor.systemGreenColor : UIColor.systemIndigoColor
                          accessoryView:nil];
            break;
        }
        default: break;
    }
    return cell;
}

- (void)ls_bookmarksDidSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.tableView.isEditing) return;

    switch (indexPath.section) {
        case LSBookmarksSectionBackup: {
            if (indexPath.row == 0) [self ls_exportBackup];
            else [self ls_presentBackupMenu];
            return;
        }
        case LSBookmarksSectionSavedRoutes: {
            NSArray<NSDictionary *> *routes = [PersistenceManager shared].savedRouteArchives;
            if (indexPath.row >= (NSInteger)routes.count) return;
            LSRoutePlan *plan = [LSRoutePlan planFromArchive:routes[indexPath.row]];
            if (!plan || plan.stops.count < 2) return;
            self.routePlan = plan;
            self.startAnnotation.coordinate = plan.stops.firstObject.coordinate;
            self.destinationAnnotation.coordinate = plan.stops.lastObject.coordinate;
            [self ls_syncStopAnnotations];
            [self movePinToCoordinate:plan.stops.firstObject.coordinate animated:YES];
            self.panelTab = LSMapPickerPanelTabRoute;
            self.coordinateMode = LSMapPickerCoordinateModeRoute;
            self.panelTabSegment.selectedSegmentIndex = 1;
            [self updatePanelTabVisibility];
            [self.tableView reloadData];
            return;
        }
        default: break;
    }

    CLLocationCoordinate2D coordinate = kCLLocationCoordinate2DInvalid;
    if (indexPath.section == LSBookmarksSectionRecents) {
        NSArray<NSDictionary *> *recents = [PersistenceManager shared].recentLocations;
        if (indexPath.row < (NSInteger)recents.count) {
            NSDictionary *entry = recents[indexPath.row];
            coordinate = CLLocationCoordinate2DMake([entry[@"LSRecentLat"] doubleValue], [entry[@"LSRecentLon"] doubleValue]);
        }
    } else if (indexPath.section == LSBookmarksSectionSaved) {
        NSArray<LSBookmark *> *bookmarks = [self ls_filteredBookmarks];
        if (indexPath.row < (NSInteger)bookmarks.count) coordinate = bookmarks[indexPath.row].coordinate;
    }
    if (!CLLocationCoordinate2DIsValid(coordinate)) return;

    [self movePinToCoordinate:coordinate animated:YES];
    self.heroStatusSwitch.on = YES;
    self.heroStatusDot.backgroundColor = UIColor.systemGreenColor;
    self.heroStatusTitleLabel.text = @"Spoofing Scheduled";
    self.heroStatusSubtitleLabel.text = @"Tap 'Save Settings' below to activate spoofing";
    self.panelTab = LSMapPickerPanelTabLocation;
    self.coordinateMode = LSMapPickerCoordinateModeStatic;
    self.panelTabSegment.selectedSegmentIndex = 0;
    [self updatePanelTabVisibility];
    [self playBookmarkSavedHaptic];
}

- (BOOL)ls_bookmarksCanEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == LSBookmarksSectionSaved) return YES;
    if (indexPath.section == LSBookmarksSectionSavedRoutes) {
        return indexPath.row < (NSInteger)[PersistenceManager shared].savedRouteArchives.count;
    }
    return NO;
}

- (void)ls_bookmarksCommitDeleteAtIndexPath:(NSIndexPath *)indexPath {
    NSString *name = @"this item";
    if (indexPath.section == LSBookmarksSectionSavedRoutes) {
        NSArray *routes = [PersistenceManager shared].savedRouteArchives;
        if (indexPath.row >= (NSInteger)routes.count) return;
        name = [routes[indexPath.row][@"name"] isKindOfClass:[NSString class]] ? routes[indexPath.row][@"name"] : @"this route";
    } else {
        NSArray<LSBookmark *> *bookmarks = [self ls_filteredBookmarks];
        if (indexPath.row >= (NSInteger)bookmarks.count) return;
        name = bookmarks[indexPath.row].name;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Delete"
                                                                   message:[NSString stringWithFormat:@"Delete \"%@\"?", name]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *action) {
        [weakSelf.tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (indexPath.section == LSBookmarksSectionSavedRoutes) {
            NSMutableArray *routes = [[PersistenceManager shared].savedRouteArchives mutableCopy];
            if ((NSUInteger)indexPath.row < routes.count) {
                [routes removeObjectAtIndex:(NSUInteger)indexPath.row];
                [PersistenceManager shared].savedRouteArchives = [routes copy];
            }
        } else {
            [[BookmarksManager shared] removeBookmarkAtIndex:(NSUInteger)indexPath.row];
        }
        [strongSelf.tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationFade];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (BOOL)ls_bookmarksCanMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == LSBookmarksSectionSaved && self.bookmarksEditMode;
}

- (void)ls_bookmarksMoveFromIndexPath:(NSIndexPath *)source toIndexPath:(NSIndexPath *)destination {
    if (source.section == LSBookmarksSectionSaved && destination.section == LSBookmarksSectionSaved) {
        [[BookmarksManager shared] moveBookmarkFromIndex:(NSUInteger)source.row toIndex:(NSUInteger)destination.row];
    }
}

- (void)ls_toggleBookmarksEditMode {
    self.bookmarksEditMode = !self.bookmarksEditMode;
    [self.tableView setEditing:self.bookmarksEditMode animated:YES];

    UIView *header = [self.tableView headerViewForSection:LSBookmarksSectionSaved];
    for (UIView *sub in header.subviews) {
        if ([sub isKindOfClass:[UIButton class]]) {
            [(UIButton *)sub setTitle:(self.bookmarksEditMode ? @"Done" : @"Edit") forState:UIControlStateNormal];
        }
    }
}

- (void)ls_applyBookmarkFromButton:(UIButton *)sender {
    if (!sender) return;
    CGPoint buttonPosition = [sender convertPoint:CGPointZero toView:self.tableView];
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:buttonPosition];
    if (!indexPath || indexPath.section != LSBookmarksSectionSaved) return;
    [self ls_applyBookmarkFromButton:sender atIndex:indexPath.row];
}

- (void)ls_applyBookmarkFromButton:(nullable UIButton *)sender atIndex:(NSUInteger)index {
    (void)sender;
    NSArray<LSBookmark *> *bookmarks = [self ls_filteredBookmarks];
    if (index >= bookmarks.count) return;
    LSBookmark *bookmark = bookmarks[index];
    if (!CLLocationCoordinate2DIsValid(bookmark.coordinate)) return;

    [self movePinToCoordinate:bookmark.coordinate animated:YES];
    self.heroStatusSwitch.on = YES;
    self.heroStatusDot.backgroundColor = UIColor.systemGreenColor;
    self.heroStatusTitleLabel.text = @"Spoofing Scheduled";
    self.heroStatusSubtitleLabel.text = @"Tap 'Save Settings' below to activate spoofing";
    self.panelTab = LSMapPickerPanelTabLocation;
    self.coordinateMode = LSMapPickerCoordinateModeStatic;
    self.panelTabSegment.selectedSegmentIndex = 0;
    [self updatePanelTabVisibility];
    [self playBookmarkSavedHaptic];
}

- (void)ls_presentStaticMapActionSheetAtCoordinate:(CLLocationCoordinate2D)coordinate {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Place Pin Here" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        [weakSelf movePinToCoordinate:coordinate animated:YES];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Save as Bookmark" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        [weakSelf presentSaveBookmarkAlertWithSuggestedName:nil coordinate:coordinate];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

#pragma mark - Backup

- (void)ls_exportBackup {
    NSData *data = [LSBackup exportData];
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:[LSBackup suggestedFileName]];
    if (![data writeToURL:url atomically:YES]) return;
    UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    activity.popoverPresentationController.sourceView = self.view;
    [self presentViewController:activity animated:YES completion:nil];
}

- (void)ls_presentBackupMenu {
    [LSPlusUI presentActionMenuFrom:self title:@"Restore Backup"
                            message:@"Choose where to restore your saved data from."
                            options:@[@"Restore from file", @"Restore from clipboard", @"Copy backup to clipboard"]
                         completion:^(NSInteger index) {
        if (index == 0) {
            if (@available(iOS 14.0, *)) {
                UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
                    initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
                picker.delegate = self;
                self.importKind = 1;
                [self presentViewController:picker animated:YES completion:nil];
            }
        } else if (index == 1) {
            NSString *text = [UIPasteboard generalPasteboard].string;
            if (![LSBackup textLooksLikeBackup:text]) {
                [self showSimpleAlertWithTitle:@"No backup found" message:@"Copy an LSpoof+ backup JSON to the clipboard first."];
                return;
            }
            [self ls_confirmBackupRestore:[text dataUsingEncoding:NSUTF8StringEncoding]];
        } else {
            [UIPasteboard generalPasteboard].string = [[NSString alloc] initWithData:[LSBackup exportData] encoding:NSUTF8StringEncoding];
        }
    }];
}

- (void)ls_confirmBackupRestore:(NSData *)data {
    NSString *error = nil;
    LSBackupSummary *summary = [LSBackup inspectData:data error:&error];
    if (!summary) {
        [self showSimpleAlertWithTitle:@"Invalid backup" message:error ?: @"Could not read this backup."];
        return;
    }
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    [parts addObject:[NSString stringWithFormat:@"%lu bookmarks", (unsigned long)summary.placeCount]];
    [parts addObject:[NSString stringWithFormat:@"%lu routes", (unsigned long)summary.routeCount]];
    [parts addObject:[NSString stringWithFormat:@"%lu recents", (unsigned long)summary.recentCount]];
    if (summary.hasSettings) [parts addObject:@"settings"];
    if (summary.hasSchedule) [parts addObject:@"schedule"];
    NSString *message = [NSString stringWithFormat:@"%@.", [parts componentsJoinedByString:@", "]];
    [LSPlusUI presentActionMenuFrom:self title:@"Restore Backup" message:message
                            options:@[@"Merge with existing", @"Replace existing"]
                         completion:^(NSInteger choice) {
        NSString *restoreError = nil;
        BOOL ok = [LSBackup restoreData:data replace:(choice == 1) error:&restoreError];
        [self showSimpleAlertWithTitle:ok ? @"Backup restored" : @"Restore failed"
                               message:ok ? message : (restoreError ?: @"Unknown error")];
        [self.tableView reloadData];
    }];
}

- (void)ls_refreshBookmarksNeumorphicStyles {
    [self ls_refreshBookmarksNeumorphicStylesForTraitCollection:[self ls_effectiveTraitCollection]];
}

- (void)ls_refreshBookmarksNeumorphicStylesForTraitCollection:(nullable UITraitCollection *)traitCollection {
    (void)traitCollection;
    if (self.panelTab == LSMapPickerPanelTabSaved) {
        [self.tableView reloadData];
    }
}

@end
