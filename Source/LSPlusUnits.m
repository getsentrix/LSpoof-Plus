// LSpoof+ v2.0 — Unit formatting and coordinate/link text parsing.
#import "LSPlusUnits.h"
#import "LSMapLinks.h"
#import "LSSpeed.h"

static NSString *LSNormalizeDigits(NSString *text) {
    NSMutableString *result = [text mutableCopy];
    // Arabic-Indic and Devanagari digits appear in localized iOS keyboards.
    static NSArray<NSString *> *digitSets = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        digitSets = @[@"٠١٢٣٤٥٦٧٨٩", @"०१२३४५६७८९"];
    });
    for (NSString *set in digitSets) {
        for (NSUInteger i = 0; i < 10; i++) {
            NSString *source = [set substringWithRange:NSMakeRange(i, 1)];
            [result replaceOccurrencesOfString:source
                                    withString:[NSString stringWithFormat:@"%lu", (unsigned long)i]
                                       options:0
                                         range:NSMakeRange(0, result.length)];
        }
    }
    return result;
}

BOOL LSUsesMiles(LSUnitSystem system) {
    if (system == LSUnitSystemImperial) return YES;
    if (system == LSUnitSystemMetric) return NO;
    NSLocale *locale = [NSLocale currentLocale];
    NSNumber *usesMetric = [locale objectForKey:NSLocaleUsesMetricSystem];
    if (usesMetric != nil) return !usesMetric.boolValue;
    NSString *identifier = locale.localeIdentifier;
    return [identifier isEqualToString:@"en_US"] || [identifier isEqualToString:@"en_GB"];
}

NSString *LSFormatDistance(double meters, LSUnitSystem system) {
    if (!isfinite(meters) || meters < 0.0) meters = 0.0;
    if (LSUsesMiles(system)) {
        double miles = meters / 1609.344;
        if (miles < 0.1) {
            double feet = meters * 3.28084;
            return [NSString stringWithFormat:@"%.0f ft", feet];
        }
        return [NSString stringWithFormat:@"%.2f mi", miles];
    }
    if (meters < 1000.0) {
        return [NSString stringWithFormat:@"%.0f m", meters];
    }
    return [NSString stringWithFormat:@"%.2f km", meters / 1000.0];
}

NSString *LSFormatSpeed(double kilometersPerHour, LSUnitSystem system) {
    if (!isfinite(kilometersPerHour) || kilometersPerHour < 0.0) kilometersPerHour = 0.0;
    double shown = LSSpeedShown(kilometersPerHour, LSUsesMiles(system));
    return [NSString stringWithFormat:@"%.0f %@", shown, LSUsesMiles(system) ? @"mph" : @"km/h"];
}

NSString *LSFormatAltitude(double meters, LSUnitSystem system) {
    if (!isfinite(meters)) meters = 0.0;
    if (LSUsesMiles(system)) {
        return [NSString stringWithFormat:@"%.0f ft", meters * 3.28084];
    }
    return [NSString stringWithFormat:@"%.0f m", meters];
}

NSString *LSFormatCoordinate(CLLocationCoordinate2D coordinate) {
    return [NSString stringWithFormat:@"%.6f, %.6f", coordinate.latitude, coordinate.longitude];
}

NSString *LSFormatDuration(NSTimeInterval seconds) {
    if (!isfinite(seconds) || seconds < 0.0) return @"--:--";
    NSInteger total = (NSInteger)ceil(seconds);
    NSInteger hours = total / 3600;
    NSInteger minutes = (total % 3600) / 60;
    NSInteger secs = total % 60;
    if (hours > 0) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)hours, (long)minutes, (long)secs];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)minutes, (long)secs];
}

static BOOL LSParseDecimalPair(NSString *raw, CLLocationCoordinate2D *outCoordinate) {
    NSString *text = LSNormalizeDigits(raw);
    text = [text stringByReplacingOccurrencesOfString:@"+" withString:@" "];
    NSCharacterSet *separators = [NSCharacterSet characterSetWithCharactersInString:@",; \t\n"];
    NSArray<NSString *> *parts = [text componentsSeparatedByCharactersInSet:separators];
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    for (NSString *part in parts) {
        if (part.length > 0) [tokens addObject:part];
    }
    if (tokens.count < 2) return NO;

    NSString *first = [tokens[0] stringByReplacingOccurrencesOfString:@"°" withString:@""];
    NSString *second = [tokens[1] stringByReplacingOccurrencesOfString:@"°" withString:@""];
    double lat = [first doubleValue];
    double lon = [second doubleValue];
    if (fabs(lat) > 90.0 || fabs(lon) > 180.0) {
        // Allow a reversed lon, lat pair when the first value is out of latitude range.
        double swapLat = [second doubleValue];
        double swapLon = [first doubleValue];
        if (fabs(swapLat) <= 90.0 && fabs(swapLon) <= 180.0) {
            lat = swapLat;
            lon = swapLon;
        } else {
            return NO;
        }
    }
    if (outCoordinate) *outCoordinate = CLLocationCoordinate2DMake(lat, lon);
    return YES;
}

