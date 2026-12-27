// LSpoof+ v2.5 — Multi-schedule store with start/stop/daily-repeat support.
#import "LSScheduler.h"

static NSString * const kLSSuiteName = @"com.locationspoofer.dylib";
static NSString * const kLSScheduleKey = @"LSPlusSchedule";
static NSString * const kLSSchedulesKey = @"LSPlusSchedules";
static const NSTimeInterval kLSLateRouteTolerance = 15.0 * 60.0;

NSNotificationName const LSSchedulerDidChangeNotification = @"LSSchedulerDidChangeNotification";

@interface LSSchedule ()
@property (nonatomic, copy) NSString *identifier;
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
                routeArchive:(nullable NSDictionary *)routeArchive
                       start:(NSDate *)start
                         end:(nullable NSDate *)end
                repeatsDaily:(BOOL)daily
                     started:(BOOL)started {
    return [self initWithIdentifier:[[NSUUID UUID] UUIDString]
                               kind:kind name:name coordinate:coordinate routeArchive:routeArchive
                              start:start end:end repeatsDaily:daily started:started];
}

- (instancetype)initWithIdentifier:(NSString *)identifier
                              kind:(LSScheduleKind)kind
                              name:(NSString *)name
                        coordinate:(CLLocationCoordinate2D)coordinate
                      routeArchive:(nullable NSDictionary *)routeArchive
                             start:(NSDate *)start
                               end:(nullable NSDate *)end
                      repeatsDaily:(BOOL)daily
                           started:(BOOL)started {
    self = [super init];
    if (self) {
        _identifier = [identifier copy] ?: [[NSUUID UUID] UUIDString];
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
    dict[@"identifier"] = self.identifier;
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
    NSString *identifier = [dictionary[@"identifier"] isKindOfClass:[NSString class]]
        ? dictionary[@"identifier"] : [[NSUUID UUID] UUIDString];
    return [[LSSchedule alloc] initWithIdentifier:identifier kind:kind name:name coordinate:coord
                                     routeArchive:route start:start end:end repeatsDaily:daily started:started];
}

@end

@interface LSScheduler ()
@property (nonatomic, strong) NSUserDefaults *defaults;
@property (nonatomic, strong) NSArray<LSSchedule *> *schedules;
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
        _schedules = @[];
    }
    return self;
}

- (nullable LSSchedule *)schedule {
    return self.schedules.firstObject;
}

- (void)activate {
    if (self.activated) return;
    self.activated = YES;
    NSMutableArray<LSSchedule *> *loaded = [NSMutableArray array];
    id storedArray = [self.defaults arrayForKey:kLSSchedulesKey];
    if ([storedArray isKindOfClass:[NSArray class]]) {
        for (id entry in storedArray) {
            LSSchedule *s = [LSSchedule scheduleFromDictionary:entry];
            if (s) [loaded addObject:s];
        }
    } else {
        // Migrate a legacy single-schedule store.
        NSDictionary *legacy = [self.defaults dictionaryForKey:kLSScheduleKey];
        LSSchedule *s = [LSSchedule scheduleFromDictionary:legacy];
        if (s) [loaded addObject:s];
    }
    self.schedules = [self sortedSchedules:loaded];
    [self handleTick];
    [self startTimer];
}

- (NSArray<LSSchedule *> *)sortedSchedules:(NSArray<LSSchedule *> *)input {
    return [input sortedArrayUsingComparator:^NSComparisonResult(LSSchedule *a, LSSchedule *b) {
        return [a.startDate compare:b.startDate];
    }];
}

