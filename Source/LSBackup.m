// LSpoof+ v2.0 — JSON backup and restore.
#import "LSBackup.h"
#import "PersistenceManager.h"
#import "BookmarksManager.h"
#import "LSQuickSlots.h"
#import "LSScheduler.h"

static NSString * const kLSBackupFormat = @"lspoof-plus-backup";
static const NSInteger kLSBackupVersion = 1;

@implementation LSBackupSummary
@end

@interface LSBackup ()
+ (nullable NSDictionary *)validatedDictionaryFromData:(NSData *)data error:(NSString * _Nullable * _Nullable)error;
@end

@implementation LSBackup

+ (NSData *)exportData {
    NSMutableDictionary *payload = [NSMutableDictionary dictionary];
    payload[@"format"] = kLSBackupFormat;
    payload[@"version"] = @(kLSBackupVersion);
    payload[@"exportedAt"] = [[[NSISO8601DateFormatter alloc] init] stringFromDate:[NSDate date]] ?: @"";
    PersistenceManager *store = [PersistenceManager shared];
    payload[@"settings"] = [store settingsSnapshot];
    payload[@"bookmarks"] = [[BookmarksManager shared] bookmarksArchive];
    payload[@"recents"] = [store recentLocations];
    payload[@"slots"] = [[LSQuickSlots shared] slotsArchive];
    payload[@"routes"] = [store savedRouteArchives];
    LSSchedule *schedule = [LSScheduler shared].schedule;
    if (schedule) payload[@"schedule"] = [schedule dictionaryRepresentation];
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:&error];
    return data ?: [NSData data];
}

+ (NSString *)suggestedFileName {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"yyyy-MM-dd";
    return [NSString stringWithFormat:@"LSpoofPlus-backup-%@.json", [formatter stringFromDate:[NSDate date]]];
}

+ (nullable NSDictionary *)validatedDictionaryFromData:(NSData *)data error:(NSString * _Nullable * _Nullable)error {
    if (!data || data.length == 0) {
        if (error) *error = @"The backup is empty.";
        return nil;
    }
    NSError *jsonError = nil;
    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
    if (![parsed isKindOfClass:[NSDictionary class]]) {
        if (error) *error = @"The backup is not a readable JSON object.";
        return nil;
    }
    NSDictionary *dict = (NSDictionary *)parsed;
    if (![dict[@"format"] isEqualToString:kLSBackupFormat]) {
        if (error) *error = @"This file is not an LSpoof+ backup.";
        return nil;
    }
    NSInteger version = [dict[@"version"] respondsToSelector:@selector(integerValue)] ? [dict[@"version"] integerValue] : 0;
    if (version < 1 || version > kLSBackupVersion) {
        if (error) *error = @"This backup was made by an incompatible version of LSpoof+.";
        return nil;
    }
    return dict;
}

+ (nullable LSBackupSummary *)inspectData:(NSData *)data error:(NSString * _Nullable * _Nullable)error {
    NSDictionary *dict = [self validatedDictionaryFromData:data error:error];
    if (!dict) return nil;
    LSBackupSummary *summary = [[LSBackupSummary alloc] init];
    NSArray *bookmarks = dict[@"bookmarks"];
    NSArray *routes = dict[@"routes"];
    NSArray *recents = dict[@"recents"];
    NSArray *slots = dict[@"slots"];
    summary.placeCount = [bookmarks isKindOfClass:[NSArray class]] ? bookmarks.count : 0;
    summary.routeCount = [routes isKindOfClass:[NSArray class]] ? routes.count : 0;
    summary.recentCount = [recents isKindOfClass:[NSArray class]] ? recents.count : 0;
    summary.slotCount = [slots isKindOfClass:[NSArray class]] ? slots.count : 0;
    summary.hasSettings = [dict[@"settings"] isKindOfClass:[NSDictionary class]];
    summary.hasSchedule = [dict[@"schedule"] isKindOfClass:[NSDictionary class]];
    NSString *exported = dict[@"exportedAt"];
    if ([exported isKindOfClass:[NSString class]] && exported.length > 0) {
        summary.exportedAt = [[[NSISO8601DateFormatter alloc] init] dateFromString:exported];
    }
    return summary;
}

+ (BOOL)restoreData:(NSData *)data replace:(BOOL)replace error:(NSString * _Nullable * _Nullable)error {
    NSDictionary *dict = [self validatedDictionaryFromData:data error:error];
    if (!dict) return NO;

    NSDictionary *settings = dict[@"settings"];
    if ([settings isKindOfClass:[NSDictionary class]]) {
        [[PersistenceManager shared] applySettingsSnapshot:settings];
    }
    NSArray *bookmarks = [dict[@"bookmarks"] isKindOfClass:[NSArray class]] ? dict[@"bookmarks"] : @[];
    [[BookmarksManager shared] replaceBookmarksFromArchive:bookmarks merge:!replace];

    PersistenceManager *store = [PersistenceManager shared];
    NSArray *recents = [dict[@"recents"] isKindOfClass:[NSArray class]] ? dict[@"recents"] : @[];
    if (replace) [store replaceRecentLocations:recents];
    else [store mergeRecentLocations:recents];

    NSArray *slots = [dict[@"slots"] isKindOfClass:[NSArray class]] ? dict[@"slots"] : @[];
    [[LSQuickSlots shared] replaceSlotsFromArchive:slots merge:!replace];

    NSArray *routes = [dict[@"routes"] isKindOfClass:[NSArray class]] ? dict[@"routes"] : @[];
    [store replaceSavedRouteArchives:routes merge:!replace];

    LSScheduler *scheduler = [LSScheduler shared];
    NSDictionary *scheduleDict = [dict[@"schedule"] isKindOfClass:[NSDictionary class]] ? dict[@"schedule"] : nil;
    if (replace || scheduleDict) {
        if (scheduleDict) {
            LSSchedule *schedule = [LSSchedule scheduleFromDictionary:scheduleDict];
            if (schedule) {
                [scheduler cancel];
                [scheduler scheduleLocationWithName:schedule.name coordinate:schedule.coordinate
                                              start:schedule.startDate end:schedule.endDate
                                      repeatsDaily:schedule.repeatsDaily];
            }
        } else {
            [scheduler cancel];
        }
    }
    return YES;
}

+ (BOOL)textLooksLikeBackup:(NSString *)text {
    if (text.length == 0) return NO;
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![trimmed hasPrefix:@"{"]) return NO;
    return [trimmed containsString:kLSBackupFormat];
}

@end
