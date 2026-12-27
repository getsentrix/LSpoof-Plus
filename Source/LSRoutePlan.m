// LSpoof+ v2.0 — Multi-stop route plan and motion path builder.
#import "LSRoutePlan.h"
#import "LSMapLinks.h"
#import "RouteGeometry.h"
#import <math.h>
#include <stdlib.h>
#include <string.h>

static const NSUInteger kLSMaximumStops = 12; // From + up to 10 intermediate + To

@implementation LSRouteStop

- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate name:(NSString *)name {
    self = [super init];
    if (self) {
        _coordinate = coordinate;
        _name = [name copy] ?: @"";
        _pathType = LSRoutePathTypeDriving;
        _speedKmh = 0.0;
        _waitSeconds = -1.0;
        _placeType = LSStopPlaceTypeNone;
        _garageFloor = 1;
        _counterclockwise = YES;
    }
    return self;
}

- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"latitude": @(self.coordinate.latitude),
        @"longitude": @(self.coordinate.longitude),
        @"name": self.name,
        @"path": @(self.pathType),
        @"speed": @(self.speedKmh),
        @"wait": @(self.waitSeconds),
        @"place": @(self.placeType),
        @"floor": @(self.garageFloor),
        @"ccw": @(self.counterclockwise)
    };
}

+ (nullable instancetype)stopFromDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]]) return nil;
    id lat = dictionary[@"latitude"], lon = dictionary[@"longitude"];
    if (![lat respondsToSelector:@selector(doubleValue)] || ![lon respondsToSelector:@selector(doubleValue)]) return nil;
    CLLocationCoordinate2D coord = CLLocationCoordinate2DMake([lat doubleValue], [lon doubleValue]);
    if (!CLLocationCoordinate2DIsValid(coord)) return nil;
    LSRouteStop *stop = [[LSRouteStop alloc] initWithCoordinate:coord name:dictionary[@"name"]];
    if ([dictionary[@"path"] respondsToSelector:@selector(integerValue)]) stop.pathType = (LSRoutePathType)[dictionary[@"path"] integerValue];
    if ([dictionary[@"speed"] respondsToSelector:@selector(doubleValue)]) stop.speedKmh = [dictionary[@"speed"] doubleValue];
    if ([dictionary[@"wait"] respondsToSelector:@selector(doubleValue)]) stop.waitSeconds = [dictionary[@"wait"] doubleValue];
    if ([dictionary[@"place"] respondsToSelector:@selector(integerValue)]) stop.placeType = (LSStopPlaceType)[dictionary[@"place"] integerValue];
    if ([dictionary[@"floor"] respondsToSelector:@selector(integerValue)]) stop.garageFloor = [dictionary[@"floor"] integerValue];
    if ([dictionary[@"ccw"] respondsToSelector:@selector(boolValue)]) stop.counterclockwise = [dictionary[@"ccw"] boolValue];
    return stop;
}

@end

@interface LSMotionPath ()
@property (nonatomic, strong) NSArray<CLLocation *> *points;
@property (nonatomic, assign) NSUInteger count;
@property (nonatomic, assign) double totalDistance;
@property (nonatomic, assign) NSUInteger stopCount;
@property (nonatomic, assign) NSUInteger legCount;
@property (nonatomic, assign) NSUInteger haltCount;
@property (nonatomic, strong) NSData *cumulativeData;
@property (nonatomic, strong) NSData *cornerRadiusData;
@property (nonatomic, strong) NSData *stopDistanceData;
@property (nonatomic, strong) NSData *stopDwellData;
@property (nonatomic, strong) NSData *legsData;
@property (nonatomic, strong) NSData *recordedSpeedData;
@property (nonatomic, strong) NSData *haltDistanceData;
@property (nonatomic, strong) NSData *haltWaitData;
@property (nonatomic, strong) NSData *limitEndData;
@property (nonatomic, strong) NSData *limitSpeedData;
@property (nonatomic, strong) NSData *slowStartData;
@property (nonatomic, strong) NSData *slowEndData;
@property (nonatomic, strong) NSData *slowSpeedData;
@property (nonatomic, copy) NSArray<NSValue *> *tunnels;
@end

@implementation LSMotionPath

- (LSMotionRoute)motionRoute {
    LSMotionRoute route;
    memset(&route, 0, sizeof(route));
    route.cumulative = (const double *)self.cumulativeData.bytes;
    route.cornerRadius = (const double *)self.cornerRadiusData.bytes;
    route.recordedSpeed = (const double *)self.recordedSpeedData.bytes;
    route.count = self.count;
    route.stopDistance = (const double *)self.stopDistanceData.bytes;
    route.stopDwell = (const double *)self.stopDwellData.bytes;
    route.stopCount = self.stopCount;
    route.legs = (const LSMotionLeg *)self.legsData.bytes;
    route.legCount = self.legCount;
    route.haltDistance = (const double *)self.haltDistanceData.bytes;
    route.haltWait = (const double *)self.haltWaitData.bytes;
    route.haltCount = self.haltCount;
    route.limitEnd = (const double *)self.limitEndData.bytes;
    route.limitSpeed = (const double *)self.limitSpeedData.bytes;
    route.limitCount = self.limitEndData.length / sizeof(double);
    route.slowStart = (const double *)self.slowStartData.bytes;
    route.slowEnd = (const double *)self.slowEndData.bytes;
    route.slowSpeed = (const double *)self.slowSpeedData.bytes;
    route.slowCount = self.slowStartData.length / sizeof(double);
    return route;
}

