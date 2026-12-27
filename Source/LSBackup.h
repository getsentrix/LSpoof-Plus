// LSpoof+ v2.0 — JSON backup and restore of settings, bookmarks, recents,
// quick slots, schedules and saved routes.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LSBackupSummary : NSObject
@property (nonatomic, assign) NSUInteger placeCount;
@property (nonatomic, assign) NSUInteger routeCount;
@property (nonatomic, assign) NSUInteger recentCount;
@property (nonatomic, assign) NSUInteger slotCount;
@property (nonatomic, assign) BOOL hasSettings;
@property (nonatomic, assign) BOOL hasSchedule;
@property (nonatomic, strong, nullable) NSDate *exportedAt;
@end

@interface LSBackup : NSObject
+ (NSData *)exportData;
+ (NSString *)suggestedFileName;
+ (nullable LSBackupSummary *)inspectData:(NSData *)data error:(NSString * _Nullable * _Nullable)error;
+ (BOOL)restoreData:(NSData *)data replace:(BOOL)replace error:(NSString * _Nullable * _Nullable)error;
+ (BOOL)textLooksLikeBackup:(nullable NSString *)text;
@end

NS_ASSUME_NONNULL_END
