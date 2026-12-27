// LSpoof+ v2.0.8 — Exception containment and launch recovery.
// Does NOT replace the host app's uncaught exception handler.
#import "LSCrashGuard.h"
#import <os/log.h>

static os_log_t ls_crashLog = NULL;
static NSMutableSet<NSString *> *ls_disabledComponents = nil;
static dispatch_once_t ls_guardOnce;

@implementation LSCrashGuard

+ (void)install {
    dispatch_once(&ls_guardOnce, ^{
        ls_crashLog = os_log_create("com.locationspoofer.dylib", "crashguard");
        ls_disabledComponents = [NSMutableSet set];
    });
}

+ (BOOL)shouldSkipOptionalHooks {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    return [defaults boolForKey:@"LSPlusDisableOptionalHooks"] ||
           [defaults boolForKey:@"LSPlusLastLaunchCrashed"];
}

+ (void)markLaunchHealthy {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"LSPlusLastLaunchCrashed"];
}

+ (void)markLaunchCrashed {
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"LSPlusLastLaunchCrashed"];
}

+ (BOOL)isComponentDisabled:(NSString *)component {
    if (!component) return NO;
    BOOL userDisabled = [self shouldSkipOptionalHooks];
    @synchronized (ls_disabledComponents ?: [NSNull null]) {
        return userDisabled || [ls_disabledComponents containsObject:component];
    }
}

+ (void)disableComponent:(NSString *)component reason:(NSString *)reason {
    if (!component) return;
    [self markLaunchCrashed];
    @synchronized (ls_disabledComponents ?: [NSNull null]) {
        [ls_disabledComponents addObject:component];
    }
    if (ls_crashLog) {
        os_log_error(ls_crashLog, "LSpoof+ disabled component %{public}@: %{public}@", component, reason);
    }
}

+ (void)logException:(NSException *)exception component:(NSString *)component {
    if (!exception) return;
    NSString *name = exception.name ?: @"NSException";
    NSString *reason = exception.reason ?: @"(none)";
    NSArray<NSString *> *frames = [exception.callStackSymbols subarrayWithRange:NSMakeRange(0, MIN(8, exception.callStackSymbols.count))];
    NSString *report = [NSString stringWithFormat:@"LSpoof+ exception in %@: %@ — %@\n%@\n",
                        component ?: @"host", name, reason, [frames componentsJoinedByString:@"\n"]];
    if (ls_crashLog) {
        os_log_error(ls_crashLog, "%{public}@", report);
    }
    @try {
        NSString *folder = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        if (folder) {
            NSString *path = [folder stringByAppendingPathComponent:@"LSpoofPlus-crash.log"];
            NSData *data = [report dataUsingEncoding:NSUTF8StringEncoding];
            NSFileManager *fm = [NSFileManager defaultManager];
            if ([fm fileExistsAtPath:path]) {
                NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
                [handle seekToEndOfFile];
                [handle writeData:data];
                [handle closeFile];
            } else {
                [data writeToFile:path atomically:YES];
            }
        }
    } @catch (NSException *ignored) {
        (void)ignored;
    }
}

+ (void)runComponent:(NSString *)component block:(void (^)(void))block {
    if (!block || [self isComponentDisabled:component]) return;
    @try {
        block();
    } @catch (NSException *exception) {
        [self logException:exception component:component];
        [self disableComponent:component reason:exception.reason ?: @"exception"];
    }
}

@end