- (BOOL)isInTunnelAtDistance:(double)distance {
    for (NSValue *value in self.tunnels) {
        NSRange range = value.rangeValue;
        if (distance >= (double)range.location && distance <= (double)(range.location + range.length)) return YES;
    }
    return NO;
}

- (CLLocationCoordinate2D)coordinateAtDistance:(double)distance heading:(CLLocationDirection *)outHeading {
    if (outHeading) *outHeading = -1.0;
    if (self.count == 0) return kCLLocationCoordinate2DInvalid;
    if (self.count == 1 || distance <= 0.0) {
        CLLocation *first = self.points[0];
        if (self.count > 1 && outHeading) {
            CLLocation *second = self.points[1];
            *outHeading = LSRouteBearing((LSRouteCoordinate){first.coordinate.latitude, first.coordinate.longitude},
                                         (LSRouteCoordinate){second.coordinate.latitude, second.coordinate.longitude});
        }
        return first.coordinate;
    }
    const double *cumulative = (const double *)self.cumulativeData.bytes;
    double clamped = fmax(0.0, fmin(distance, self.totalDistance));
    NSUInteger lo = 0, hi = self.count - 1;
    while (lo + 1 < hi) {
        NSUInteger mid = (lo + hi) / 2;
        if (cumulative[mid] <= clamped) lo = mid; else hi = mid;
    }
    CLLocation *start = self.points[lo];
    CLLocation *end = self.points[hi];
    double span = cumulative[hi] - cumulative[lo];
    double progress = span > 0.0 ? (clamped - cumulative[lo]) / span : 0.0;
    if (outHeading) *outHeading = LSRouteBearing((LSRouteCoordinate){start.coordinate.latitude, start.coordinate.longitude},
                                                 (LSRouteCoordinate){end.coordinate.latitude, end.coordinate.longitude});
    LSRouteCoordinate interp = LSRouteInterpolate((LSRouteCoordinate){start.coordinate.latitude, start.coordinate.longitude},
                                                  (LSRouteCoordinate){end.coordinate.latitude, end.coordinate.longitude}, progress);
    return CLLocationCoordinate2DMake(interp.latitude, interp.longitude);
}

@end

@implementation LSRoutePlan

- (instancetype)initWithStart:(CLLocationCoordinate2D)start destination:(CLLocationCoordinate2D)destination {
    self = [super init];
    if (self) {
        _name = @"Route";
        _routeSpeedKmh = 50.0;
        _motionProfile = LSRouteMotionProfileNormal;
        _smoothMotion = YES;
        _speedVariationLevel = 0;
        _defaultDwell = 0.0;
        _simulateTrafficLights = NO;
        _useRecordedPace = NO;
        _finishInMinutes = 0.0;
        _variationSeed = arc4random();
        _followsLimits = YES;
        _stopsAtLights = YES;
        _signalLossInTunnels = YES;
        LSRouteStop *from = [[LSRouteStop alloc] initWithCoordinate:start name:@"Start"];
        LSRouteStop *to = [[LSRouteStop alloc] initWithCoordinate:destination name:@"Destination"];
        _stops = @[from, to];
        _recordedTimes = @[];
    }
    return self;
}

- (BOOL)addStopAtCoordinate:(CLLocationCoordinate2D)coordinate name:(NSString *)name {
    if (!CLLocationCoordinate2DIsValid(coordinate) || self.stops.count >= kLSMaximumStops) return NO;
    LSRouteStop *stop = [[LSRouteStop alloc] initWithCoordinate:coordinate name:name];
    NSMutableArray *mutable = [self.stops mutableCopy];
    [mutable insertObject:stop atIndex:mutable.count - 1];
    self.stops = [mutable copy];
    return YES;
}

- (BOOL)insertStop:(LSRouteStop *)stop atIndex:(NSUInteger)index {
    if (!stop || !CLLocationCoordinate2DIsValid(stop.coordinate)) return NO;
    if (self.stops.count >= kLSMaximumStops || index == 0 || index >= self.stops.count) return NO;
    NSMutableArray *mutable = [self.stops mutableCopy];
    [mutable insertObject:stop atIndex:index];
    self.stops = [mutable copy];
    return YES;
}

