#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import "LSPlusUnits.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LSAppearancePreference) {
    LSAppearancePreferenceSystem = 0,
    LSAppearancePreferenceDark = 1,
    LSAppearancePreferenceLight = 2
};

@interface PersistenceManager : NSObject

+ (instancetype)shared;

+ (void)loadEarly;

- (BOOL)isSpoofingEnabled;
- (CLLocationCoordinate2D)spoofCoordinate;
- (BOOL)hasStoredCoordinate;

@property (nonatomic, assign) BOOL simulationWasActive;
@property (nonatomic, assign) double altitude;
@property (nonatomic, assign) CLLocationDirection heading;
@property (nonatomic, assign) BOOL fluctuationEnabled;
@property (nonatomic, assign) double fluctuationRadius;
@property (nonatomic, assign) BOOL keepLastSpoof;
@property (nonatomic, assign) BOOL showRealLocation;
@property (nonatomic, assign) CLLocationCoordinate2D lastRealCoordinate;
@property (nonatomic, assign) BOOL hasRealCoordinate;
@property (nonatomic, assign) LSAppearancePreference appearancePreference;
@property (nonatomic, readonly) BOOL isEffectiveDarkMode;

#pragma mark - LSpoof+ v2.0 settings & data
@property (nonatomic, assign) LSUnitSystem unitSystem;
@property (nonatomic, assign) BOOL showFloatingButton;
@property (nonatomic, assign) BOOL floatingButtonTucked;
@property (nonatomic, assign) double floatingButtonX;
@property (nonatomic, assign) double floatingButtonY;
@property (nonatomic, assign) BOOL keepRoutesMovingInBackground;
@property (nonatomic, assign) BOOL rememberLastSelection;
@property (nonatomic, assign) BOOL simulateTrafficLights;
@property (nonatomic, assign) NSInteger motionProfile;
@property (nonatomic, assign) BOOL smoothMotion;
@property (nonatomic, assign) NSTimeInterval defaultDwell;
@property (nonatomic, assign) double routeSpeedKmh;
@property (nonatomic, strong, nullable) NSDictionary *lastRouteCheckpoint;
@property (nonatomic, copy) NSArray<NSDictionary *> *savedRouteArchives;

- (NSDictionary *)settingsSnapshot;
- (void)applySettingsSnapshot:(NSDictionary *)snapshot;
- (void)replaceRecentLocations:(NSArray<NSDictionary *> *)recents;
- (void)mergeRecentLocations:(NSArray<NSDictionary *> *)recents;
- (void)replaceSavedRouteArchives:(NSArray<NSDictionary *> *)archives merge:(BOOL)merge;

- (NSArray<NSDictionary *> *)recentLocations;
- (void)recordRecentCoordinate:(CLLocationCoordinate2D)coordinate name:(nullable NSString *)name;
- (void)updateRecentCoordinateName:(NSString *)name forCoordinate:(CLLocationCoordinate2D)coordinate;


- (BOOL)setSpoofCoordinate:(CLLocationCoordinate2D)coordinate enabled:(BOOL)enabled;
- (void)clearSpoof;
- (void)clearLastSpoof;

@end

NS_ASSUME_NONNULL_END
