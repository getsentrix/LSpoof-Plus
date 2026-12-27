// LSpoof+ v2.0 — Core Location hooks and simulated location source.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT CLLocation *LSCreateSpoofedLocation(void);
FOUNDATION_EXPORT BOOL LSIsInternalLocationCreate(void);
FOUNDATION_EXPORT void LSSetHooksBypassed(BOOL bypassed);

// Last genuine fix observed by the host app, captured before hook replacement.
FOUNDATION_EXPORT CLLocation * _Nullable LSLastRealLocation(void);

// Manual steering state used by the joystick / game controller.
FOUNDATION_EXPORT void LSSetSteeringCoordinate(CLLocationCoordinate2D coordinate,
                                               CLLocationDirection heading,
                                               CLLocationSpeed speedMetersPerSecond);
FOUNDATION_EXPORT void LSClearSteering(void);
FOUNDATION_EXPORT BOOL LSIsSteering(void);
FOUNDATION_EXPORT CLLocationCoordinate2D LSLastSteeringCoordinate(void);
FOUNDATION_EXPORT BOOL LSIsSpoofingActive(void);
FOUNDATION_EXPORT CLLocationSpeed LSLastSteeringSpeed(void);
FOUNDATION_EXPORT void LSMarkLibraryLocationManager(CLLocationManager *manager);


FOUNDATION_EXPORT void LSSetHeadingOverride(CLLocationDirection heading);

@interface LocationSpoofer : NSObject
+ (void)installHooks;
@end

NS_ASSUME_NONNULL_END
