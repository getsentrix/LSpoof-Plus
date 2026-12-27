// LSpoof+ v2.4 — Valhalla map_snap for freehand road snapping.
#import "LSPlusRoadSnap.h"
#import "LSRoadMatch.h"

static NSString * const kLSSnapServer = @"valhalla1.openstreetmap.de";
static const NSTimeInterval kLSSnapTimeout = 12.0;

@interface LSPlusRoadSnap ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, assign) NSUInteger revision;
@end

@implementation LSPlusRoadSnap

+ (instancetype)shared {
    static LSPlusRoadSnap *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LSPlusRoadSnap alloc] init];
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.HTTPShouldSetCookies = NO;
        config.URLCache = nil;
        config.timeoutIntervalForResource = 20.0;
        instance.session = [NSURLSession sessionWithConfiguration:config];
    });
    return instance;
}

- (void)cancel {
    self.revision += 1;
}

- (void)snapCoordinates:(NSArray<CLLocation *> *)coordinates
             completion:(void (^)(NSArray<CLLocation *> * _Nullable snapped, NSUInteger matchedCount))completion {
    if (coordinates.count < 2) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, 0); });
        return;
    }
    NSUInteger revision = ++self.revision;
    NSUInteger count = coordinates.count;
    double *lat = malloc(sizeof(double) * count);
    double *lon = malloc(sizeof(double) * count);
    double *cum = calloc(count, sizeof(double));
    if (!lat || !lon || !cum) {
        free(lat); free(lon); free(cum);
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, 0); });
        return;
    }
    for (NSUInteger i = 0; i < count; i++) {
        CLLocationCoordinate2D c = coordinates[i].coordinate;
        lat[i] = c.latitude;
        lon[i] = c.longitude;
        if (i > 0) {
            CLLocation *a = coordinates[i - 1];
            cum[i] = cum[i - 1] + [coordinates[i] distanceFromLocation:a];
        }
    }
    NSMutableData *encoded = [NSMutableData dataWithLength:count * 24 + 1];
    NSUInteger len = LSRoadEncodePolyline(lat, lon, count, encoded.mutableBytes, encoded.length);
    free(lat); free(lon); free(cum);
    if (len == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, 0); });
        return;
    }
    NSString *line = [NSString stringWithUTF8String:encoded.bytes] ?: @"";
    NSDictionary *body = @{
        @"encoded_polyline": line,
        @"costing": @"auto",
        @"shape_match": @"map_snap",
        @"units": @"kilometers",
        @"filters": @{ @"action": @"include",
                       @"attributes": @[@"matched.type", @"matched.edge_index", @"matched.distance_along_edge"] }
    };
    NSError *error = nil;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:body options:0 error:&error];
    if (!jsonData) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, 0); });
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[NSString stringWithFormat:@"https://%@/trace_attributes", kLSSnapServer]]];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = kLSSnapTimeout;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"LSpoof" forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"LSpoof" forHTTPHeaderField:@"X-Client-Id"];
    [request setValue:@"en" forHTTPHeaderField:@"Accept-Language"];
    request.HTTPBody = jsonData;

    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *netError) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        if (revision != self.revision || netError || status != 200 || !data) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, 0); });
            return;
        }
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        NSArray *matched = [json isKindOfClass:[NSDictionary class]] ? json[@"matched_points"] : nil;
        if (![matched isKindOfClass:[NSArray class]]) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, 0); });
            return;
        }
        NSMutableArray *snapped = [NSMutableArray arrayWithCapacity:matched.count];
        NSUInteger matchedCount = 0;
        for (id point in matched) {
            if (![point isKindOfClass:[NSDictionary class]]) continue;
            double latValue = [point[@"lat"] respondsToSelector:@selector(doubleValue)] ? [point[@"lat"] doubleValue] : NAN;
            double lonValue = [point[@"lon"] respondsToSelector:@selector(doubleValue)] ? [point[@"lon"] doubleValue] : NAN;
            BOOL isMatched = ![point[@"type"] isEqualToString:@"unmatched"] &&
                             [point[@"edge_index"] respondsToSelector:@selector(longLongValue)] &&
                             [point[@"edge_index"] longLongValue] >= 0;
            if (isMatched && CLLocationCoordinate2DIsValid(CLLocationCoordinate2DMake(latValue, lonValue))) {
                [snapped addObject:[[CLLocation alloc] initWithLatitude:latValue longitude:lonValue]];
                matchedCount += 1;
            } else {
                [snapped addObject:[NSNull null]];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (revision != self.revision) return;
            completion([snapped copy], matchedCount);
        });
    }] resume];
}

@end
