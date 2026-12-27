// LSpoof+ v2.4 — Snaps freehand stroke coordinates onto nearby roads via Valhalla map_snap.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LSPlusRoadSnap : NSObject
@property (class, nonatomic, readonly) LSPlusRoadSnap *shared;
// Returns snapped road coordinates (matched points only) in stroke order; nil on failure.
- (void)snapCoordinates:(NSArray<CLLocation *> *)coordinates
             completion:(void (^)(NSArray<CLLocation *> * _Nullable snapped, NSUInteger matchedCount))completion;
- (void)cancel;
@end

NS_ASSUME_NONNULL_END
