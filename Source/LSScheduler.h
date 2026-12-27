// LSpoof+ v2.0 — Start/stop/daily-repeat schedules for held locations and routes.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const LSSchedulerDidChangeNotification;

typedef NS_ENUM(NSInteger, LSScheduleKind) {
    LSScheduleKindLocation = 0,
    LSScheduleKindRoute = 1
};

@interface LSSchedule : NSObject
@property (nonatomic, copy, readonly) NSString *identifier;
@property (nonatomic, readonly) LSScheduleKind kind;
@property (nonatomic, copy, readonly) NSString *name;
@property (nonatomic, assign, readonly) CLLocationCoordinate2D coordinate;
@property (nonatomic, copy, readonly, nullable) NSDictionary *routeArchive;
@property (nonatomic, strong, readonly) NSDate *startDate;
@property (nonatomic, strong, readonly, nullable) NSDate *endDate;
@property (nonatomic, assign, readonly) BOOL repeatsDaily;
@property (nonatomic, assign, readonly) BOOL started;
@property (nonatomic, readonly) NSString *summary;

- (instancetype)initWithKind:(LSScheduleKind)kind
                        name:(NSString *)name
                  coordinate:(CLLocationCoordinate2D)coordinate
                routeArchive:(nullable NSDictionary *)routeArchive
                       start:(NSDate *)start
                         end:(nullable NSDate *)end
                repeatsDaily:(BOOL)daily
                     started:(BOOL)started;
- (NSDictionary *)dictionaryRepresentation;
+ (nullable instancetype)scheduleFromDictionary:(NSDictionary *)dictionary;
@end

@interface LSScheduler : NSObject
@property (class, nonatomic, readonly) LSScheduler *shared;
/// All saved schedules sorted by start date.
@property (nonatomic, strong, readonly) NSArray<LSSchedule *> *schedules;
/// The soonest active/upcoming schedule (kept for older callers).
@property (nonatomic, strong, readonly, nullable) LSSchedule *schedule;

// Invoked on the main thread when a schedule starts (YES) or reaches its end time (NO).
@property (nonatomic, copy, nullable) void (^actionHandler)(LSSchedule *schedule, BOOL isStart);

- (void)activate;
- (NSArray<LSSchedule *> *)upcomingSchedules;
- (BOOL)addLocationScheduleWithName:(NSString *)name
                         coordinate:(CLLocationCoordinate2D)coordinate
                              start:(NSDate *)start
                                end:(nullable NSDate *)end
                       repeatsDaily:(BOOL)daily;
- (BOOL)addRouteScheduleWithName:(NSString *)name
                         archive:(NSDictionary *)archive
                           start:(NSDate *)start
                             end:(nullable NSDate *)end
                    repeatsDaily:(BOOL)daily;
- (BOOL)updateScheduleWithIdentifier:(NSString *)identifier
                                name:(nullable NSString *)name
                               start:(NSDate *)start
                                 end:(nullable NSDate *)end
                        repeatsDaily:(BOOL)daily;
- (void)cancelScheduleWithIdentifier:(NSString *)identifier;
- (nullable LSSchedule *)scheduleWithIdentifier:(NSString *)identifier;

// Backward-compatible wrappers that add a schedule.
- (BOOL)scheduleLocationWithName:(NSString *)name
                      coordinate:(CLLocationCoordinate2D)coordinate
                           start:(NSDate *)start
                             end:(nullable NSDate *)end
                    repeatsDaily:(BOOL)daily;
- (BOOL)scheduleRouteWithName:(NSString *)name
                        archive:(NSDictionary *)archive
                          start:(NSDate *)start
                            end:(nullable NSDate *)end
                   repeatsDaily:(BOOL)daily;
- (void)cancel;
- (nullable NSString *)takeNotice;

@end

NS_ASSUME_NONNULL_END