static BOOL LSParseDMSToken(NSString *token, double *outValue, unichar *outHemisphere, BOOL *outHasHemisphere) {
    NSString *text = [[LSNormalizeDigits(token) uppercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    unichar hemi = 0;
    BOOL hasHemi = NO;
    if (text.length > 0) {
        unichar last = [text characterAtIndex:text.length - 1];
        if (last == 'N' || last == 'S' || last == 'E' || last == 'W') {
            hemi = last;
            hasHemi = YES;
            text = [text substringToIndex:text.length - 1];
        }
    }
    text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSMutableString *clean = [text mutableCopy];
    [clean replaceOccurrencesOfString:@"°" withString:@" " options:0 range:NSMakeRange(0, clean.length)];
    [clean replaceOccurrencesOfString:@"'" withString:@" " options:0 range:NSMakeRange(0, clean.length)];
    [clean replaceOccurrencesOfString:@"′" withString:@" " options:0 range:NSMakeRange(0, clean.length)];
    [clean replaceOccurrencesOfString:@"”" withString:@" " options:0 range:NSMakeRange(0, clean.length)];
    [clean replaceOccurrencesOfString:@"″" withString:@" " options:0 range:NSMakeRange(0, clean.length)];
    [clean replaceOccurrencesOfString:@"\"" withString:@" " options:0 range:NSMakeRange(0, clean.length)];
    NSArray<NSString *> *parts = [clean componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSMutableArray<NSString *> *nums = [NSMutableArray array];
    for (NSString *part in parts) {
        if (part.length > 0) [nums addObject:part];
    }
    if (nums.count < 1 || nums.count > 3) return NO;
    double degrees = fabs([nums[0] doubleValue]);
    double minutes = nums.count > 1 ? fabs([nums[1] doubleValue]) : 0.0;
    double seconds = nums.count > 2 ? fabs([nums[2] doubleValue]) : 0.0;
    if (minutes >= 60.0 || seconds >= 60.0) return NO;
    double value = degrees + minutes / 60.0 + seconds / 3600.0;
    if (hasHemi && (hemi == 'S' || hemi == 'W')) value = -value;
    *outValue = value;
    if (outHemisphere) *outHemisphere = hemi;
    if (outHasHemisphere) *outHasHemisphere = hasHemi;
    return YES;
}

static BOOL LSParseDMSString(NSString *text, CLLocationCoordinate2D *outCoordinate) {
    // Split between the latitude and longitude hemispheres when present.
    NSRange split = NSMakeRange(NSNotFound, 0);
    NSCharacterSet *hemiSet = [NSCharacterSet characterSetWithCharactersInString:@"NSEW"];
    for (NSUInteger i = 1; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if ([hemiSet characterIsMember:c]) {
            split = NSMakeRange(i + 1, text.length - i - 1);
            break;
        }
    }
    if (split.location == NSNotFound) return NO;
    NSString *latPart = [text substringToIndex:split.location];
    NSString *lonPart = [text substringFromIndex:split.location];
    double lat = 0.0, lon = 0.0;
    unichar latHemi = 0, lonHemi = 0;
    BOOL hasLatHemi = NO, hasLonHemi = NO;
    if (!LSParseDMSToken(latPart, &lat, &latHemi, &hasLatHemi)) return NO;
    if (!LSParseDMSToken(lonPart, &lon, &lonHemi, &hasLonHemi)) return NO;
    if (hasLatHemi && (latHemi != 'N' && latHemi != 'S')) return NO;
    if (hasLonHemi && (lonHemi != 'E' && lonHemi != 'W')) return NO;
    if (fabs(lat) > 90.0 || fabs(lon) > 180.0) return NO;
    if (outCoordinate) *outCoordinate = CLLocationCoordinate2DMake(lat, lon);
    return YES;
}

BOOL LSParseCoordinateText(NSString *text, CLLocationCoordinate2D *outCoordinate, NSString * _Nullable * _Nullable outName) {
    if (outName) *outName = nil;
    if (text.length == 0) return NO;
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    // 1. geo: URI or map link (Apple / Google / Waze).
    LSMapLink *link = [LSMapLinks parseString:trimmed];
    if (link) {
        NSArray<LSMapLinkPlace *> *places = link.places;
        for (LSMapLinkPlace *place in places) {
            if (place.hasCoordinate) {
                if (outCoordinate) *outCoordinate = CLLocationCoordinate2DMake(place.latitude, place.longitude);
                if (outName) *outName = place.name;
                return YES;
            }
        }
    }

    // 2. DMS / degrees-minutes-seconds notation.
    if ([trimmed containsString:@"°"] || [trimmed containsString:@"'"] || [trimmed containsString:@"\""]) {
        if (LSParseDMSString(trimmed, outCoordinate)) return YES;
    }

    // 3. Plain decimal pair.
    return LSParseDecimalPair(trimmed, outCoordinate);
}
