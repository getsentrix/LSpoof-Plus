// LSpoof+ v2.0 — Reusable neumorphic UIKit building blocks.
#import "LSPlusUI.h"
#import "PersistenceManager.h"
#import "LSCrashGuard.h"

@implementation LSNeumorphicPillView

- (instancetype)initWithTitle:(NSString *)title
                   symbolName:(NSString *)symbolName
                    tintColor:(UIColor *)tintColor {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        [self setTitle:title symbolName:symbolName tintColor:tintColor];
    }
    return self;
}

- (void)setTitle:(NSString *)title symbolName:(NSString *)symbolName tintColor:(UIColor *)tintColor {
    for (UIView *subview in self.subviews) [subview removeFromSuperview];
    BOOL dark = [[PersistenceManager shared] isEffectiveDarkMode];
    self.backgroundColor = [tintColor colorWithAlphaComponent:dark ? 0.20 : 0.14];
    self.layer.cornerRadius = 12.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 0.6;
    self.layer.borderColor = [tintColor colorWithAlphaComponent:0.32].CGColor;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.spacing = 5.0;
    stack.alignment = UIStackViewAlignmentCenter;
    [self addSubview:stack];

    if (symbolName.length > 0) {
        UIImageView *image = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbolName]];
        image.tintColor = tintColor;
        image.contentMode = UIViewContentModeScaleAspectFit;
        [stack addArrangedSubview:image];
        [NSLayoutConstraint activateConstraints:@[
            [image.widthAnchor constraintEqualToConstant:14.0],
            [image.heightAnchor constraintEqualToConstant:14.0]
        ]];
    }
    UILabel *label = [[UILabel alloc] init];
    label.text = title;
    label.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
    label.textColor = tintColor;
    [stack addArrangedSubview:label];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:6.0],
        [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6.0],
        [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:10.0],
        [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10.0]
    ]];
}

@end

@implementation LSNeumorphicSectionHeader

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                   symbolName:(NSString *)symbolName {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        BOOL dark = [[PersistenceManager shared] isEffectiveDarkMode];
        self.backgroundColor = UIColor.clearColor;

        UIView *badge = [LSPlusUI iconBadgeWithSymbolName:symbolName
                                          backgroundColor:dark ? UIColor.systemIndigoColor : UIColor.systemBlueColor
                                                     size:30.0];
        badge.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:badge];

        UILabel *titleLabel = [[UILabel alloc] init];
        titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        titleLabel.text = title;
        titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightBold];
        titleLabel.textColor = UIColor.labelColor;
        [self addSubview:titleLabel];

        _actionButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _actionButton.translatesAutoresizingMaskIntoConstraints = NO;
        _actionButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        [self addSubview:_actionButton];

        NSMutableArray<NSLayoutConstraint *> *constraints = [NSMutableArray array];
        [constraints addObjectsFromArray:@[
            [badge.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16.0],
            [badge.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [badge.widthAnchor constraintEqualToConstant:30.0],
            [badge.heightAnchor constraintEqualToConstant:30.0],
            [titleLabel.leadingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:10.0],
            [titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_actionButton.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16.0],
            [_actionButton.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_actionButton.heightAnchor constraintEqualToConstant:32.0]
        ]];
        if (subtitle.length > 0) {
            UILabel *subLabel = [[UILabel alloc] init];
            subLabel.translatesAutoresizingMaskIntoConstraints = NO;
            subLabel.text = subtitle;
            subLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
            subLabel.textColor = UIColor.secondaryLabelColor;
            [self addSubview:subLabel];
            [constraints addObjectsFromArray:@[
                [titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:10.0],
                [subLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:2.0],
                [subLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
                [subLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-10.0]
            ]];
        } else {
            [constraints addObject:[titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]];
        }
        [NSLayoutConstraint activateConstraints:constraints];
    }
    return self;
}

@end

@implementation LSExpandableLabel

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _collapsedLineLimit = 3;
        self.numberOfLines = _collapsedLineLimit;
        self.userInteractionEnabled = YES;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap)];
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (void)setFullText:(NSString *)fullText {
    _fullText = [fullText copy];
    self.text = _fullText;
    self.numberOfLines = self.collapsedLineLimit;
}

- (void)handleTap {
    if (self.numberOfLines == 0) {
        self.numberOfLines = self.collapsedLineLimit;
    } else {
        self.numberOfLines = 0;
    }
    [self invalidateIntrinsicContentSize];
    if (self.superview) [self.superview layoutIfNeeded];
}

@end

@implementation LSPlusUI

+ (void)applyNeumorphicCardToView:(UIView *)view cornerRadius:(CGFloat)radius dark:(BOOL)dark {
    view.layer.cornerRadius = radius;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.layer.borderWidth = 0.5;
    view.layer.borderColor = (dark ? [UIColor colorWithWhite:1.0 alpha:0.08]
                                   : [UIColor colorWithWhite:0.0 alpha:0.06]).CGColor;
    view.layer.shadowColor = (dark ? UIColor.blackColor : [UIColor colorWithWhite:0.0 alpha:0.10]).CGColor;
    view.layer.shadowOpacity = dark ? 0.40 : 0.10;
    view.layer.shadowRadius = 6.0;
    view.layer.shadowOffset = CGSizeMake(0, 2.0);
    if (view.bounds.size.width > 0 && view.bounds.size.height > 0) {
        view.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:view.bounds cornerRadius:radius].CGPath;
    }
}

