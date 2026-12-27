// LSpoof+ v2.2 — OpenStreetMap real-road lookup using the ported LSRoadPiece engine.
#import <Foundation/Foundation.h>
#import "LSRoadData.h"

NS_ASSUME_NONNULL_BEGIN

@interface LSPlusRoadLookup : NSObject
@property (class, nonatomic, readonly) LSPlusRoadLookup *shared;
// coordinates: packed CLLocationCoordinate2D pairs (lat, lon host doubles) along one driving leg.
- (void)lookupCoordinates:(NSData *)coordinates
               completion:(void (^)(LSRoadData * _Nullable road, NSString * _Nullable error))completion;
- (void)cancel;
@end

NS_ASSUME_NONNULL_END
