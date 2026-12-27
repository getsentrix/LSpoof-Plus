// LSpoof+ v2.5 — Calendar-style Schedules page.
#import <UIKit/UIKit.h>
#import "LSScheduler.h"

NS_ASSUME_NONNULL_BEGIN

@interface LSScheduleCenterViewController : UIViewController

- (instancetype)initWithDefaultKind:(LSScheduleKind)kind
                               name:(NSString *)name
                         coordinate:(CLLocationCoordinate2D)coordinate
                       routeArchive:(nullable NSDictionary *)routeArchive
                     targetSummary:(NSString *)targetSummary NS_DESIGNATED_INITIALIZER;

- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil
                         bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
