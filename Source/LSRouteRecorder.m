// LSpoof+ v2.0 — Real-location route recorder.
#import "LSRouteRecorder.h"
#import "LSRecordLog.h"
#import "LSTrackCodec.h"
#include <stdlib.h>

static NSString * const kLSRecordingPath = @"LSpoofPlus_real_recording.bin";
NSNotificationName const LSRouteRecorderDidChangeNotification = @"LSRouteRecorderDidChangeNotification";

@interface LSRouteRecorder ()
@property (nonatomic, assign) BOOL isRecording;
@property (nonatomic, assign) LSRecordState recordState;
@property (nonatomic, strong) NSMutableData *fileData;
@property (nonatomic, strong, nullable) NSDate *startDate;
@property (nonatomic, strong, nullable) LSTrack *recoveredTrack;
@end

@implementation LSRouteRecorder

+ (instancetype)shared {
    static LSRouteRecorder *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LSRouteRecorder alloc] initPrivate];
    });
    return instance;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        LSRecordReset(&_recordState);
        _fileData = [NSMutableData data];
    }
    return self;
}

- (NSString *)recordingFilePath {
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *folder = paths.firstObject ?: NSTemporaryDirectory();
    return [folder stringByAppendingPathComponent:kLSRecordingPath];
}

- (BOOL)hasPreciseLocation {
    if (@available(iOS 14.0, *)) {
        CLLocationManager *manager = [[CLLocationManager alloc] init];
        if ([manager respondsToSelector:@selector(accuracyAuthorization)] &&
            manager.accuracyAuthorization == CLAccuracyAuthorizationReducedAccuracy) {
            return NO;
        }
    }
    return YES;
}

- (NSTimeInterval)elapsed {
    if (!self.isRecording || !self.startDate) return 0.0;
    return [[NSDate date] timeIntervalSinceDate:self.startDate];
}

- (double)distanceMeters {
    return self.isRecording && isfinite(self.recordState.distance) ? self.recordState.distance : 0.0;
}

- (double)currentSpeedKmh {
    if (!self.isRecording || !isfinite(self.recordState.last.speed) || self.recordState.last.speed < 0.0) return 0.0;
    return self.recordState.last.speed * 3.6;
}

- (NSUInteger)pointCount {
    return self.isRecording ? self.recordState.count : 0;
}

- (BOOL)startRecording {
    @synchronized (self) {
        if (self.isRecording) return NO;
        self.recoveredTrack = nil;
        LSRecordReset(&_recordState);
        [self.fileData setData:[NSData data]];
        uint8_t header[LSRecordHeaderSize];
        LSRecordPackHeader(header);
        [self.fileData appendBytes:header length:LSRecordHeaderSize];
        [self.fileData writeToFile:[self recordingFilePath] atomically:YES];
        self.startDate = [NSDate date];
        self.isRecording = YES;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteRecorderDidChangeNotification object:self];
    return YES;
}

- (void)appendFix:(LSRecordFix)fix {
    @synchronized (self) {
        if (!self.isRecording) return;
        uint8_t packed[LSRecordFixSize];
        LSRecordPackFix(&fix, packed);
        [self.fileData appendBytes:packed length:LSRecordFixSize];
        [self.fileData writeToFile:[self recordingFilePath] atomically:YES];
    }
}

- (nullable LSTrack *)trackFromState {
    NSData *data = [NSData dataWithContentsOfFile:[self recordingFilePath]];
    size_t decoded = LSRecordUnpack(data.bytes, data.length, NULL, 0);
    if (decoded < 2) return nil;
    LSTrackPoint *points = (LSTrackPoint *)calloc(decoded, sizeof(LSTrackPoint));
    if (!points) return nil;
    LSRecordFix *fixes = (LSRecordFix *)calloc(decoded, sizeof(LSRecordFix));
    if (!fixes) { free(points); return nil; }
    LSRecordUnpack(data.bytes, data.length, fixes, decoded);
    for (size_t i = 0; i < decoded; i++) {
        points[i].time = fixes[i].time;
        points[i].latitude = fixes[i].latitude;
        points[i].longitude = fixes[i].longitude;
        points[i].altitude = fixes[i].altitude;
        points[i].distance = 0.0;
        points[i].speed = fixes[i].speed;
        if (i > 0) {
            CLLocation *a = [[CLLocation alloc] initWithLatitude:points[i - 1].latitude longitude:points[i - 1].longitude];
            CLLocation *b = [[CLLocation alloc] initWithLatitude:points[i].latitude longitude:points[i].longitude];
            points[i].distance = points[i - 1].distance + [b distanceFromLocation:a];
        }
    }
    NSData *pointData = [NSData dataWithBytes:points length:decoded * sizeof(LSTrackPoint)];
    free(points);
    free(fixes);

    LSTrack *track = [[LSTrack alloc] init];
    track.name = @"Real Route";
    track.pointData = pointData;
    track.format = @"Recording";
    track.activity = [self suggestedActivity];
    return track;
}