- (void)startTimer {
    [self.timer invalidate];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(handleTick) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (void)persist {
    NSMutableArray<NSDictionary *> *entries = [NSMutableArray arrayWithCapacity:self.schedules.count];
    for (LSSchedule *s in self.schedules) [entries addObject:[s dictionaryRepresentation]];
    [self.defaults setObject:[entries copy] forKey:kLSSchedulesKey];
    [self.defaults removeObjectForKey:kLSScheduleKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:LSSchedulerDidChangeNotification object:self];
}

- (NSArray<LSSchedule *> *)upcomingSchedules {
    return self.schedules;
}

- (nullable LSSchedule *)scheduleWithIdentifier:(NSString *)identifier {
    for (LSSchedule *s in self.schedules) {
        if ([s.identifier isEqualToString:identifier]) return s;
    }
    return nil;
}

- (BOOL)addLocationScheduleWithName:(NSString *)name
                         coordinate:(CLLocationCoordinate2D)coordinate
                              start:(NSDate *)start
                                end:(nullable NSDate *)end
                       repeatsDaily:(BOOL)daily {
    if (!CLLocationCoordinate2DIsValid(coordinate) || !start) return NO;
    if (end && [end compare:start] != NSOrderedDescending) return NO;
    LSSchedule *s = [[LSSchedule alloc] initWithKind:LSScheduleKindLocation name:name
                                         coordinate:coordinate routeArchive:nil start:start end:end
                                        repeatsDaily:daily started:NO];
    self.schedules = [self sortedSchedules:[self.schedules arrayByAddingObject:s]];
    [self persist];
    [self handleTick];
    return YES;
}

- (BOOL)addRouteScheduleWithName:(NSString *)name
                        archive:(NSDictionary *)archive
                          start:(NSDate *)start
                            end:(nullable NSDate *)end
                   repeatsDaily:(BOOL)daily {
    if (![archive isKindOfClass:[NSDictionary class]] || !start) return NO;
    if (end && [end compare:start] != NSOrderedDescending) return NO;
    LSSchedule *s = [[LSSchedule alloc] initWithKind:LSScheduleKindRoute name:name
                                         coordinate:kCLLocationCoordinate2DInvalid routeArchive:archive
                                               start:start end:end repeatsDaily:daily started:NO];
    self.schedules = [self sortedSchedules:[self.schedules arrayByAddingObject:s]];
    [self persist];
    [self handleTick];
    return YES;
}

- (BOOL)updateScheduleWithIdentifier:(NSString *)identifier
                                name:(nullable NSString *)name
                               start:(NSDate *)start
                                 end:(nullable NSDate *)end
                        repeatsDaily:(BOOL)daily {
    LSSchedule *existing = [self scheduleWithIdentifier:identifier];
    if (!existing || !start) return NO;
    if (end && [end compare:start] != NSOrderedDescending) return NO;
    LSSchedule *updated = [[LSSchedule alloc] initWithIdentifier:existing.identifier
                                                            kind:existing.kind
                                                            name:name.length > 0 ? name : existing.name
                                                      coordinate:existing.coordinate
                                                    routeArchive:existing.routeArchive
                                                           start:start end:end
                                                  repeatsDaily:daily started:NO];
    NSMutableArray<LSSchedule *> *next = [self.schedules mutableCopy];
    [next replaceObjectAtIndex:[next indexOfObject:existing] withObject:updated];
    self.schedules = [self sortedSchedules:next];
    [self persist];
    [self handleTick];
    return YES;
}

- (void)cancelScheduleWithIdentifier:(NSString *)identifier {
    NSMutableArray<LSSchedule *> *next = [self.schedules mutableCopy];
    [next filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(LSSchedule *s, NSDictionary *bindings) {
        (void)bindings;
        return ![s.identifier isEqualToString:identifier];
    }]];
    if (next.count == self.schedules.count) return;
    // If a running schedule is deleted, stop spoofing.
    LSSchedule *removed = nil;
    for (LSSchedule *s in self.schedules) {
        if ([s.identifier isEqualToString:identifier]) { removed = s; break; }
    }
    if (removed.started && self.actionHandler) self.actionHandler(removed, NO);
    self.schedules = next;
    [self persist];
}