- (void)removeStopAtIndex:(NSUInteger)index {
    if (index == 0 || index >= self.stops.count || self.stops.count <= 2) return;
    NSMutableArray *mutable = [self.stops mutableCopy];
    [mutable removeObjectAtIndex:index];
    self.stops = [mutable copy];
}

- (void)reverseRoute {
    NSArray<LSRouteStop *> *original = self.stops;
    // Path types belong to arriving legs; carry them to the reversed direction.
    NSMutableArray<NSNumber *> *arrivingPaths = [NSMutableArray arrayWithCapacity:original.count];
    for (NSUInteger i = 0; i < original.count; i++) {
        [arrivingPaths addObject:@(i == 0 ? original[1].pathType : original[i].pathType)];
    }
    self.stops = [[[original reverseObjectEnumerator] allObjects] copy];
    for (NSUInteger i = 1; i < self.stops.count; i++) {
        self.stops[i].pathType = (LSRoutePathType)[arrivingPaths[self.stops.count - i] integerValue];
    }
    NSMutableArray *reversedLegs = [NSMutableArray array];
    for (NSArray *leg in self.legCoordinates.reverseObjectEnumerator) {
        [reversedLegs addObject:[[leg reverseObjectEnumerator] allObjects]];
    }
    self.legCoordinates = [reversedLegs copy];
}

#pragma mark - Motion path construction

