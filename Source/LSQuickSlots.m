// LSpoof+ v2.0 — Quick teleport slots, wander patterns, safe zone and diagnostics.
#import "LSQuickSlots.h"

static NSString * const kLSSuiteName = @"com.locationspoofer.dylib";
static NSString * const kLSQuickSlotsKey = @"LSPlusQuickSlots";
static NSString * const kLSWanderPatternKey = @"LSPlusWanderPattern";
static NSString * const kLSOrbitSpeedKey = @"LSPlusOrbitSpeedKmh";
static NSString * const kLSAutoReturnKey = @"LSPlusAutoReturnEnabled";
static NSString * const kLSSafeLatKey = @"LSPlusSafeLatitude";
static NSString * const kLSSafeLonKey = @"LSPlusSafeLongitude";
static NSString * const kLSSafeRadiusKey = @"LSPlusSafeRadiusMeters";
static NSString * const kLSAutoReturnBackgroundKey = @"LSPlusAutoReturnOnBackground";
static NSString * const kLSDiagnosticsEnabledKey = @"LSPlusDiagnosticsEnabled";
static const NSUInteger kLSMaxQuickSlots = 8;
static const NSUInteger kLSMaxDiagnosticFixes = 60;

NSNotificationName const LSQuickSlotsDidChangeNotification = @"LSQuickSlotsDidChangeNotification";
NSNotificationName const LSAutoReturnDidTriggerNotification = @"LSAutoReturnDidTriggerNotification";

@implementation LSQuickSlot

- (instancetype)initWithName:(NSString *)name
                  coordinate:(CLLocationCoordinate2D)coordinate
                  symbolName:(NSString *)symbolName
                  colorIndex:(NSInteger)colorIndex {
    self = [super init];
    if (self) {
        _name = [name copy] ?: @"Slot";
        _coordinate = coordinate;
        _symbolName = [symbolName copy] ?: @"mappin.circle.fill";
        _colorIndex = colorIndex;
        _createdAt = [NSDate date];
    }
    return self;
}

- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"name": self.name,
        @"latitude": @(self.coordinate.latitude),
        @"longitude": @(self.coordinate.longitude),
        @"symbol": self.symbolName,
        @"color": @(self.colorIndex),
        @"created": @(self.createdAt.timeIntervalSince1970)
    };
}

+ (nullable instancetype)slotFromDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]]) return nil;
    id lat = dictionary[@"latitude"];
    id lon = dictionary[@"longitude"];
    if (![lat respondsToSelector:@selector(doubleValue)] || ![lon respondsToSelector:@selector(doubleValue)]) return nil;
    CLLocationCoordinate2D coord = CLLocationCoordinate2DMake([lat doubleValue], [lon doubleValue]);
    if (!CLLocationCoordinate2DIsValid(coord)) return nil;
    NSString *name = [dictionary[@"name"] isKindOfClass:[NSString class]] ? dictionary[@"name"] : @"Slot";
    NSString *symbol = [dictionary[@"symbol"] isKindOfClass:[NSString class]] ? dictionary[@"symbol"] : @"mappin.circle.fill";
    NSInteger color = [dictionary[@"color"] respondsToSelector:@selector(integerValue)] ? [dictionary[@"color"] integerValue] : 0;
    LSQuickSlot *slot = [[LSQuickSlot alloc] initWithName:name coordinate:coord symbolName:symbol colorIndex:color];
    id created = dictionary[@"created"];
    if ([created respondsToSelector:@selector(doubleValue)] && [created doubleValue] > 0) {
        slot.createdAt = [NSDate dateWithTimeIntervalSince1970:[created doubleValue]];
    }
    return slot;
}

@end

@implementation LSDiagnosticFix

- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"time": @(self.timestamp.timeIntervalSince1970),
        @"latitude": @(self.coordinate.latitude),
        @"longitude": @(self.coordinate.longitude),
        @"altitude": @(self.altitude),
        @"course": @(self.course),
        @"speed": @(self.speed),
        @"accuracy": @(self.accuracy),
        @"source": self.source ?: @""
    };
}

@end

@interface LSQuickSlots ()
@property (nonatomic, strong) NSUserDefaults *defaults;
@property (nonatomic, strong) NSMutableArray<LSQuickSlot *> *mutableSlots;
@property (nonatomic, strong) NSMutableArray<LSDiagnosticFix *> *mutableFixes;
@end

