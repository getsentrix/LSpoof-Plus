// LSpoof+ v2.0 — Multi-stop route plan, motion path builder, checkpoint archive and
// GPX / TCX / FIT track export backed by the shared LSpoof motion engine.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>
#import "RouteMotion.h"
#import "LSTrackIO.h"
#import "LSRoadData.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LSRoutePathType) {
    LSRoutePathTypeWalking = 0,
    LSRoutePathTypeDriving = 1,
    LSRoutePathTypeDirect = 2
};

typedef NS_ENUM(NSInteger, LSRouteMotionProfile) {
    LSRouteMotionProfileGentle = 0,
    LSRouteMotionProfileNormal = 1,
    LSRouteMotionProfileSporty = 2
};

typedef NS_ENUM(NSInteger, LSStopPlaceType) {
    LSStopPlaceTypeNone = 0,
    LSStopPlaceTypeGate = 1,
    LSStopPlaceTypeParkingGarage = 2,
    LSStopPlaceTypeDriveThru = 3
};

@interface LSRouteStop : NSObject
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, copy) NSString *name;
// How the leg arriving at this stop is travelled (ignored for the first stop).
@property (nonatomic, assign) LSRoutePathType pathType;
// Own speed for the leg arriving at this stop in km/h; 0 uses the route speed.
@property (nonatomic, assign) double speedKmh;
// -1 uses the plan's default dwell; >= 0 overrides it for this stop.
@property (nonatomic, assign) NSTimeInterval waitSeconds;
@property (nonatomic, assign) LSStopPlaceType placeType;
@property (nonatomic, assign) NSInteger garageFloor;
@property (nonatomic, assign) BOOL counterclockwise;

- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate name:(nullable NSString *)name;
- (NSDictionary *)dictionaryRepresentation;
+ (nullable instancetype)stopFromDictionary:(NSDictionary *)dictionary;
@end

@interface LSMotionPath : NSObject
@property (nonatomic, strong, readonly) NSArray<CLLocation *> *points;
@property (nonatomic, assign, readonly) NSUInteger count;
@property (nonatomic, assign, readonly) double totalDistance;
@property (nonatomic, assign, readonly) NSUInteger stopCount;
@property (nonatomic, assign, readonly) NSUInteger legCount;
@property (nonatomic, assign, readonly) NSUInteger haltCount;

@property (nonatomic, strong, readonly) NSData *cumulativeData;
@property (nonatomic, strong, readonly) NSData *cornerRadiusData;
@property (nonatomic, strong, readonly) NSData *stopDistanceData;
@property (nonatomic, strong, readonly) NSData *stopDwellData;
@property (nonatomic, strong, readonly) NSData *legsData;
@property (nonatomic, strong, readonly) NSData *recordedSpeedData;
@property (nonatomic, strong, readonly) NSData *haltDistanceData;
@property (nonatomic, strong, readonly) NSData *haltWaitData;
@property (nonatomic, strong, readonly) NSData *limitEndData;
@property (nonatomic, strong, readonly) NSData *limitSpeedData;
@property (nonatomic, strong, readonly) NSData *slowStartData;
@property (nonatomic, strong, readonly) NSData *slowEndData;
@property (nonatomic, strong, readonly) NSData *slowSpeedData;
@property (nonatomic, copy, readonly) NSArray<NSValue *> *tunnels;
- (BOOL)isInTunnelAtDistance:(double)distance;

- (LSMotionRoute)motionRoute;
- (CLLocationCoordinate2D)coordinateAtDistance:(double)distance heading:(nullable CLLocationDirection *)outHeading;
@end

@interface LSRoutePlan : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSArray<LSRouteStop *> *stops;
// Optional explicit polyline for each leg (count == stops.count - 1).
@property (nonatomic, copy) NSArray<NSArray<CLLocation *> *> *legCoordinates;
@property (nonatomic, assign) double routeSpeedKmh;
@property (nonatomic, assign) LSRouteMotionProfile motionProfile;
@property (nonatomic, assign) BOOL smoothMotion;
@property (nonatomic, assign) NSInteger speedVariationLevel;
@property (nonatomic, assign) NSTimeInterval defaultDwell;
@property (nonatomic, assign) BOOL simulateTrafficLights;
@property (nonatomic, assign) BOOL useRecordedPace;
@property (nonatomic, assign) double finishInMinutes;
@property (nonatomic, assign) unsigned variationSeed;
@property (nonatomic, copy) NSArray<NSNumber *> *recordedTimes;
@property (nonatomic, strong, nullable) LSRoadData *roadData;
@property (nonatomic, assign) BOOL followsLimits;
@property (nonatomic, assign) BOOL stopsAtLights;
@property (nonatomic, assign) BOOL signalLossInTunnels;

- (instancetype)initWithStart:(CLLocationCoordinate2D)start destination:(CLLocationCoordinate2D)destination;
- (BOOL)addStopAtCoordinate:(CLLocationCoordinate2D)coordinate name:(nullable NSString *)name;
- (BOOL)insertStop:(LSRouteStop *)stop atIndex:(NSUInteger)index;
- (void)removeStopAtIndex:(NSUInteger)index;
- (void)reverseRoute;

- (nullable LSMotionPath *)buildMotionPathWithError:(NSString * _Nullable * _Nullable)error;
- (LSMotionParams)motionParamsForPath:(LSMotionPath *)path;
- (double)estimatedDurationForPath:(LSMotionPath *)path params:(LSMotionParams)params;
- (double)recommendedSpeedKmhForFinishInMinutes:(double)minutes path:(LSMotionPath *)path;

- (NSDictionary *)archiveRepresentation;
+ (nullable instancetype)planFromArchive:(NSDictionary *)dictionary;

// Format: 0 = GPX, 1 = TCX, 2 = FIT.
- (nullable NSData *)trackDataForFormat:(NSInteger)format;
+ (nullable instancetype)planFromTrack:(LSTrack *)track;

@end

NS_ASSUME_NONNULL_END