- (nullable LSMotionPath *)buildMotionPathWithError:(NSString * _Nullable * _Nullable)error {
    if (error) *error = nil;
    if (self.stops.count < 2) {
        if (error) *error = @"A route needs a start and a destination.";
        return nil;
    }

    NSMutableArray<CLLocation *> *flat = [NSMutableArray array];
    NSMutableArray<NSNumber *> *legEnds = [NSMutableArray array];
    NSMutableArray<NSNumber *> *stopDistances = [NSMutableArray array];
    NSMutableArray<NSNumber *> *stopDwells = [NSMutableArray array];
    NSMutableArray<NSNumber *> *haltDistances = [NSMutableArray array];
    NSMutableArray<NSNumber *> *haltKinds = [NSMutableArray array];

    double cumulative = 0.0;
    for (NSUInteger leg = 0; leg + 1 < self.stops.count; leg++) {
        LSRouteStop *from = self.stops[leg];
        LSRouteStop *to = self.stops[leg + 1];
        if (!CLLocationCoordinate2DIsValid(from.coordinate) || !CLLocationCoordinate2DIsValid(to.coordinate)) {
            if (error) *error = @"A route stop has an invalid coordinate.";
            return nil;
        }

        NSMutableArray<CLLocation *> *legPoints = [NSMutableArray array];
        NSArray<CLLocation *> *explicit = (leg < self.legCoordinates.count) ? self.legCoordinates[leg] : nil;
        if (explicit.count >= 2) {
            CLLocation *firstExplicit = explicit.firstObject;
            CLLocation *fromLocation = [[CLLocation alloc] initWithLatitude:from.coordinate.latitude longitude:from.coordinate.longitude];
            if ([firstExplicit distanceFromLocation:fromLocation] > 2.0) {
                [legPoints addObject:fromLocation];
            }
            for (CLLocation *point in explicit) {
                if (!point || !CLLocationCoordinate2DIsValid(point.coordinate)) continue;
                CLLocation *last = legPoints.lastObject;
                if (!last || [last distanceFromLocation:point] >= 0.5) {
                    [legPoints addObject:point];
                }
            }
            CLLocation *toLocation = [[CLLocation alloc] initWithLatitude:to.coordinate.latitude longitude:to.coordinate.longitude];
            if ([legPoints.lastObject distanceFromLocation:toLocation] > 2.0) {
                [legPoints addObject:toLocation];
            }
        } else {
            CLLocation *fromLocation = [[CLLocation alloc] initWithLatitude:from.coordinate.latitude longitude:from.coordinate.longitude];
            CLLocation *toLocation = [[CLLocation alloc] initWithLatitude:to.coordinate.latitude longitude:to.coordinate.longitude];
            double distance = [fromLocation distanceFromLocation:toLocation];
            NSUInteger steps = (NSUInteger)fmax(1.0, ceil(distance / 50.0));
            for (NSUInteger step = 0; step <= steps; step++) {
                double progress = (double)step / (double)steps;
                LSRouteCoordinate interp = LSRouteInterpolate((LSRouteCoordinate){from.coordinate.latitude, from.coordinate.longitude},
                                                              (LSRouteCoordinate){to.coordinate.latitude, to.coordinate.longitude}, progress);
                CLLocationCoordinate2D coord = CLLocationCoordinate2DMake(interp.latitude, interp.longitude);
                [legPoints addObject:[[CLLocation alloc] initWithLatitude:coord.latitude longitude:coord.longitude]];
            }
        }

        if (legPoints.count < 2) {
            if (error) *error = @"A route leg has no usable path.";
            return nil;
        }

        if (leg > 0) {
            [stopDistances addObject:@(cumulative)];
            [stopDwells addObject:@(to.waitSeconds)];
        }

        BOOL isDrivingLeg = (to.pathType == LSRoutePathTypeDriving);
        for (NSUInteger i = 0; i < legPoints.count; i++) {
            CLLocation *point = legPoints[i];
            if (i > 0) {
                cumulative += [point distanceFromLocation:legPoints[i - 1]];
            }
            if (i > 0 && flat.count > 0 &&
                [((CLLocation *)flat.lastObject) distanceFromLocation:point] < 0.3) {
                continue;
            }
            [flat addObject:point];
        }

        [legEnds addObject:@(cumulative)];

        if (self.simulateTrafficLights && isDrivingLeg && self.roadData == nil) {
            double legStart = leg > 0 ? [legEnds[leg - 1] doubleValue] : 0.0;
            double legLength = cumulative - legStart;
            double at = legStart + 300.0;
            while (at < cumulative - 80.0 && haltDistances.count < 128) {
                [haltDistances addObject:@(at)];
                [haltKinds addObject:@(LSMotionHaltLight)];
                at += fmax(320.0, fmin(700.0, legLength / fmax(1.0, floor(legLength / 450.0))));
            }
        }
    }

    NSUInteger count = flat.count;
    if (count < 2 || cumulative <= 1.0) {
        if (error) *error = @"The route is too short to play.";
        return nil;
    }

    double *cumulativeArray = (double *)calloc(count, sizeof(double));
    double *lats = (double *)calloc(count, sizeof(double));
    double *lons = (double *)calloc(count, sizeof(double));
    double *radii = (double *)calloc(count, sizeof(double));
    if (!cumulativeArray || !lats || !lons || !radii) {
        free(cumulativeArray); free(lats); free(lons); free(radii);
        if (error) *error = @"Out of memory building the route.";
        return nil;
    }
    for (NSUInteger i = 0; i < count; i++) {
        CLLocation *point = flat[i];
        lats[i] = point.coordinate.latitude;
        lons[i] = point.coordinate.longitude;
        if (i > 0) cumulativeArray[i] = cumulativeArray[i - 1] + [point distanceFromLocation:flat[i - 1]];
    }
    LSRouteCornerRadii(lats, lons, cumulativeArray, count, 25.0, radii);
    free(lats); free(lons);

    NSUInteger legCount = legEnds.count;
    LSMotionLeg *legs = (LSMotionLeg *)calloc(legCount, sizeof(LSMotionLeg));
    double *ends = (double *)calloc(legCount, sizeof(double));
    double *ownKmh = (double *)calloc(legCount, sizeof(double));
    unsigned long *paths = (unsigned long *)calloc(legCount, sizeof(unsigned long));
    if (!legs || !ends || !ownKmh || !paths) {
        free(cumulativeArray); free(radii); free(legs); free(ends); free(ownKmh); free(paths);
        if (error) *error = @"Out of memory building the route.";
        return nil;
    }
    for (NSUInteger i = 0; i < legCount; i++) {
        ends[i] = [legEnds[i] doubleValue];
        LSRouteStop *arriving = self.stops[i + 1];
        ownKmh[i] = arriving.speedKmh > 0.0 ? arriving.speedKmh : NAN;
        paths[i] = (unsigned long)(arriving.pathType == LSRoutePathTypeDirect ? 0 : (arriving.pathType + 1));
    }
    LSMotionKind routeKind = LSMotionKindForKmh(self.routeSpeedKmh > 0.0 ? self.routeSpeedKmh : 50.0);
    LSMotionFillLegs(legs, legCount, ends, ownKmh, paths, routeKind, (int)self.motionProfile);
    free(ends); free(ownKmh); free(paths);


    // Real road limits, lights, signs and tunnels from the ported LSRoadData engine.
    NSData *limitEndData = [NSData data];
    NSData *limitSpeedData = [NSData data];
    NSData *slowStartData = [NSData data];
    NSData *slowEndData = [NSData data];
    NSData *slowSpeedData = [NSData data];
    NSMutableArray<NSValue *> *tunnels = [NSMutableArray array];
    LSRoadData *road = self.roadData;
    if (road) {
        if (self.followsLimits) {
            NSUInteger limitCount = road.limits.length / sizeof(LSRoadLimit);
            const LSRoadLimit *limits = (const LSRoadLimit *)road.limits.bytes;
            NSMutableArray *endsArr = [NSMutableArray arrayWithCapacity:limitCount];
            NSMutableArray *speedsArr = [NSMutableArray arrayWithCapacity:limitCount];
            for (NSUInteger i = 0; i < limitCount && i < 512; i++) {
                if (!isfinite(limits[i].kmh) || limits[i].kmh <= 0.0) continue;
                [endsArr addObject:@(fmin(cumulative, limits[i].end))];
                [speedsArr addObject:@(limits[i].kmh / 3.6)];
            }
            NSUInteger n = endsArr.count;
            double *le = (double *)calloc(fmax(1, n), sizeof(double));
            double *ls = (double *)calloc(fmax(1, n), sizeof(double));
            for (NSUInteger i = 0; i < n; i++) { le[i] = [endsArr[i] doubleValue]; ls[i] = [speedsArr[i] doubleValue]; }
            limitEndData = [NSData dataWithBytes:le length:n * sizeof(double)];
            limitSpeedData = [NSData dataWithBytes:ls length:n * sizeof(double)];
            free(le); free(ls);
            for (NSUInteger i = 0; i < legCount; i++) {
                if (self.stops[i + 1].pathType == LSRoutePathTypeDriving) legs[i].followsLimits = true;
            }
        }
        if (self.stopsAtLights) {
            NSUInteger markCount = road.marks.length / sizeof(LSRoadMark);
            const LSRoadMark *marks = (const LSRoadMark *)road.marks.bytes;
            for (NSUInteger i = 0; i < markCount && haltDistances.count < 256; i++) {
                double at = marks[i].at;
                if (at <= 0.0 || at >= cumulative) continue;
                BOOL duplicate = NO;
                for (NSNumber *existing in haltDistances) {
                    if (fabs(existing.doubleValue - at) < 8.0) { duplicate = YES; break; }
                }
                if (!duplicate) {
                    [haltDistances addObject:@(at)];
                    [haltKinds addObject:@(marks[i].kind)];
                }
            }
        }
        NSUInteger tunnelCount = road.tunnels.length / sizeof(LSRoadTunnel);
        const LSRoadTunnel *roadTunnels = (const LSRoadTunnel *)road.tunnels.bytes;
        for (NSUInteger i = 0; i < tunnelCount; i++) {
            NSUInteger start = (NSUInteger)fmax(0.0, roadTunnels[i].start);
            NSUInteger length = (NSUInteger)fmax(0.0, roadTunnels[i].end - roadTunnels[i].start);
            if (length > 0) [tunnels addObject:[NSValue valueWithRange:NSMakeRange(start, MIN((NSUInteger)cumulative - start, length))]];
        }
    }

    // Garage ramps and drive-thru creeping from place-type manoeuvres.
    NSMutableArray *slowStarts = [NSMutableArray array], *slowEnds = [NSMutableArray array], *slowSpeeds = [NSMutableArray array];
    for (NSUInteger i = 1; i < self.stops.count; i++) {
        LSRouteStop *stop = self.stops[i];
        NSUInteger legIndex = i - 1;
        double legStart = legIndex > 0 ? [legEnds[legIndex - 1] doubleValue] : 0.0;
        double legEnd = [legEnds[legIndex] doubleValue];
        double legLength = legEnd - legStart;
        if (legLength < 10.0) continue;
        if (stop.placeType == LSStopPlaceTypeParkingGarage) {
            double span = fmin(legLength * 0.45, 120.0 + stop.garageFloor * 12.0);
            [slowStarts addObject:@(legEnd - span)];
            [slowEnds addObject:@(legEnd)];
            [slowSpeeds addObject:@(2.0)];
        } else if (stop.placeType == LSStopPlaceTypeDriveThru) {
            [slowStarts addObject:@(legStart + legLength * 0.5)];
            [slowEnds addObject:@(legEnd)];
            [slowSpeeds addObject:@(1.5)];
        }
    }
    if (slowStarts.count > 0 && slowStarts.count == slowEnds.count) {
        NSUInteger n = slowStarts.count;
        double *ss = (double *)calloc(n, sizeof(double)), *se = (double *)calloc(n, sizeof(double)), *sp = (double *)calloc(n, sizeof(double));
        for (NSUInteger i = 0; i < n; i++) {
            ss[i] = [slowStarts[i] doubleValue];
            se[i] = [slowEnds[i] doubleValue];
            sp[i] = [slowSpeeds[i] doubleValue];
        }
        slowStartData = [NSData dataWithBytes:ss length:n * sizeof(double)];
        slowEndData = [NSData dataWithBytes:se length:n * sizeof(double)];
        slowSpeedData = [NSData dataWithBytes:sp length:n * sizeof(double)];
        free(ss); free(se); free(sp);
    }

    NSUInteger stopCount = stopDistances.count;
    double *stopDistanceArray = (double *)calloc(fmax(1, stopCount), sizeof(double));
    double *stopDwellArray = (double *)calloc(fmax(1, stopCount), sizeof(double));
    for (NSUInteger i = 0; i < stopCount; i++) {
        stopDistanceArray[i] = [stopDistances[i] doubleValue];
        stopDwellArray[i] = [stopDwells[i] doubleValue];
    }

    NSUInteger haltCount = haltDistances.count; // Includes real-road marks added above.
    double *haltDistanceArray = (double *)calloc(fmax(1, haltCount), sizeof(double));
    double *haltWaitArray = (double *)calloc(fmax(1, haltCount), sizeof(double));
    if (haltCount > 0) {
        int *haltKindArray = (int *)calloc(haltCount, sizeof(int));
        if (haltKindArray) {
            for (NSUInteger i = 0; i < haltCount; i++) {
                haltDistanceArray[i] = [haltDistances[i] doubleValue];
                haltKindArray[i] = [haltKinds[i] intValue];
            }
            LSMotionFillHalts(haltWaitArray, haltCount, haltDistanceArray, (const int *)haltKindArray, self.variationSeed);
            free(haltKindArray);
        }
    }

    // Recorded pace: derive per-segment speed from recorded timestamps when available.
    NSData *recordedSpeedData = nil;
    if (self.useRecordedPace && self.recordedTimes.count == count && count > 1) {
        double *speeds = (double *)calloc(count, sizeof(double));
        if (speeds) {
            speeds[0] = NAN;
            for (NSUInteger i = 1; i < count; i++) {
                double dt = [self.recordedTimes[i] doubleValue] - [self.recordedTimes[i - 1] doubleValue];
                double ds = cumulativeArray[i] - cumulativeArray[i - 1];
                speeds[i] = dt > 0.01 ? ds / dt : NAN;
            }
            recordedSpeedData = [NSData dataWithBytes:speeds length:count * sizeof(double)];
            free(speeds);
        }
    }

    LSMotionPath *path = [[LSMotionPath alloc] init];
    path.points = [flat copy];
    path.count = count;
    path.totalDistance = cumulative;
    path.stopCount = stopCount;
    path.legCount = legCount;
    path.haltCount = haltCount;
    path.cumulativeData = [NSData dataWithBytes:cumulativeArray length:count * sizeof(double)];
    path.cornerRadiusData = [NSData dataWithBytes:radii length:count * sizeof(double)];
    path.stopDistanceData = [NSData dataWithBytes:stopDistanceArray length:fmax(1, stopCount) * sizeof(double)];
    path.stopDwellData = [NSData dataWithBytes:stopDwellArray length:fmax(1, stopCount) * sizeof(double)];
    path.legsData = [NSData dataWithBytes:legs length:legCount * sizeof(LSMotionLeg)];
    path.recordedSpeedData = recordedSpeedData;
    path.haltDistanceData = [NSData dataWithBytes:haltDistanceArray length:fmax(1, haltCount) * sizeof(double)];
    path.haltWaitData = [NSData dataWithBytes:haltWaitArray length:fmax(1, haltCount) * sizeof(double)];
    path.limitEndData = limitEndData;
    path.limitSpeedData = limitSpeedData;
    path.slowStartData = slowStartData;
    path.slowEndData = slowEndData;
    path.slowSpeedData = slowSpeedData;
    path.tunnels = [tunnels copy];

    free(cumulativeArray); free(radii); free(legs);
    free(stopDistanceArray); free(stopDwellArray);
    free(haltDistanceArray); free(haltWaitArray);
    return path;
}