@implementation LSQuickSlots

@synthesize wanderPattern = _wanderPattern;
@synthesize orbitSpeedKmh = _orbitSpeedKmh;
@synthesize autoReturnEnabled = _autoReturnEnabled;
@synthesize autoReturnOnBackground = _autoReturnOnBackground;
@synthesize diagnosticsEnabled = _diagnosticsEnabled;
@synthesize safeCoordinate = _safeCoordinate;
@synthesize hasSafeCoordinate = _hasSafeCoordinate;
@synthesize safeRadiusMeters = _safeRadiusMeters;

+ (instancetype)shared {
    static LSQuickSlots *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LSQuickSlots alloc] initPrivate];
    });
    return instance;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _defaults = [[NSUserDefaults alloc] initWithSuiteName:kLSSuiteName];
        _mutableSlots = [NSMutableArray array];
        _mutableFixes = [NSMutableArray array];
        [self loadFromDefaults];
    }
    return self;
}

- (NSUInteger)maximumSlots {
    return kLSMaxQuickSlots;
}

- (void)loadFromDefaults {
    @synchronized (self) {
        _wanderPattern = (LSWanderPattern)[_defaults integerForKey:kLSWanderPatternKey];
        double orbit = [_defaults doubleForKey:kLSOrbitSpeedKey];
        _orbitSpeedKmh = orbit > 0.0 ? orbit : 3.0;
        _autoReturnEnabled = [_defaults boolForKey:kLSAutoReturnKey];
        _autoReturnOnBackground = [_defaults boolForKey:kLSAutoReturnBackgroundKey];
        _diagnosticsEnabled = [_defaults boolForKey:kLSDiagnosticsEnabledKey];
        _safeRadiusMeters = [_defaults doubleForKey:kLSSafeRadiusKey];
        if (_safeRadiusMeters <= 0.0) _safeRadiusMeters = 150.0;
        if ([_defaults objectForKey:kLSSafeLatKey] && [_defaults objectForKey:kLSSafeLonKey]) {
            CLLocationCoordinate2D coord = CLLocationCoordinate2DMake([_defaults doubleForKey:kLSSafeLatKey],
                                                                       [_defaults doubleForKey:kLSSafeLonKey]);
            if (CLLocationCoordinate2DIsValid(coord)) {
                _safeCoordinate = coord;
                _hasSafeCoordinate = YES;
            }
        }
        [_mutableSlots removeAllObjects];
        NSArray *archive = [_defaults arrayForKey:kLSQuickSlotsKey];
        if ([archive isKindOfClass:[NSArray class]]) {
            for (NSDictionary *dict in archive) {
                LSQuickSlot *slot = [LSQuickSlot slotFromDictionary:dict];
                if (slot) [_mutableSlots addObject:slot];
            }
        }
    }
}

- (void)saveSlots {
    NSMutableArray *archive = [NSMutableArray arrayWithCapacity:self.mutableSlots.count];
    for (LSQuickSlot *slot in self.mutableSlots) {
        [archive addObject:slot.dictionaryRepresentation];
    }
    [self.defaults setObject:[archive copy] forKey:kLSQuickSlotsKey];
}

- (NSArray<LSQuickSlot *> *)slots {
    @synchronized (self) {
        return [self.mutableSlots copy];
    }
}

- (NSArray<NSDictionary *> *)slotsArchive {
    @synchronized (self) {
        NSMutableArray *archive = [NSMutableArray arrayWithCapacity:self.mutableSlots.count];
        for (LSQuickSlot *slot in self.mutableSlots) {
            [archive addObject:slot.dictionaryRepresentation];
        }
        return [archive copy];
    }
}