+ (UIView *)iconBadgeWithSymbolName:(NSString *)symbolName backgroundColor:(UIColor *)color size:(CGFloat)size {
    UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(0, 0, size, size)];
    badge.backgroundColor = [color colorWithAlphaComponent:0.18];
    badge.layer.cornerRadius = size * 0.30;
    badge.layer.cornerCurve = kCACornerCurveContinuous;
    BOOL dark = [[PersistenceManager shared] isEffectiveDarkMode];
    badge.layer.borderWidth = 0.5;
    badge.layer.borderColor = (dark ? [UIColor colorWithWhite:1.0 alpha:0.10] : [UIColor colorWithWhite:0.0 alpha:0.06]).CGColor;
    UIImageView *image = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbolName]];
    image.translatesAutoresizingMaskIntoConstraints = NO;
    image.tintColor = color;
    [badge addSubview:image];
    [NSLayoutConstraint activateConstraints:@[
        [image.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
        [image.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor],
        [image.widthAnchor constraintEqualToConstant:size * 0.52],
        [image.heightAnchor constraintEqualToConstant:size * 0.52]
    ]];
    return badge;
}

+ (nullable UIImage *)cachedSystemImageNamed:(NSString *)symbolName
                                  pointSize:(CGFloat)pointSize
                                     weight:(UIFontWeight)weight {
    static NSCache<NSString *, UIImage *> *symbolCache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        symbolCache = [[NSCache alloc] init];
        symbolCache.countLimit = 160;
    });
    if (symbolName.length == 0) symbolName = @"circle.fill";
    NSString *key = [NSString stringWithFormat:@"%@:%.1f:%.2f", symbolName, pointSize, weight];
    UIImage *cached = [symbolCache objectForKey:key];
    if (cached) return cached;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:pointSize
                                                                                        weight:weight];
    UIImage *image = [UIImage systemImageNamed:symbolName withConfiguration:config];
    if (image) [symbolCache setObject:image forKey:key];
    return image;
}

+ (UITableViewCell *)listCellWithTitle:(NSString *)title
                              subtitle:(nullable NSString *)subtitle
                            symbolName:(nullable NSString *)symbolName
                             tintColor:(nullable UIColor *)tintColor
                        accessoryView:(nullable UIView *)accessoryView
                            disclosure:(BOOL)disclosure {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"LSPlusListCell"];
    [self configureListCell:cell title:title subtitle:subtitle symbolName:symbolName
                tintColor:tintColor accessoryView:accessoryView disclosure:disclosure];
    return cell;
}

+ (UITableViewCell *)dequeueListCellFromTableView:(UITableView *)tableView
                                            title:(NSString *)title
                                         subtitle:(nullable NSString *)subtitle
                                       symbolName:(nullable NSString *)symbolName
                                        tintColor:(nullable UIColor *)tintColor
                                    accessoryView:(nullable UIView *)accessoryView
                                        disclosure:(BOOL)disclosure {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LSPlusListCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"LSPlusListCell"];
    }
    cell.selectionStyle = disclosure ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    [self configureListCell:cell title:title subtitle:subtitle symbolName:symbolName
                tintColor:tintColor accessoryView:accessoryView disclosure:disclosure];
    return cell;
}

+ (void)configureListCell:(UITableViewCell *)cell
                    title:(NSString *)title
                 subtitle:(nullable NSString *)subtitle
               symbolName:(nullable NSString *)symbolName
                tintColor:(nullable UIColor *)tintColor
           accessoryView:(nullable UIView *)accessoryView
               disclosure:(BOOL)disclosure {
    cell.accessoryView = accessoryView;
    cell.accessoryType = (!accessoryView && disclosure) ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;

    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    // Use UIKit's standard insetGrouped margins; overriding directionalLayoutMargins
    // stacks padding on top of the table view's own insets.
    content.image = [self cachedSystemImageNamed:symbolName ?: @"circle.fill"
                                      pointSize:17.0 weight:UIFontWeightSemibold];
    content.imageProperties.tintColor = tintColor ?: UIColor.systemBlueColor;
    content.imageProperties.reservedLayoutSize = CGSizeMake(28.0, 28.0);
    content.imageToTextPadding = 10.0;
    content.text = title;
    content.textProperties.font = [UIFont systemFontOfSize:15.0
                                                  weight:UIAccessibilityIsBoldTextEnabled() ? UIFontWeightBold : UIFontWeightMedium];
    content.textProperties.color = UIColor.labelColor;
    content.textProperties.numberOfLines = 1;
    content.textProperties.adjustsFontSizeToFitWidth = YES;
    content.textProperties.adjustsFontForContentSizeCategory = YES;
    content.secondaryText = subtitle;
    content.secondaryTextProperties.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    content.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    content.secondaryTextProperties.numberOfLines = 0;
    content.secondaryTextProperties.adjustsFontForContentSizeCategory = YES;
    cell.contentConfiguration = content;
    cell.accessibilityLabel = subtitle.length > 0
        ? [NSString stringWithFormat:@"%@, %@", title, subtitle] : [title copy];
    if (disclosure) cell.accessibilityTraits |= UIAccessibilityTraitButton;
}

+ (void)presentActionMenuFrom:(UIViewController *)controller
                        title:(NSString *)title
                      message:(NSString *)message
                      options:(NSArray<NSString *> *)options
                   completion:(void (^)(NSInteger selectedIndex))completion {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    alert.popoverPresentationController.sourceView = controller.view;
    alert.popoverPresentationController.sourceRect = CGRectMake(controller.view.bounds.size.width / 2.0,
                                                                controller.view.bounds.size.height / 2.0, 1, 1);
    for (NSUInteger i = 0; i < options.count; i++) {
        [alert addAction:[UIAlertAction actionWithTitle:options[i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            (void)action;
            completion((NSInteger)i);
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [LSCrashGuard runComponent:@"sheet" block:^{
        if (!controller.view.window || controller.presentedViewController) return;
        [controller presentViewController:alert animated:YES completion:nil];
    }];
}

@end