- (BOOL)scheduleLocationWithName:(NSString *)name
                      coordinate:(CLLocationCoordinate2D)coordinate
                           start:(NSDate *)start
                             end:(nullable NSDate *)end
                    repeatsDaily:(BOOL)daily {
    return [self addLocationScheduleWithName:name coordinate:coordinate start:start end:end repeatsDaily:daily];
}

- (BOOL)scheduleRouteWithName:(NSString *)name
                        archive:(NSDictionary *)archive
                          start:(NSDate *)start
                            end:(nullable NSDate *)end
                   repeatsDaily:(BOOL)daily {
    return [self addRouteScheduleWithName:name archive:archive start:start end:end repeatsDaily:daily];
}

- (void)cancel {
    NSArray<LSSchedule *> *previous = self.schedules;
    self.schedules = @[];
    for (LSSchedule *s in previous) {
        if (s.started && self.actionHandler) self.actionHandler(s, NO);
    }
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

- (LSSchedule *)copySchedule:(LSSchedule *)s
                       start:(NSDate *)start
                         end:(nullable NSDate *)end
                     started:(BOOL)started {
    return [[LSSchedule alloc] initWithIdentifier:s.identifier kind:s.kind name:s.name
                                       coordinate:s.coordinate routeArchive:s.routeArchive
                                            start:start end:end repeatsDaily:s.repeatsDaily started:started];
}

- (void)fireStartForSchedule:(LSSchedule *)s {
    void (^handler)(LSSchedule *, BOOL) = self.actionHandler;
    if (handler) handler(s, YES);
}

- (void)fireStopForSchedule:(LSSchedule *)s {
    void (^handler)(LSSchedule *, BOOL) = self.actionHandler;
    if (handler) handler(s, NO);
}

- (void)handleTick {
    NSMutableArray<LSSchedule *> *next = [self.schedules mutableCopy];
    BOOL changed = NO;
    NSDate *now = [NSDate date];
    for (NSInteger i = (NSInteger)next.count - 1; i >= 0; i--) {
        LSSchedule *s = next[(NSUInteger)i];
        if (!s.started) {
            if ([s.startDate compare:now] == NSOrderedDescending) continue;
            NSTimeInterval late = [now timeIntervalSinceDate:s.startDate];
            if (late > kLSLateRouteTolerance) {
                if (s.repeatsDaily) {
                    NSDate *nextStart = [self nextDailyOccurrenceForDate:s.startDate afterDate:now];
                    NSDate *nextEnd = s.endDate ? [self nextDailyOccurrenceForDate:s.endDate afterDate:nextStart] : nil;
                    next[(NSUInteger)i] = [self copySchedule:s start:nextStart end:nextEnd started:NO];
                } else {
                    if (s.kind == LSScheduleKindRoute) {
                        self.notice = [NSString stringWithFormat:@"Scheduled route “%@” was missed (more than 15 min late).", s.name];
                    }
                    [next removeObjectAtIndex:(NSUInteger)i];
                }
                changed = YES;
                continue;
            }
            LSSchedule *started = [self copySchedule:s start:s.startDate end:s.endDate started:YES];
            next[(NSUInteger)i] = started;
            changed = YES;
            [self fireStartForSchedule:started];
        } else if (s.endDate && [s.endDate compare:now] != NSOrderedDescending) {
            [self fireStopForSchedule:s];
            if (s.repeatsDaily) {
                NSDate *nextStart = [self nextDailyOccurrenceForDate:s.startDate afterDate:now];
                NSDate *nextEnd = s.endDate ? [self nextDailyOccurrenceForDate:s.endDate afterDate:nextStart] : nil;
                next[(NSUInteger)i] = [self copySchedule:s start:nextStart end:nextEnd started:NO];
            } else {
                [next removeObjectAtIndex:(NSUInteger)i];
            }
            changed = YES;
        }
    }
    if (changed) {
        self.schedules = [self sortedSchedules:next];
        [self persist];
    }
}

@end
