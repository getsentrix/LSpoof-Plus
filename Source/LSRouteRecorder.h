// LSpoof+ v2.0 — Records the phone's real route with the app's existing location
// access, even while LSpoof+ is holding or simulating another location.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import "LSTrackIO.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const LSRouteRecorderDidChangeNotification;

@interface LSRouteRecorder : NSObject
@property (class, nonatomic, readonly) LSRouteRecorder *shared;

@property (nonatomic, readonly) BOOL isRecording;
@property (nonatomic, readonly) NSTimeInterval elapsed;
@property (nonatomic, readonly) double distanceMeters;
@property (nonatomic, readonly) double currentSpeedKmh;
@property (nonatomic, readonly) NSUInteger pointCount;
@property (nonatomic, readonly, nullable) LSTrack *recoveredTrack;
@property (nonatomic, readonly) BOOL hasPreciseLocation;

- (BOOL)startRecording;
// Stops and returns the recorded track. Saved to the app's Document/Share folder only on export.
- (nullable LSTrack *)stopRecording;
- (void)discardRecording;
- (void)addRealLocation:(CLLocation *)location;
- (void)recoverInterruptedRecording;

@end

NS_ASSUME_NONNULL_END
