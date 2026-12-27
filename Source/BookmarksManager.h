#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LSBookmark : NSObject

@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, strong) NSDate *createdAt;
// Per-place wander radius override in meters; 0 uses the global setting, -1 disables drift.
@property (nonatomic, assign) double wanderRadiusOverride;

- (instancetype)initWithName:(NSString *)name coordinate:(CLLocationCoordinate2D)coordinate;

- (NSDictionary *)dictionaryRepresentation;
+ (nullable instancetype)bookmarkFromDictionary:(NSDictionary *)dictionary;

@end

@interface BookmarksManager : NSObject

@property (class, nonatomic, readonly) BookmarksManager *shared;

- (NSArray<LSBookmark *> *)allBookmarks;
- (nullable LSBookmark *)bookmarkNearCoordinate:(CLLocationCoordinate2D)coordinate;

- (void)addBookmarkWithName:(NSString *)name coordinate:(CLLocationCoordinate2D)coordinate;
- (void)removeBookmarkAtIndex:(NSUInteger)index;
- (void)renameBookmark:(NSString *)newName atIndex:(NSUInteger)index;
- (void)moveBookmarkFromIndex:(NSUInteger)from toIndex:(NSUInteger)to;
- (void)updateBookmarkAtIndex:(NSUInteger)index
                         name:(NSString *)name
                   coordinate:(CLLocationCoordinate2D)coordinate
            wanderRadiusOverride:(double)radiusOverride;
- (NSArray<NSDictionary *> *)bookmarksArchive;
- (void)replaceBookmarksFromArchive:(NSArray<NSDictionary *> *)archive merge:(BOOL)merge;

@end

NS_ASSUME_NONNULL_END
