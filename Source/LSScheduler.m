// LSpoof+ v2.0 — Start/stop/daily-repeat schedules.
#import "LSScheduler.h"

static NSString * const kLSSuiteName = @"com.locationspoofer.dylib";
static NSString * const kLSScheduleKey = @"LSPlusSchedule";
static const NSTimeInterval kLSLateRouteTolerance = 15.0 * 60.0;

NSNotificationName const LSSchedulerDidChangeNotification = @"LSSchedulerDidChangeNotification";

@interface LSSchedule ()
@property (nonatomic, assign) LSScheduleKind kind;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, copy, nullable) NSDictionary *routeArchive;
@property (nonatomic, strong) NSDate *startDate;
@property (nonatomic, strong, nullable) NSDate *endDate;
@property (nonatomic, assign) BOOL repeatsDaily;
@property (nonatomic, assign) BOOL started;
@end

@implementation LSSchedule

- (instancetype)initWithKind:(LSScheduleKind)kind
                        name:(NSString *)name
                  coordinate:(CLLocationCoordinate2D)coordinate
                routeArchive:(NSDictionary *)routeArchive
                       start:(NSDate *)start
                         end:(nullable NSDate *)end
                repeatsDaily:(BOOL)daily
                     started:(BOOL)started {
    self = [super init];
    if (self) {
        _kind = kind;
        _name = [name copy] ?: @"Location";
        _coordinate = coordinate;
        _routeArchive = [routeArchive copy];
        _startDate = start ?: [NSDate date];
        _endDate = [end copy];
        _repeatsDaily = daily;
        _started = started;
    }
    return self;
}

- (NSString *)summary {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateStyle = NSDateFormatterShortStyle;
    formatter.timeStyle = NSDateFormatterShortStyle;
    NSString *startText = [formatter stringFromDate:self.startDate] ?: @"later";
    if (self.started) {
        if (self.endDate) {
            return [NSString stringWithFormat:@"%@ running · stops at %@", self.name,
                    [formatter stringFromDate:self.endDate] ?: @"set time"];
        }
        return [NSString stringWithFormat:@"%@ running", self.name];
    }
    if (self.endDate) {
        return [NSString stringWithFormat:@"%@ at %@, stops at %@%@", self.name, startText,
                [formatter stringFromDate:self.endDate] ?: @"set time",
                self.repeatsDaily ? @", daily" : @""];
    }
    return [NSString stringWithFormat:@"%@ at %@%@", self.name, startText,
            self.repeatsDaily ? @", daily" : @""];
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    dict[@"kind"] = @(self.kind);
    dict[@"name"] = self.name;
    dict[@"latitude"] = @(self.coordinate.latitude);
    dict[@"longitude"] = @(self.coordinate.longitude);
    dict[@"start"] = @(self.startDate.timeIntervalSince1970);
    dict[@"repeatsDaily"] = @(self.repeatsDaily);
    dict[@"started"] = @(self.started);
    if (self.routeArchive) dict[@"route"] = self.routeArchive;
    if (self.endDate) dict[@"end"] = @(self.endDate.timeIntervalSince1970);
    return [dict copy];
}

+ (nullable instancetype)scheduleFromDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]]) return nil;
    id startVal = dictionary[@"start"];
    if (![startVal respondsToSelector:@selector(doubleValue)]) return nil;
    NSDate *start = [NSDate dateWithTimeIntervalSince1970:[startVal doubleValue]];
    NSDate *end = nil;
    if ([dictionary[@"end"] respondsToSelector:@selector(doubleValue)]) {
        end = [NSDate dateWithTimeIntervalSince1970:[dictionary[@"end"] doubleValue]];
    }
    NSString *name = [dictionary[@"name"] isKindOfClass:[NSString class]] ? dictionary[@"name"] : @"Location";
    CLLocationCoordinate2D coord = CLLocationCoordinate2DMake([dictionary[@"latitude"] doubleValue],
                                                               [dictionary[@"longitude"] doubleValue]);
    NSDictionary *route = [dictionary[@"route"] isKindOfClass:[NSDictionary class]] ? dictionary[@"route"] : nil;
    LSScheduleKind kind = [dictionary[@"kind"] integerValue] == LSScheduleKindRoute ? LSScheduleKindRoute : LSScheduleKindLocation;
    BOOL daily = [dictionary[@"repeatsDaily"] boolValue];
    BOOL started = [dictionary[@"started"] boolValue];
    return [[LSSchedule alloc] initWithKind:kind name:name coordinate:coord routeArchive:route
                                      start:start end:end repeatsDaily:daily started:started];
}

