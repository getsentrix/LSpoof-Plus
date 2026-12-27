// LSpoof+ v2.0 — Quick teleport slots, natural wander patterns, safe-zone auto-return
// and GPS diagnostics. Plus-exclusive features that complement the classic picker.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const LSQuickSlotsDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const LSAutoReturnDidTriggerNotification;

typedef NS_ENUM(NSInteger, LSWanderPattern) {
    LSWanderPatternStill = 0,   // Exact coordinate, no drift.
    LSWanderPatternDrift = 1,   // Gliding random walk inside the radius (default).
    LSWanderPatternOrbit = 2,   // Slow circular patrol around the coordinate.
    LSWanderPatternPatrol = 3   // Smooth back-and-forth sweep across the radius.
};

@interface LSQuickSlot : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, copy) NSString *symbolName;
@property (nonatomic, assign) NSInteger colorIndex;
@property (nonatomic, strong) NSDate *createdAt;

- (instancetype)initWithName:(NSString *)name
                  coordinate:(CLLocationCoordinate2D)coordinate
                  symbolName:(nullable NSString *)symbolName
                  colorIndex:(NSInteger)colorIndex;
- (NSDictionary *)dictionaryRepresentation;
+ (nullable instancetype)slotFromDictionary:(NSDictionary *)dictionary;
@end

@interface LSDiagnosticFix : NSObject
@property (nonatomic, strong) NSDate *timestamp;
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, assign) double altitude;
@property (nonatomic, assign) CLLocationDirection course;
@property (nonatomic, assign) CLLocationSpeed speed;
@property (nonatomic, assign) CLLocationAccuracy accuracy;
@property (nonatomic, copy) NSString *source;
- (NSDictionary *)dictionaryRepresentation;
@end

@interface LSQuickSlots : NSObject

@property (class, nonatomic, readonly) LSQuickSlots *shared;

@property (nonatomic, readonly) NSArray<LSQuickSlot *> *slots;
@property (nonatomic, readonly) NSUInteger maximumSlots;

@property (nonatomic, assign) LSWanderPattern wanderPattern;
@property (nonatomic, assign) double orbitSpeedKmh;
@property (nonatomic, assign) BOOL autoReturnEnabled;
@property (nonatomic, assign) CLLocationCoordinate2D safeCoordinate;
@property (nonatomic, assign) BOOL hasSafeCoordinate;
@property (nonatomic, assign) double safeRadiusMeters;
@property (nonatomic, assign) BOOL autoReturnOnBackground;
@property (nonatomic, assign) BOOL diagnosticsEnabled;
@property (nonatomic, readonly) NSArray<LSDiagnosticFix *> *recentFixes;

// Called when a slot is tapped (set by the picker / floating button).
@property (nonatomic, copy, nullable) void (^applySlotHandler)(LSQuickSlot *slot);

- (BOOL)addSlotWithName:(NSString *)name
             coordinate:(CLLocationCoordinate2D)coordinate
             symbolName:(nullable NSString *)symbolName
             colorIndex:(NSInteger)colorIndex;
- (void)updateSlotAtIndex:(NSUInteger)index
                     name:(NSString *)name
               coordinate:(CLLocationCoordinate2D)coordinate
               symbolName:(nullable NSString *)symbolName
               colorIndex:(NSInteger)colorIndex;
- (void)removeSlotAtIndex:(NSUInteger)index;
- (void)moveSlotFromIndex:(NSUInteger)fromIndex toIndex:(NSUInteger)toIndex;
- (void)applySlotAtIndex:(NSUInteger)index;
- (void)setSafeZoneWithCoordinate:(CLLocationCoordinate2D)coordinate radiusMeters:(double)radius;
- (void)setSafeRadiusMeters:(double)radius;
- (void)clearSafeZone;
- (BOOL)shouldAutoReturnForRealCoordinate:(CLLocationCoordinate2D)coordinate;
- (void)recordDiagnosticCoordinate:(CLLocationCoordinate2D)coordinate
                          altitude:(double)altitude
                            course:(CLLocationDirection)course
                             speed:(CLLocationSpeed)speed
                          accuracy:(CLLocationAccuracy)accuracy
                            source:(NSString *)source;
- (void)clearDiagnostics;

- (NSArray<NSDictionary *> *)slotsArchive;
- (void)replaceSlotsFromArchive:(NSArray<NSDictionary *> *)archive merge:(BOOL)merge;

@end

NS_ASSUME_NONNULL_END
