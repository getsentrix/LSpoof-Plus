// LSpoof+ v2.0 — Route playback powered by the shared LSpoof motion engine.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>
#import "LSRoutePlan.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const LSRouteSimulatorDidChangeNotification;

typedef NS_ENUM(NSInteger, LSTransportMode) {
    LSTransportModeWalking,
    LSTransportModeCycling,
    LSTransportModeDriving,
    LSTransportModeCustom
};

@class LSRouteSimulator;

@interface LSRoutePoint : NSObject
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, assign) double cumulativeDistance;
@end

@protocol LSRouteSimulatorDelegate <NSObject>
- (void)routeSimulator:(LSRouteSimulator *)simulator
    didUpdateCoordinate:(CLLocationCoordinate2D)coordinate
                heading:(CLLocationDirection)heading;
- (void)routeSimulatorDidFinish:(LSRouteSimulator *)simulator;
@end

@interface LSRouteSimulator : NSObject

@property (class, nonatomic, readonly) LSRouteSimulator *shared;

@property (nonatomic, weak, nullable) id<LSRouteSimulatorDelegate> delegate;
@property (nonatomic, assign) LSTransportMode transportMode;
@property (nonatomic, assign) double customSpeedKmh;

@property (nonatomic, readonly) BOOL isSimulating;
@property (nonatomic, readonly) BOOL isPaused;
@property (nonatomic, readonly) BOOL isWaiting;
@property (nonatomic, readonly) BOOL isSignalLost;

@property (nonatomic, readonly, nullable) NSString *waitReason;
@property (nonatomic, readonly) CLLocationCoordinate2D currentCoordinate;
@property (nonatomic, readonly) CLLocationDirection currentHeading;
@property (nonatomic, readonly) CLLocationSpeed currentSpeedMetersPerSecond;
@property (nonatomic, readonly, nullable) NSArray<LSRoutePoint *> *routePoints;
@property (nonatomic, readonly) CLLocationCoordinate2D startCoordinate;
@property (nonatomic, readonly) CLLocationCoordinate2D destinationCoordinate;
@property (nonatomic, readonly) double totalDistance;
@property (nonatomic, readonly) double coveredDistance;
@property (nonatomic, readonly) NSTimeInterval remainingTime;
@property (nonatomic, strong, readonly, nullable) LSRoutePlan *plan;
@property (nonatomic, strong, readonly, nullable) LSMotionPath *motionPath;

// Keeps the original MKRoute entry point for existing callers.
- (void)startWithRoute:(MKRoute *)route;
- (BOOL)startWithPlan:(LSRoutePlan *)plan;
- (BOOL)resumeFromCheckpoint:(NSDictionary *)checkpoint;
- (nullable NSDictionary *)checkpointRepresentation;
- (void)nudgeSpeed:(NSInteger)direction;
- (void)setPlaybackSpeedKmh:(double)kmh;
- (void)pause;
- (void)resume;
- (void)stop;
- (void)stopAndDiscardCheckpoint;

+ (double)speedMetersPerSecondForMode:(LSTransportMode)mode customSpeedKmh:(double)customSpeedKmh;
+ (double)horizontalAccuracyForMode:(LSTransportMode)mode;

@end

NS_ASSUME_NONNULL_END