@end

@interface LSScheduler ()
@property (nonatomic, strong) NSUserDefaults *defaults;
@property (nonatomic, strong, nullable) LSSchedule *schedule;
@property (nonatomic, strong, nullable) NSTimer *timer;
@property (nonatomic, copy, nullable) NSString *notice;
@property (nonatomic, assign) BOOL activated;
@end

@implementation LSScheduler

+ (instancetype)shared {
    static LSScheduler *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LSScheduler alloc] initPrivate];
    });
    return instance;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _defaults = [[NSUserDefaults alloc] initWithSuiteName:kLSSuiteName];
    }
    return self;
}

- (void)activate {
    if (self.activated) return;
    self.activated = YES;
    NSDictionary *stored = [self.defaults dictionaryForKey:kLSScheduleKey];
    if ([stored isKindOfClass:[NSDictionary class]]) {
        self.schedule = [LSSchedule scheduleFromDictionary:stored];
        [self reconcileScheduleOnActivation];
    }
    [self startTimer];
}

- (void)startTimer {
    [self.timer invalidate];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(handleTick) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (void)persist {
    if (self.schedule) {
        [self.defaults setObject:[self.schedule dictionaryRepresentation] forKey:kLSScheduleKey];
    } else {
        [self.defaults removeObjectForKey:kLSScheduleKey];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSSchedulerDidChangeNotification object:self];
}

- (BOOL)scheduleLocationWithName:(NSString *)name
                      coordinate:(CLLocationCoordinate2D)coordinate
                           start:(NSDate *)start
                             end:(nullable NSDate *)end
                    repeatsDaily:(BOOL)daily {
    if (!CLLocationCoordinate2DIsValid(coordinate) || !start) return NO;
    if (end && [end compare:start] != NSOrderedDescending) return NO;
    self.schedule = [[LSSchedule alloc] initWithKind:LSScheduleKindLocation name:name
                                          coordinate:coordinate routeArchive:nil start:start end:end
                                        repeatsDaily:daily started:NO];
    [self persist];
    [self handleTick];
    return YES;
}

- (BOOL)scheduleRouteWithName:(NSString *)name
                        archive:(NSDictionary *)archive
                          start:(NSDate *)start
                            end:(nullable NSDate *)end
                   repeatsDaily:(BOOL)daily {
    if (![archive isKindOfClass:[NSDictionary class]] || !start) return NO;
    if (end && [end compare:start] != NSOrderedDescending) return NO;
    self.schedule = [[LSSchedule alloc] initWithKind:LSScheduleKindRoute name:name
                                          coordinate:kCLLocationCoordinate2DInvalid routeArchive:archive
                                               start:start end:end repeatsDaily:daily started:NO];
    [self persist];
    [self handleTick];
    return YES;
}

- (void)cancel {
    self.schedule = nil;
    [self persist];
}

- (nullable NSString *)takeNotice {
    NSString *notice = self.notice;
    self.notice = nil;
    return notice;
}

- (NSDate *)nextDailyOccurrenceForDate:(NSDate *)date afterDate:(NSDate *)after {
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDateComponents *components = [calendar components:NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond
                                               fromDate:date];
    NSDate *candidate = [calendar nextDateAfterDate:after matchingComponents:components
                                            options:NSCalendarMatchNextTime] ?: [after dateByAddingTimeInterval:86400.0];
    return candidate;
}

- (void)reconcileScheduleOnActivation {
    LSSchedule *s = self.schedule;
    if (!s) return;
    NSDate *now = [NSDate date];
    if (s.started) {
        if (s.endDate && [s.endDate compare:now] == NSOrderedAscending) {
            [self fireStop];
            if (s.repeatsDaily) {
                NSDate *nextStart = [self nextDailyOccurrenceForDate:s.startDate afterDate:now];
                NSDate *nextEnd = s.endDate ? [self nextDailyOccurrenceForDate:s.endDate afterDate:nextStart] : nil;
                LSSchedule *repeat = [[LSSchedule alloc] initWithKind:s.kind name:s.name coordinate:s.coordinate
                                                        routeArchive:s.routeArchive start:nextStart end:nextEnd
                                                        repeatsDaily:YES started:NO];
                self.schedule = repeat;
                [self persist];
            }
        }
        return;
    }
    if ([s.startDate compare:now] == NSOrderedDescending) return;
    NSTimeInterval late = [now timeIntervalSinceDate:s.startDate];
    if (late > kLSLateRouteTolerance && !s.repeatsDaily) {
        if (s.kind == LSScheduleKindRoute) {
            self.notice = [NSString stringWithFormat:@"Scheduled route “%@” was missed (more than 15 min late).", s.name];
        }
        [self cancel];
        return;
    }
    if (s.repeatsDaily && late > kLSLateRouteTolerance) {
        NSDate *nextStart = [self nextDailyOccurrenceForDate:s.startDate afterDate:now];
        NSDate *nextEnd = s.endDate ? [self nextDailyOccurrenceForDate:s.endDate afterDate:nextStart] : nil;
        self.schedule = [[LSSchedule alloc] initWithKind:s.kind name:s.name coordinate:s.coordinate
                                            routeArchive:s.routeArchive start:nextStart end:nextEnd
                                            repeatsDaily:YES started:NO];
        [self persist];
        return;
    }
    [self fireStart];
}

- (void)fireStart {
    LSSchedule *s = self.schedule;
    if (!s || s.started) return;
    LSSchedule *started = [[LSSchedule alloc] initWithKind:s.kind name:s.name coordinate:s.coordinate
                                              routeArchive:s.routeArchive start:s.startDate end:s.endDate
                                              repeatsDaily:s.repeatsDaily started:YES];
    self.schedule = started;
    [self persist];
    void (^handler)(LSSchedule *, BOOL) = self.actionHandler;
    if (handler) handler(started, YES);
}

- (void)fireStop {
    LSSchedule *s = self.schedule;
    if (!s || !s.started) return;
    void (^handler)(LSSchedule *, BOOL) = self.actionHandler;
    if (handler) handler(s, NO);
}

- (void)handleTick {
    LSSchedule *s = self.schedule;
    if (!s) return;
    NSDate *now = [NSDate date];
    if (!s.started) {
        if ([s.startDate compare:now] != NSOrderedDescending) {
            NSTimeInterval late = [now timeIntervalSinceDate:s.startDate];
            if (late > kLSLateRouteTolerance) {
                [self reconcileScheduleOnActivation];
            } else {
                [self fireStart];
            }
        }
        return;
    }
    if (s.endDate && [s.endDate compare:now] != NSOrderedDescending) {
        [self fireStop];
        if (s.repeatsDaily) {
            NSDate *nextStart = [self nextDailyOccurrenceForDate:s.startDate afterDate:now];
            NSDate *nextEnd = [self nextDailyOccurrenceForDate:s.endDate afterDate:nextStart];
            self.schedule = [[LSSchedule alloc] initWithKind:s.kind name:s.name coordinate:s.coordinate
                                                routeArchive:s.routeArchive start:nextStart end:nextEnd
                                                repeatsDaily:YES started:NO];
            [self persist];
        } else {
            [self cancel];
        }
    }
}

@end
