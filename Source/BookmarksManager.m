#import "BookmarksManager.h"

static NSString * const kSuiteName = @"com.locationspoofer.dylib";
static NSString * const kBookmarksKey = @"LSBookmarks";
static NSString * const kBookmarkNameKey = @"LSBMName";
static NSString * const kBookmarkLatitudeKey = @"LSBMLat";
static NSString * const kBookmarkLongitudeKey = @"LSBMLon";
static NSString * const kBookmarkDateKey = @"LSBMDate";
static NSString * const kBookmarkRadiusKey = @"LSBMRadius";
static const NSUInteger kLSMaxBookmarks = 50;

@implementation LSBookmark

- (instancetype)initWithName:(NSString *)name coordinate:(CLLocationCoordinate2D)coordinate {
    self = [super init];
    if (self) {
        _name = [name copy];
        _coordinate = coordinate;
        _createdAt = [NSDate date];
    }
    return self;
}

+ (NSISO8601DateFormatter *)sharedFormatter {
    static NSISO8601DateFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSISO8601DateFormatter alloc] init];
    });
    return formatter;
}

- (NSDictionary *)dictionaryRepresentation {
    NSISO8601DateFormatter *formatter = [LSBookmark sharedFormatter];

    return @{
        kBookmarkNameKey: self.name ?: @"",
        kBookmarkLatitudeKey: @(self.coordinate.latitude),
        kBookmarkLongitudeKey: @(self.coordinate.longitude),
        kBookmarkDateKey: [formatter stringFromDate:self.createdAt ?: [NSDate date]],
        kBookmarkRadiusKey: @(self.wanderRadiusOverride)
    };
}

+ (instancetype)bookmarkFromDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    NSString *name = dictionary[kBookmarkNameKey];
    NSNumber *latitude = dictionary[kBookmarkLatitudeKey];
    NSNumber *longitude = dictionary[kBookmarkLongitudeKey];
    if (![name isKindOfClass:[NSString class]] || ![latitude isKindOfClass:[NSNumber class]] || ![longitude isKindOfClass:[NSNumber class]]) {
        return nil;
    }

    LSBookmark *bookmark = [[LSBookmark alloc] initWithName:name
                                                 coordinate:CLLocationCoordinate2DMake(latitude.doubleValue, longitude.doubleValue)];

    NSString *dateString = dictionary[kBookmarkDateKey];
    if ([dateString isKindOfClass:[NSString class]]) {
        NSDate *parsedDate = [[LSBookmark sharedFormatter] dateFromString:dateString];
        if (parsedDate) {
            bookmark.createdAt = parsedDate;
        }
    }
    if ([dictionary[kBookmarkRadiusKey] respondsToSelector:@selector(doubleValue)]) {
        bookmark.wanderRadiusOverride = [dictionary[kBookmarkRadiusKey] doubleValue];
    }

    return bookmark;
}

@end

@interface BookmarksManager ()
@property (nonatomic, strong) NSUserDefaults *defaults;
@property (nonatomic, strong) NSMutableArray<LSBookmark *> *bookmarks;
@property (nonatomic, assign) BOOL loaded;
@end

@implementation BookmarksManager

+ (instancetype)shared {
    static BookmarksManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[BookmarksManager alloc] initPrivate];
    });
    return instance;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _defaults = [[NSUserDefaults alloc] initWithSuiteName:kSuiteName];
        _bookmarks = [NSMutableArray array];
    }
    return self;
}

- (void)loadIfNeeded {
    @synchronized(self) {
        if (self.loaded) {
            return;
        }

        NSArray *stored = [self.defaults arrayForKey:kBookmarksKey];
        if ([stored isKindOfClass:[NSArray class]]) {
            for (id entry in stored) {
                LSBookmark *bookmark = [LSBookmark bookmarkFromDictionary:entry];
                if (bookmark) {
                    [self.bookmarks addObject:bookmark];
                }
            }
        }
        self.loaded = YES;
    }
}

- (void)persistLocked {
    NSMutableArray *payload = [NSMutableArray arrayWithCapacity:self.bookmarks.count];
    for (LSBookmark *bookmark in self.bookmarks) {
        [payload addObject:[bookmark dictionaryRepresentation]];
    }
    [self.defaults setObject:payload forKey:kBookmarksKey];
}

- (NSArray<LSBookmark *> *)allBookmarks {
    @synchronized(self) {
        [self loadIfNeeded];
        return [self.bookmarks copy];
    }
}