- (NSString *)suggestedActivity {
    NSData *data = [NSData dataWithContentsOfFile:[self recordingFilePath]];
    size_t decoded = LSRecordUnpack(data.bytes, data.length, NULL, 0);
    if (decoded < 2) return nil;
    LSRecordFix *fixes = (LSRecordFix *)calloc(decoded, sizeof(LSRecordFix));
    if (!fixes) return nil;
    LSRecordUnpack(data.bytes, data.length, fixes, decoded);
    double kmh = LSRecordTypicalKmh(fixes, decoded);
    free(fixes);
    if (!isfinite(kmh)) return nil;
    if (kmh <= 7.0) return @"walking";
    if (kmh <= 14.0) return @"running";
    if (kmh <= 25.0) return @"cycling";
    return @"driving";
}

- (nullable LSTrack *)stopRecording {
    LSTrack *track = nil;
    @synchronized (self) {
        if (!self.isRecording) return nil;
        LSRecordFix ending;
        size_t endingCount = LSRecordFinish(&_recordState, &ending);
        if (endingCount > 0) {
            uint8_t packed[LSRecordFixSize];
            LSRecordPackFix(&ending, packed);
            [self.fileData appendBytes:packed length:LSRecordFixSize];
            [self.fileData writeToFile:[self recordingFilePath] atomically:YES];
        }
        track = [self trackFromState];
        self.isRecording = NO;
        LSRecordReset(&_recordState);
        self.startDate = nil;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteRecorderDidChangeNotification object:self];
    return track;
}

- (void)discardRecording {
    @synchronized (self) {
        self.isRecording = NO;
        LSRecordReset(&_recordState);
        self.startDate = nil;
        self.recoveredTrack = nil;
        [self.fileData setData:[NSData data]];
        [[NSFileManager defaultManager] removeItemAtPath:[self recordingFilePath] error:nil];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteRecorderDidChangeNotification object:self];
}

- (void)addRealLocation:(CLLocation *)location {
    if (!self.isRecording || !location || !CLLocationCoordinate2DIsValid(location.coordinate)) return;
    if (location.horizontalAccuracy < 0.0 || location.horizontalAccuracy > 100.0) return;
    LSRecordFix fix;
    fix.time = location.timestamp.timeIntervalSince1970;
    fix.latitude = location.coordinate.latitude;
    fix.longitude = location.coordinate.longitude;
    fix.altitude = location.altitude;
    fix.speed = location.speed >= 0.0 ? location.speed : NAN;
    fix.accuracy = location.horizontalAccuracy;
    LSRecordFix out[2];
    size_t emitted = 0;
    @synchronized (self) {
        if (self.isRecording) {
            emitted = LSRecordAdd(&_recordState, fix, out);
            for (size_t i = 0; i < emitted; i++) {
                uint8_t packed[LSRecordFixSize];
                LSRecordPackFix(&out[i], packed);
                [self.fileData appendBytes:packed length:LSRecordFixSize];
            }
            if (emitted > 0) {
                [self.fileData writeToFile:[self recordingFilePath] atomically:YES];
            }
        }
    }
    if (emitted > 0) {
        [[NSNotificationCenter defaultCenter] postNotificationName:LSRouteRecorderDidChangeNotification object:self];
    }
}

- (void)recoverInterruptedRecording {
    NSData *data = [NSData dataWithContentsOfFile:[self recordingFilePath]];
    if (!data || data.length <= LSRecordHeaderSize) return;
    size_t count = LSRecordUnpack(data.bytes, data.length, NULL, 0);
    if (count < 2) return;
    LSTrack *track = [self trackFromState];
    if (track) {
        track.name = @"Recovered Recording";
        self.recoveredTrack = track;
    }
}

@end