- (BOOL)addSlotWithName:(NSString *)name
             coordinate:(CLLocationCoordinate2D)coordinate
             symbolName:(NSString *)symbolName
             colorIndex:(NSInteger)colorIndex {
    if (!CLLocationCoordinate2DIsValid(coordinate)) return NO;
    @synchronized (self) {
        if (self.mutableSlots.count >= kLSMaxQuickSlots) return NO;
        LSQuickSlot *slot = [[LSQuickSlot alloc] initWithName:name.length > 0 ? name : @"Slot"
                                                  coordinate:coordinate
                                                  symbolName:symbolName
                                                  colorIndex:colorIndex];
        [self.mutableSlots addObject:slot];
        [self saveSlots];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
    return YES;
}

- (void)updateSlotAtIndex:(NSUInteger)index
                     name:(NSString *)name
               coordinate:(CLLocationCoordinate2D)coordinate
               symbolName:(NSString *)symbolName
               colorIndex:(NSInteger)colorIndex {
    @synchronized (self) {
        if (index >= self.mutableSlots.count || !CLLocationCoordinate2DIsValid(coordinate)) return;
        LSQuickSlot *slot = self.mutableSlots[index];
        slot.name = name.length > 0 ? name : slot.name;
        slot.coordinate = coordinate;
        if (symbolName.length > 0) slot.symbolName = symbolName;
        slot.colorIndex = colorIndex;
        [self saveSlots];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
}

- (void)removeSlotAtIndex:(NSUInteger)index {
    @synchronized (self) {
        if (index >= self.mutableSlots.count) return;
        [self.mutableSlots removeObjectAtIndex:index];
        [self saveSlots];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
}

- (void)moveSlotFromIndex:(NSUInteger)fromIndex toIndex:(NSUInteger)toIndex {
    @synchronized (self) {
        if (fromIndex >= self.mutableSlots.count || toIndex >= self.mutableSlots.count || fromIndex == toIndex) return;
        LSQuickSlot *slot = self.mutableSlots[fromIndex];
        [self.mutableSlots removeObjectAtIndex:fromIndex];
        [self.mutableSlots insertObject:slot atIndex:MIN(toIndex, self.mutableSlots.count)];
        [self saveSlots];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
}

- (void)applySlotAtIndex:(NSUInteger)index {
    LSQuickSlot *slot = nil;
    @synchronized (self) {
        if (index >= self.mutableSlots.count) return;
        slot = self.mutableSlots[index];
    }
    void (^handler)(LSQuickSlot *) = self.applySlotHandler;
    if (handler) handler(slot);
}

#pragma mark - Wander & safety

- (LSWanderPattern)wanderPattern {
    @synchronized (self) { return _wanderPattern; }
}

- (void)setWanderPattern:(LSWanderPattern)wanderPattern {
    @synchronized (self) {
        _wanderPattern = wanderPattern;
        [self.defaults setInteger:wanderPattern forKey:kLSWanderPatternKey];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
}

- (double)orbitSpeedKmh {
    @synchronized (self) { return _orbitSpeedKmh; }
}

- (void)setOrbitSpeedKmh:(double)orbitSpeedKmh {
    double clamped = fmax(0.5, fmin(30.0, orbitSpeedKmh > 0.0 ? orbitSpeedKmh : 3.0));
    @synchronized (self) {
        _orbitSpeedKmh = clamped;
        [self.defaults setDouble:clamped forKey:kLSOrbitSpeedKey];
    }
}

- (BOOL)autoReturnEnabled {
    @synchronized (self) { return _autoReturnEnabled; }
}

- (void)setAutoReturnEnabled:(BOOL)autoReturnEnabled {
    @synchronized (self) {
        _autoReturnEnabled = autoReturnEnabled;
        [self.defaults setBool:autoReturnEnabled forKey:kLSAutoReturnKey];
    }
}

- (CLLocationCoordinate2D)safeCoordinate {
    @synchronized (self) { return _safeCoordinate; }
}

- (BOOL)hasSafeCoordinate {
    @synchronized (self) { return _hasSafeCoordinate; }
}

- (double)safeRadiusMeters {
    @synchronized (self) { return _safeRadiusMeters; }
}

- (BOOL)autoReturnOnBackground {
    @synchronized (self) { return _autoReturnOnBackground; }
}

- (void)setAutoReturnOnBackground:(BOOL)autoReturnOnBackground {
    @synchronized (self) {
        _autoReturnOnBackground = autoReturnOnBackground;
        [self.defaults setBool:autoReturnOnBackground forKey:kLSAutoReturnBackgroundKey];
    }
}

- (void)setSafeZoneWithCoordinate:(CLLocationCoordinate2D)coordinate radiusMeters:(double)radius {
    if (!CLLocationCoordinate2DIsValid(coordinate)) return;
    double r = fmax(25.0, fmin(5000.0, radius > 0.0 ? radius : 150.0));
    @synchronized (self) {
        _safeCoordinate = coordinate;
        _hasSafeCoordinate = YES;
        _safeRadiusMeters = r;
        [self.defaults setDouble:coordinate.latitude forKey:kLSSafeLatKey];
        [self.defaults setDouble:coordinate.longitude forKey:kLSSafeLonKey];
        [self.defaults setDouble:r forKey:kLSSafeRadiusKey];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
}

- (void)setSafeRadiusMeters:(double)radius {
    double r = fmax(25.0, fmin(5000.0, radius > 0.0 ? radius : 150.0));
    @synchronized (self) {
        _safeRadiusMeters = r;
        [self.defaults setDouble:r forKey:kLSSafeRadiusKey];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
}

- (void)clearSafeZone {
    @synchronized (self) {
        _hasSafeCoordinate = NO;
        _safeCoordinate = kCLLocationCoordinate2DInvalid;
        [self.defaults removeObjectForKey:kLSSafeLatKey];
        [self.defaults removeObjectForKey:kLSSafeLonKey];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
}

- (BOOL)shouldAutoReturnForRealCoordinate:(CLLocationCoordinate2D)coordinate {
    @synchronized (self) {
        if (!_autoReturnEnabled || !_hasSafeCoordinate || !CLLocationCoordinate2DIsValid(coordinate)) return NO;
        CLLocation *real = [[CLLocation alloc] initWithLatitude:coordinate.latitude longitude:coordinate.longitude];
        CLLocation *safe = [[CLLocation alloc] initWithLatitude:_safeCoordinate.latitude longitude:_safeCoordinate.longitude];
        return [real distanceFromLocation:safe] <= _safeRadiusMeters;
    }
}

- (void)replaceSlotsFromArchive:(NSArray<NSDictionary *> *)archive merge:(BOOL)merge {
    @synchronized (self) {
        if (!merge) [self.mutableSlots removeAllObjects];
        for (NSDictionary *dict in archive) {
            if (![dict isKindOfClass:[NSDictionary class]]) continue;
            LSQuickSlot *slot = [LSQuickSlot slotFromDictionary:dict];
            if (!slot) continue;
            BOOL duplicate = NO;
            for (LSQuickSlot *existing in self.mutableSlots) {
                if (fabs(existing.coordinate.latitude - slot.coordinate.latitude) < 1e-6 &&
                    fabs(existing.coordinate.longitude - slot.coordinate.longitude) < 1e-6 &&
                    [existing.name isEqualToString:slot.name]) {
                    duplicate = YES;
                    break;
                }
            }
            if (!duplicate && self.mutableSlots.count < kLSMaxQuickSlots) {
                [self.mutableSlots addObject:slot];
            }
        }
        [self saveSlots];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSQuickSlotsDidChangeNotification object:self];
}

#pragma mark - Diagnostics

- (BOOL)diagnosticsEnabled {
    @synchronized (self) { return _diagnosticsEnabled; }
}

- (void)setDiagnosticsEnabled:(BOOL)diagnosticsEnabled {
    @synchronized (self) {
        _diagnosticsEnabled = diagnosticsEnabled;
        [self.defaults setBool:diagnosticsEnabled forKey:kLSDiagnosticsEnabledKey];
        if (!diagnosticsEnabled) [self.mutableFixes removeAllObjects];
    }
}

- (NSArray<LSDiagnosticFix *> *)recentFixes {
    @synchronized (self) {
        return [self.mutableFixes copy];
    }
}

- (void)recordDiagnosticCoordinate:(CLLocationCoordinate2D)coordinate
                          altitude:(double)altitude
                            course:(CLLocationDirection)course
                             speed:(CLLocationSpeed)speed
                          accuracy:(CLLocationAccuracy)accuracy
                            source:(NSString *)source {
    if (!self.diagnosticsEnabled || !CLLocationCoordinate2DIsValid(coordinate)) return;
    LSDiagnosticFix *fix = [[LSDiagnosticFix alloc] init];
    fix.timestamp = [NSDate date];
    fix.coordinate = coordinate;
    fix.altitude = altitude;
    fix.course = course;
    fix.speed = speed;
    fix.accuracy = accuracy;
    fix.source = source ?: @"location";
    @synchronized (self) {
        [self.mutableFixes addObject:fix];
        while (self.mutableFixes.count > kLSMaxDiagnosticFixes) {
            [self.mutableFixes removeObjectAtIndex:0];
        }
    }
}

- (void)clearDiagnostics {
    @synchronized (self) {
        [self.mutableFixes removeAllObjects];
    }
}

@end
