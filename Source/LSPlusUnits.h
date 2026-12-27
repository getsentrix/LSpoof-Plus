// LSpoof+ v2.0 — Unit formatting and coordinate/link text parsing.
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LSUnitSystem) {
    LSUnitSystemAutomatic = 0,
    LSUnitSystemMetric = 1,
    LSUnitSystemImperial = 2
};

FOUNDATION_EXPORT BOOL LSUsesMiles(LSUnitSystem system);
FOUNDATION_EXPORT NSString *LSFormatDistance(double meters, LSUnitSystem system);
FOUNDATION_EXPORT NSString *LSFormatSpeed(double kilometersPerHour, LSUnitSystem system);
FOUNDATION_EXPORT NSString *LSFormatAltitude(double meters, LSUnitSystem system);
FOUNDATION_EXPORT NSString *LSFormatCoordinate(CLLocationCoordinate2D coordinate);
FOUNDATION_EXPORT NSString *LSFormatDuration(NSTimeInterval seconds);

// Parses decimal pairs ("37.7749, -122.4194"), DMS ("48°51'29.6\"N 2°17'40.2\"E"),
// geo: URIs, and Apple / Google / Waze map links. Returns NO when nothing usable was found.
FOUNDATION_EXPORT BOOL LSParseCoordinateText(NSString *text, CLLocationCoordinate2D *outCoordinate, NSString * _Nullable * _Nullable outName);

NS_ASSUME_NONNULL_END
