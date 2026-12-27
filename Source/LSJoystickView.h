// LSpoof+ v2.0 — Neumorphic on-screen joystick with optional game controller input.
#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

@class LSJoystickView;

@protocol LSJoystickViewDelegate <NSObject>
- (void)joystickView:(LSJoystickView *)view
      didSteerToCoordinate:(CLLocationCoordinate2D)coordinate
                   heading:(CLLocationDirection)heading
                     speed:(CLLocationSpeed)speedMetersPerSecond;
- (void)joystickViewDidClose:(LSJoystickView *)view;
@end

@interface LSJoystickView : UIView

@property (nonatomic, weak, nullable) id<LSJoystickViewDelegate> delegate;
@property (nonatomic, assign) double maximumSpeedKmh;
@property (nonatomic, assign, readonly) BOOL isLocked;

+ (instancetype)showInWindow:(UIWindow *)window
                  atCoordinate:(CLLocationCoordinate2D)startCoordinate
                     delegate:(nullable id<LSJoystickViewDelegate>)delegate;
- (void)dismiss;

@end

NS_ASSUME_NONNULL_END