- (LSMotionParams)motionParamsForPath:(LSMotionPath *)path {
    LSMotionParams params;
    memset(&params, 0, sizeof(params));
    params.cruiseSpeed = (self.routeSpeedKmh > 0.0 ? self.routeSpeedKmh : 50.0) / 3.6;
    params.defaultDwell = fmax(0.0, self.defaultDwell);
    params.smooth = self.smoothMotion;
    params.substep = 0.1;
    params.variation = self.useRecordedPace ? 0.0 : LSMotionVariationForLevel((int)self.speedVariationLevel);
    params.variationLength = 100.0;
    params.variationSeed = self.variationSeed;
    params.useRecordedPace = self.useRecordedPace;
    params.paceMultiplier = 1.0;
    LSMotionApplyPhysics(&params, LSMotionKindForKmh(self.routeSpeedKmh > 0.0 ? self.routeSpeedKmh : 50.0),
                         (int)self.motionProfile);
    (void)path;
    return params;
}

- (double)estimatedDurationForPath:(LSMotionPath *)path params:(LSMotionParams)params {
    if (!path) return NAN;
    LSMotionRoute mr = [path motionRoute];
    return LSMotionEstimateDuration(&mr, &params, 0.2, 86400.0 * 7.0);
}

- (double)recommendedSpeedKmhForFinishInMinutes:(double)minutes path:(LSMotionPath *)path {
    if (minutes <= 0.0 || !path) return self.routeSpeedKmh;
    LSMotionParams params = [self motionParamsForPath:path];
    double current = [self estimatedDurationForPath:path params:params];
    if (!isfinite(current) || current <= 0.0) return self.routeSpeedKmh;
    double ratio = current / (minutes * 60.0);
    double suggested = self.routeSpeedKmh * ratio;
    return fmax(1.0, fmin(500.0, suggested));
}

