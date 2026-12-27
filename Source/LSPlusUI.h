// LSpoof+ v2.0 — Reusable neumorphic building blocks inspired by the attached
// NB / Feather SwiftUI component libraries, expressed in UIKit for the tweak.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LSNeumorphicPillView : UIView
- (instancetype)initWithTitle:(NSString *)title
                   symbolName:(nullable NSString *)symbolName
                    tintColor:(UIColor *)tintColor;
- (void)setTitle:(NSString *)title symbolName:(nullable NSString *)symbolName tintColor:(UIColor *)tintColor;
@end

@interface LSNeumorphicSectionHeader : UIView
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(nullable NSString *)subtitle
                   symbolName:(nullable NSString *)symbolName;
@property (nonatomic, strong, readonly) UIButton *actionButton;
@end

@interface LSExpandableLabel : UILabel
@property (nonatomic, assign) NSUInteger collapsedLineLimit;
@property (nonatomic, copy, nullable) NSString *fullText;
@end

@interface LSPlusUI : NSObject
+ (void)applyNeumorphicCardToView:(UIView *)view cornerRadius:(CGFloat)radius dark:(BOOL)dark;
+ (UIView *)iconBadgeWithSymbolName:(NSString *)symbolName backgroundColor:(UIColor *)color size:(CGFloat)size;
+ (nullable UIImage *)cachedSystemImageNamed:(NSString *)symbolName
                                  pointSize:(CGFloat)pointSize
                                     weight:(UIFontWeight)weight;
+ (UITableViewCell *)listCellWithTitle:(NSString *)title
                              subtitle:(nullable NSString *)subtitle
                            symbolName:(nullable NSString *)symbolName
                             tintColor:(nullable UIColor *)tintColor
                        accessoryView:(nullable UIView *)accessoryView
                            disclosure:(BOOL)disclosure;
/// Reuses a standard insetGrouped-compatible cell; callers must set accessoryView
/// on every configure (old accessories are cleared automatically).
+ (UITableViewCell *)dequeueListCellFromTableView:(UITableView *)tableView
                                            title:(NSString *)title
                                         subtitle:(nullable NSString *)subtitle
                                       symbolName:(nullable NSString *)symbolName
                                        tintColor:(nullable UIColor *)tintColor
                                    accessoryView:(nullable UIView *)accessoryView
                                        disclosure:(BOOL)disclosure;
+ (void)configureListCell:(UITableViewCell *)cell
                    title:(NSString *)title
                 subtitle:(nullable NSString *)subtitle
               symbolName:(nullable NSString *)symbolName
                tintColor:(nullable UIColor *)tintColor
           accessoryView:(nullable UIView *)accessoryView
               disclosure:(BOOL)disclosure;
+ (void)presentActionMenuFrom:(UIViewController *)controller
                        title:(NSString *)title
                      message:(nullable NSString *)message
                      options:(NSArray<NSString *> *)options
                   completion:(void (^)(NSInteger selectedIndex))completion;
@end

NS_ASSUME_NONNULL_END
