// LSpoof+ v2.5 — Native schedule editor (visible Apply Schedule button).
#import <UIKit/UIKit.h>
#import "LSScheduler.h"

NS_ASSUME_NONNULL_BEGIN

@interface LSScheduleEditorViewController : UIViewController

- (instancetype)initWithSchedule:(nullable LSSchedule *)schedule
                            kind:(LSScheduleKind)kind
                            name:(NSString *)name
                      coordinate:(CLLocationCoordinate2D)coordinate
                    routeArchive:(nullable NSDictionary *)routeArchive
                  targetSummary:(NSString *)targetSummary
                     completion:(void (^)(BOOL applied))completion NS_DESIGNATED_INITIALIZER;

- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil
                         bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