- (void)addBookmarkWithName:(NSString *)name coordinate:(CLLocationCoordinate2D)coordinate {
    @synchronized(self) {
        [self loadIfNeeded];
        LSBookmark *bookmark = [[LSBookmark alloc] initWithName:name coordinate:coordinate];
        [self.bookmarks insertObject:bookmark atIndex:0];
        while (self.bookmarks.count > kLSMaxBookmarks) {
            [self.bookmarks removeLastObject];
        }
        [self persistLocked];
    }
}

- (nullable LSBookmark *)bookmarkNearCoordinate:(CLLocationCoordinate2D)coordinate {
    if (!CLLocationCoordinate2DIsValid(coordinate)) return nil;
    @synchronized (self) {
        [self loadIfNeeded];
        CLLocation *target = [[CLLocation alloc] initWithLatitude:coordinate.latitude longitude:coordinate.longitude];
        LSBookmark *best = nil;
        double bestDistance = 150.0;
        for (LSBookmark *bookmark in self.bookmarks) {
            CLLocation *location = [[CLLocation alloc] initWithLatitude:bookmark.coordinate.latitude
                                                            longitude:bookmark.coordinate.longitude];
            double distance = [location distanceFromLocation:target];
            if (distance < bestDistance) { bestDistance = distance; best = bookmark; }
        }
        return best;
    }
}

- (void)removeBookmarkAtIndex:(NSUInteger)index {
    @synchronized(self) {
        [self loadIfNeeded];
        if (index >= self.bookmarks.count) {
            return;
        }
        [self.bookmarks removeObjectAtIndex:index];
        [self persistLocked];
    }
}

- (void)renameBookmark:(NSString *)newName atIndex:(NSUInteger)index {
    @synchronized(self) {
        [self loadIfNeeded];
        if (index >= self.bookmarks.count) {
            return;
        }
        self.bookmarks[index].name = [newName copy];
        [self persistLocked];
    }
}

- (void)moveBookmarkFromIndex:(NSUInteger)from toIndex:(NSUInteger)to {
    @synchronized(self) {
        [self loadIfNeeded];
        if (from >= self.bookmarks.count || to >= self.bookmarks.count || from == to) {
            return;
        }
        LSBookmark *bookmark = self.bookmarks[from];
        [self.bookmarks removeObjectAtIndex:from];
        [self.bookmarks insertObject:bookmark atIndex:to];
        [self persistLocked];
    }
}

- (void)updateBookmarkAtIndex:(NSUInteger)index
                         name:(NSString *)name
                   coordinate:(CLLocationCoordinate2D)coordinate
            wanderRadiusOverride:(double)radiusOverride {
    @synchronized (self) {
        [self loadIfNeeded];
        if (index >= self.bookmarks.count || !CLLocationCoordinate2DIsValid(coordinate)) return;
        LSBookmark *bookmark = self.bookmarks[index];
        bookmark.name = name.length > 0 ? [name copy] : bookmark.name;
        bookmark.coordinate = coordinate;
        bookmark.wanderRadiusOverride = radiusOverride;
        [self persistLocked];
    }
}

- (NSArray<NSDictionary *> *)bookmarksArchive {
    @synchronized (self) {
        [self loadIfNeeded];
        NSMutableArray *archive = [NSMutableArray arrayWithCapacity:self.bookmarks.count];
        for (LSBookmark *bookmark in self.bookmarks) {
            [archive addObject:[bookmark dictionaryRepresentation]];
        }
        return [archive copy];
    }
}

- (void)replaceBookmarksFromArchive:(NSArray<NSDictionary *> *)archive merge:(BOOL)merge {
    @synchronized (self) {
        [self loadIfNeeded];
        if (!merge) [self.bookmarks removeAllObjects];
        for (id entry in archive) {
            LSBookmark *bookmark = [LSBookmark bookmarkFromDictionary:entry];
            if (!bookmark) continue;
            BOOL duplicate = NO;
            for (LSBookmark *existing in self.bookmarks) {
                if ([existing.name isEqualToString:bookmark.name] &&
                    fabs(existing.coordinate.latitude - bookmark.coordinate.latitude) < 1e-6 &&
                    fabs(existing.coordinate.longitude - bookmark.coordinate.longitude) < 1e-6) {
                    duplicate = YES;
                    break;
                }
            }
            if (!duplicate && self.bookmarks.count < kLSMaxBookmarks) {
                [self.bookmarks addObject:bookmark];
            }
        }
        [self persistLocked];
    }
}

@end
