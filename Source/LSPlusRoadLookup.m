// LSpoof+ v2.2 — Real-road lookup (Valhalla + Overpass) via the ported LSRoadPiece engine.
#import "LSPlusRoadLookup.h"

static NSString * const kLSMatchServer = @"valhalla1.openstreetmap.de";
static NSString * const kLSNodeServer = @"overpass-api.de";
static NSString * const kLSClientName = @"LSpoof";
static const NSTimeInterval kLSRequestSpacing = 1.2;
static const NSUInteger kLSLargestAnswer = 16 * 1024 * 1024;

@interface LSPlusRoadLookup ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, assign) NSUInteger revision;
@end

@implementation LSPlusRoadLookup

+ (instancetype)shared {
    static LSPlusRoadLookup *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LSPlusRoadLookup alloc] init];
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.HTTPShouldSetCookies = NO;
        config.URLCache = nil;
        config.timeoutIntervalForResource = 40.0;
        instance.session = [NSURLSession sessionWithConfiguration:config];
    });
    return instance;
}

- (void)cancel {
    self.revision += 1;
    [self.session invalidateAndCancel];
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.HTTPShouldSetCookies = NO;
    config.URLCache = nil;
    config.timeoutIntervalForResource = 40.0;
    self.session = [NSURLSession sessionWithConfiguration:config];
}

- (NSMutableURLRequest *)requestTo:(NSString *)address type:(NSString *)type {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:address]];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 25.0;
    [request setValue:type forHTTPHeaderField:@"Content-Type"];
    [request setValue:kLSClientName forHTTPHeaderField:@"User-Agent"];
    [request setValue:kLSClientName forHTTPHeaderField:@"X-Client-Id"];
    [request setValue:@"en" forHTTPHeaderField:@"Accept-Language"];
    return request;
}

- (NSURLRequest *)nodeRequest:(NSString *)query {
    NSMutableURLRequest *request = [self requestTo:[NSString stringWithFormat:@"https://%@/api/interpreter", kLSNodeServer]
                                              type:@"application/x-www-form-urlencoded"];
    NSCharacterSet *plain = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    NSString *encoded = [query stringByAddingPercentEncodingWithAllowedCharacters:plain] ?: @"";
    request.HTTPBody = [[@"data=" stringByAppendingString:encoded] dataUsingEncoding:NSUTF8StringEncoding];
    return request;
}

- (void)send:(NSURLRequest *)request completion:(void (^)(id _Nullable json, NSInteger status))completion {
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        id json = (!error && status == 200 && data.length && data.length <= kLSLargestAnswer)
            ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        completion(json, status);
    }] resume];
}

- (void)lookupCoordinates:(NSData *)coordinates
               completion:(void (^)(LSRoadData * _Nullable road, NSString * _Nullable error))completion {
    NSArray<LSRoadPiece *> *pieces = [LSRoadPiece piecesForCoordinates:coordinates];
    if (pieces.count == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, @"No driving line to look up."); });
        return;
    }
    NSUInteger revision = ++self.revision;
    [self lookupPieces:pieces index:0 found:[NSMutableArray array] revision:revision completion:completion];
}

- (void)lookupPieces:(NSArray<LSRoadPiece *> *)pieces
               index:(NSUInteger)index
               found:(NSMutableArray<LSRoadData *> *)found
            revision:(NSUInteger)revision
          completion:(void (^)(LSRoadData * _Nullable road, NSString * _Nullable error))completion {
    if (revision != self.revision) return;
    if (index >= pieces.count) {
        NSMutableArray<NSNumber *> *zeros = [NSMutableArray arrayWithCapacity:found.count];
        for (NSUInteger i = 0; i < found.count; i++) [zeros addObject:@0];
        LSRoadData *road = [LSRoadData dataByJoining:found offsets:zeros];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(road, road ? nil : @"No road data was found.");
        });
        return;
    }
    LSRoadPiece *piece = pieces[index];
    NSMutableURLRequest *match = [self requestTo:[NSString stringWithFormat:@"https://%@/trace_attributes", kLSMatchServer]
                                            type:@"application/json"];
    match.HTTPBody = [piece matchBody];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kLSRequestSpacing * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf send:match completion:^(id json, NSInteger status) {
            if (revision != weakSelf.revision) return;
            if (status == 400) {
                [weakSelf lookupPieces:pieces index:index + 1 found:found revision:revision completion:completion];
                return;
            }
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                BOOL matched = [piece readMatch:json];
                NSString *query = matched ? [piece nodeQuery] : nil;
                LSRoadData *data = matched ? [piece roadData] : nil;
                if (!query) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (data) [found addObject:data];
                        [weakSelf lookupPieces:pieces index:index + 1 found:found revision:revision completion:completion];
                    });
                    return;
                }
                NSURLRequest *nodes = [weakSelf nodeRequest:query];
                [weakSelf send:nodes completion:^(id answer, NSInteger code) {
                    (void)code;
                    if (revision != weakSelf.revision) return;
                    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                        [piece readNodes:answer];
                        LSRoadData *complete = [piece roadData] ?: data;
                        dispatch_async(dispatch_get_main_queue(), ^{
                            if (complete) [found addObject:complete];
                            [weakSelf lookupPieces:pieces index:index + 1 found:found revision:revision completion:completion];
                        });
                    });
                }];
            });
        }];
    });
}

@end
