// LSpoof+ v2.5.3 — Native iOS date and time picker sheet for schedules.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^LSSchedulePickerCompletion)(NSDate *startDate,
                                           NSDate * _Nullable endDate,
                                           BOOL repeatsDaily);

@interface LSSchedulePickerViewController : UIViewController

- (instancetype)initWithTitle:(NSString *)title
                   completion:(LSSchedulePickerCompletion)completion NS_DESIGNATED_INITIALIZER;

- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil
                         bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