#pragma mark - Archive

- (NSDictionary *)archiveRepresentation {
    NSMutableArray *stops = [NSMutableArray arrayWithCapacity:self.stops.count];
    for (LSRouteStop *stop in self.stops) {
        [stops addObject:[stop dictionaryRepresentation]];
    }
    NSMutableArray *legs = [NSMutableArray array];
    for (NSArray<CLLocation *> *leg in self.legCoordinates) {
        NSMutableArray *pair = [NSMutableArray arrayWithCapacity:leg.count];
        for (CLLocation *location in leg) {
            [pair addObject:@[@(location.coordinate.latitude), @(location.coordinate.longitude)]];
        }
        [legs addObject:pair];
    }
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    dict[@"version"] = @1;
    dict[@"name"] = self.name;
    dict[@"stops"] = stops;
    if (legs.count > 0) dict[@"legs"] = legs;
    dict[@"speed"] = @(self.routeSpeedKmh);
    dict[@"profile"] = @(self.motionProfile);
    dict[@"smooth"] = @(self.smoothMotion);
    dict[@"variation"] = @(self.speedVariationLevel);
    dict[@"dwell"] = @(self.defaultDwell);
    dict[@"lights"] = @(self.simulateTrafficLights);
    dict[@"recordedPace"] = @(self.useRecordedPace);
    dict[@"finishIn"] = @(self.finishInMinutes);
    dict[@"seed"] = @(self.variationSeed);
    dict[@"followsLimits"] = @(self.followsLimits);
    dict[@"stopsAtLights"] = @(self.stopsAtLights);
    dict[@"signalLossInTunnels"] = @(self.signalLossInTunnels);
    if (self.roadData) dict[@"road"] = [self.roadData dictionaryRepresentation];
    if (self.recordedTimes.count > 0) dict[@"times"] = self.recordedTimes;
    return [dict copy];
}

