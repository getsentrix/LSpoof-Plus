#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

BOOL LSClassDefinesInstanceMethodLocally(Class cls, SEL selector);
Class LSClassDefiningInstanceMethod(Class cls, SEL selector);
BOOL LSInstallInstanceHook(Class cls, SEL originalSelector, SEL hookSelector, Class templateClass);
BOOL LSInstallInstanceHookWithIMP(Class cls, SEL originalSelector, SEL hookSelector, IMP hookIMP);
// Process-wide, once-per-class guard shared across duplicate dylib loads.
BOOL LSExchangeInstanceMethodsOnce(Class cls, SEL originalSelector, SEL swappedSelector);

NS_ASSUME_NONNULL_END
