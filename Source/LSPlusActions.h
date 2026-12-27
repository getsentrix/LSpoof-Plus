// LSpoof+ v2.0 — Shared action bridge used by the floating button, scheduler,
// quick slots and the map picker so every entry point drives one state machine.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import "LSFloatingButton.h"
#import "LSRoutePlan.h"
#import "LSQuickSlots.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const LSPlusStateDidChangeNotification;

@interface LSPlusActions : NSObject
+ (LSPlusSessionMode)currentSessionMode;
+ (void)applyCoordinate:(CLLocationCoordinate2D)coordinate name:(nullable NSString *)name;
/// Applied by a schedule at its start time; the schedule itself enables spoofing.
+ (void)applyScheduledCoordinate:(CLLocationCoordinate2D)coordinate name:(nullable NSString *)name;
+ (void)startRoutePlan:(LSRoutePlan *)plan;
+ (void)stopSpoofing;
+ (void)holdHere;
+ (void)resumeSavedRoute;
+ (void)nudgeSpeed:(NSInteger)direction;
+ (void)togglePauseRoute;
+ (void)applyLastLocation;
+ (void)applyQuickSlot:(LSQuickSlot *)slot;
+ (void)presentPicker;
+ (void)notifyStateChanged;
@end

NS_ASSUME_NONNULL_END