+ (nullable instancetype)planFromArchive:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]]) return nil;
    NSArray *stopsArchive = dictionary[@"stops"];
    if (![stopsArchive isKindOfClass:[NSArray class]] || stopsArchive.count < 2) return nil;
    NSMutableArray<LSRouteStop *> *stops = [NSMutableArray arrayWithCapacity:stopsArchive.count];
    for (NSDictionary *dict in stopsArchive) {
        LSRouteStop *stop = [LSRouteStop stopFromDictionary:dict];
        if (!stop) return nil;
        [stops addObject:stop];
    }
    LSRoutePlan *plan = [[LSRoutePlan alloc] initWithStart:stops[0].coordinate destination:stops.lastObject.coordinate];
    plan.stops = [stops copy];
    plan.name = [dictionary[@"name"] isKindOfClass:[NSString class]] ? dictionary[@"name"] : @"Route";
    if ([dictionary[@"speed"] respondsToSelector:@selector(doubleValue)]) plan.routeSpeedKmh = [dictionary[@"speed"] doubleValue];
    if ([dictionary[@"profile"] respondsToSelector:@selector(integerValue)]) plan.motionProfile = (LSRouteMotionProfile)[dictionary[@"profile"] integerValue];
    if ([dictionary[@"smooth"] respondsToSelector:@selector(boolValue)]) plan.smoothMotion = [dictionary[@"smooth"] boolValue];
    if ([dictionary[@"variation"] respondsToSelector:@selector(integerValue)]) plan.speedVariationLevel = [dictionary[@"variation"] integerValue];
    if ([dictionary[@"dwell"] respondsToSelector:@selector(doubleValue)]) plan.defaultDwell = [dictionary[@"dwell"] doubleValue];
    if ([dictionary[@"lights"] respondsToSelector:@selector(boolValue)]) plan.simulateTrafficLights = [dictionary[@"lights"] boolValue];
    if ([dictionary[@"recordedPace"] respondsToSelector:@selector(boolValue)]) plan.useRecordedPace = [dictionary[@"recordedPace"] boolValue];
    if ([dictionary[@"finishIn"] respondsToSelector:@selector(doubleValue)]) plan.finishInMinutes = [dictionary[@"finishIn"] doubleValue];
    if ([dictionary[@"seed"] respondsToSelector:@selector(unsignedIntValue)]) plan.variationSeed = [dictionary[@"seed"] unsignedIntValue];
    if ([dictionary[@"followsLimits"] respondsToSelector:@selector(boolValue)]) plan.followsLimits = [dictionary[@"followsLimits"] boolValue];
    if ([dictionary[@"stopsAtLights"] respondsToSelector:@selector(boolValue)]) plan.stopsAtLights = [dictionary[@"stopsAtLights"] boolValue];
    if ([dictionary[@"signalLossInTunnels"] respondsToSelector:@selector(boolValue)]) plan.signalLossInTunnels = [dictionary[@"signalLossInTunnels"] boolValue];
    plan.roadData = [LSRoadData dataFromDictionary:dictionary[@"road"]];
    if ([dictionary[@"times"] isKindOfClass:[NSArray class]]) plan.recordedTimes = dictionary[@"times"];
    NSArray *legsArchive = dictionary[@"legs"];
    if ([legsArchive isKindOfClass:[NSArray class]]) {
        NSMutableArray *legs = [NSMutableArray array];
        for (NSArray *pair in legsArchive) {
            if (![pair isKindOfClass:[NSArray class]]) continue;
            NSMutableArray<CLLocation *> *points = [NSMutableArray arrayWithCapacity:pair.count];
            for (NSArray *coord in pair) {
                if (![coord isKindOfClass:[NSArray class]] || coord.count < 2) continue;
                CLLocationCoordinate2D c = CLLocationCoordinate2DMake([coord[0] doubleValue], [coord[1] doubleValue]);
                if (CLLocationCoordinate2DIsValid(c)) {
                    [points addObject:[[CLLocation alloc] initWithLatitude:c.latitude longitude:c.longitude]];
                }
            }
            [legs addObject:[points copy]];
        }
        plan.legCoordinates = [legs copy];
    }
    return plan;
}

#pragma mark - Track import / export

+ (nullable instancetype)planFromTrack:(LSTrack *)track {
    if (!track || track.count < 2) return nil;
    const LSTrackPoint *points = track.points;
    CLLocationCoordinate2D start = CLLocationCoordinate2DMake(points[0].latitude, points[0].longitude);
    CLLocationCoordinate2D end = CLLocationCoordinate2DMake(points[track.count - 1].latitude, points[track.count - 1].longitude);
    if (!CLLocationCoordinate2DIsValid(start) || !CLLocationCoordinate2DIsValid(end)) return nil;
    LSRoutePlan *plan = [[LSRoutePlan alloc] initWithStart:start destination:end];
    plan.name = track.name.length > 0 ? track.name : @"Imported Track";
    NSMutableArray<CLLocation *> *locations = [NSMutableArray arrayWithCapacity:track.count];
    NSMutableArray<NSNumber *> *times = [NSMutableArray arrayWithCapacity:track.count];
    for (NSUInteger i = 0; i < track.count; i++) {
        [locations addObject:[[CLLocation alloc] initWithLatitude:points[i].latitude
                                                       longitude:points[i].longitude]];
        [times addObject:@(isfinite(points[i].time) ? points[i].time : 0.0)];
    }
    plan.legCoordinates = @[[locations copy]];
    plan.recordedTimes = [times copy];
    plan.useRecordedPace = track.hasTimes;
    if ([track.activity isEqualToString:@"walking"]) plan.routeSpeedKmh = 5.0;
    else if ([track.activity isEqualToString:@"running"]) plan.routeSpeedKmh = 12.0;
    else if ([track.activity isEqualToString:@"cycling"]) plan.routeSpeedKmh = 15.0;
    else plan.routeSpeedKmh = 50.0;
    return plan;
}

- (nullable NSData *)trackDataForFormat:(NSInteger)format {
    NSString *error = nil;
    LSMotionPath *path = [self buildMotionPathWithError:&error];
    if (!path) return nil;
    LSMotionRoute mr = [path motionRoute];
    LSMotionParams params = [self motionParamsForPath:path];
    double duration = [self estimatedDurationForPath:path params:params];
    if (!isfinite(duration) || duration <= 0.0) return nil;

    NSUInteger maximum = 50000;
    NSUInteger steps = (NSUInteger)fmin((double)maximum, ceil(duration) + 1.0);
    LSTrackPoint *trackPoints = (LSTrackPoint *)calloc(fmax(1, steps), sizeof(LSTrackPoint));
    if (!trackPoints) return nil;
    LSMotionState state;
    LSMotionReset(&state);
    double startTime = [[NSDate date] timeIntervalSince1970];
    NSUInteger written = 0;
    for (NSUInteger i = 0; i < steps; i++) {
        if (state.finished) break;
        LSMotionStep(&mr, &params, &state, 1.0);
        CLLocationDirection heading = -1.0;
        CLLocationCoordinate2D coord = [path coordinateAtDistance:state.covered heading:&heading];
        if (!CLLocationCoordinate2DIsValid(coord)) break;
        trackPoints[written].time = startTime + (double)i;
        trackPoints[written].latitude = coord.latitude;
        trackPoints[written].longitude = coord.longitude;
        trackPoints[written].altitude = 0.0;
        trackPoints[written].distance = state.covered;
        trackPoints[written].speed = state.speed;
        written++;
    }
    NSData *result = nil;
    if (written >= 2) {
        NSString *activity = self.routeSpeedKmh <= 7.0 ? @"walking" :
                             (self.routeSpeedKmh <= 14.0 ? @"running" :
                             (self.routeSpeedKmh <= 25.0 ? @"cycling" : @"driving"));
        if (format == 1) result = [LSTrackIO TCXDataForPoints:trackPoints count:written name:self.name activity:activity];
        else if (format == 2) result = [LSTrackIO FITDataForPoints:trackPoints count:written activity:activity];
        else result = [LSTrackIO GPXDataForPoints:trackPoints count:written name:self.name activity:activity];
    }
    free(trackPoints);
    return result;
}

@end
