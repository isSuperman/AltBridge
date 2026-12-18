#import "ABTheme.h"
#import "ABImageLoader.h"

@implementation ABTheme

+ (UIColor *)accentColor {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        if (traits.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.30 green:0.60 blue:1.00 alpha:1.0];
        }
        return [UIColor colorWithRed:0.12 green:0.44 blue:0.92 alpha:1.0]; // #1F6FEB，与服务端 tintColor 一致
    }];
}

+ (UIColor *)accentDeepColor {
    return [UIColor colorWithRed:0.35 green:0.34 blue:0.84 alpha:1.0]; // indigo
}

+ (CAGradientLayer *)brandGradientLayer {
    CAGradientLayer *layer = [CAGradientLayer layer];
    layer.colors = @[
        (__bridge id)[UIColor colorWithRed:0.35 green:0.34 blue:0.84 alpha:1.0].CGColor,
        (__bridge id)[UIColor colorWithRed:0.12 green:0.44 blue:0.92 alpha:1.0].CGColor,
        (__bridge id)[UIColor colorWithRed:0.00 green:0.68 blue:0.94 alpha:1.0].CGColor,
    ];
    layer.startPoint = CGPointMake(0, 0);
    layer.endPoint = CGPointMake(1, 1);
    return layer;
}

+ (UIColor *)colorFromHex:(NSString *)hex fallback:(UIColor *)fallback {
    if (![hex isKindOfClass:NSString.class] || hex.length == 0) return fallback;
    NSString *clean = [[hex stringByReplacingOccurrencesOfString:@"#" withString:@""]
                       stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (clean.length == 3) {
        clean = [NSString stringWithFormat:@"%c%c%c%c%c%c",
                 [clean characterAtIndex:0], [clean characterAtIndex:0],
                 [clean characterAtIndex:1], [clean characterAtIndex:1],
                 [clean characterAtIndex:2], [clean characterAtIndex:2]];
    }
    if (clean.length != 6) return fallback;
    unsigned int value = 0;
    if (![[NSScanner scannerWithString:clean] scanHexInt:&value]) return fallback;
    return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                           green:((value >> 8) & 0xFF) / 255.0
                            blue:(value & 0xFF) / 255.0
                           alpha:1.0];
}

+ (NSString *)formatBytes:(long long)bytes {
    if (bytes <= 0) return @"—";
    return [NSByteCountFormatter stringFromByteCount:bytes countStyle:NSByteCountFormatterCountStyleFile];
}

+ (NSDateFormatter *)dateFormatter {
    static NSDateFormatter *formatter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formatter = [NSDateFormatter new];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
        formatter.dateFormat = @"yyyy年M月d日";
    });
    return formatter;
}

+ (NSString *)formatDate:(NSDate *)date {
    if (!date) return @"—";
    return [[self dateFormatter] stringFromDate:date];
}

+ (NSString *)formatRelativeDate:(NSDate *)date {
    if (!date) return @"—";
    NSTimeInterval diff = -[date timeIntervalSinceNow];
    if (diff < 60) return @"刚刚";
    if (diff < 3600) return [NSString stringWithFormat:@"%ld 分钟前", (long)(diff / 60)];
    if (diff < 86400) return [NSString stringWithFormat:@"%ld 小时前", (long)(diff / 3600)];
    if (diff < 86400 * 30) return [NSString stringWithFormat:@"%ld 天前", (long)(diff / 86400)];
    return [self formatDate:date];
}

+ (NSDate *)parseISODate:(NSString *)string {
    if (![string isKindOfClass:NSString.class] || string.length == 0) return nil;
    static NSISO8601DateFormatter *withFraction;
    static NSISO8601DateFormatter *plain;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        withFraction = [NSISO8601DateFormatter new];
        withFraction.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        plain = [NSISO8601DateFormatter new];
        plain.formatOptions = NSISO8601DateFormatWithInternetDateTime;
    });
    return [withFraction dateFromString:string] ?: [plain dateFromString:string];
}

+ (UIImage *)symbol:(NSString *)name pointSize:(CGFloat)size weight:(UIImageSymbolWeight)weight {
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:size weight:weight];
    return [UIImage systemImageNamed:name withConfiguration:config];
}

+ (void)successHaptic {
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
}
+ (void)errorHaptic {
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeError];
}
+ (void)selectionHaptic {
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
}

+ (UIButtonConfiguration *)prominentButtonConfiguration {
    if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26) {
        return [UIButtonConfiguration performSelector:
            NSSelectorFromString(@"prominentGlassButtonConfiguration")];
    }
    return [UIButtonConfiguration filledButtonConfiguration];
}

+ (UIButtonConfiguration *)glassButtonConfiguration {
    if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26) {
        return [UIButtonConfiguration performSelector:
            NSSelectorFromString(@"glassButtonConfiguration")];
    }
    return [UIButtonConfiguration tintedButtonConfiguration];
}

@end

@implementation ABGradientView
+ (Class)layerClass { return CAGradientLayer.class; }
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        CAGradientLayer *layer = (CAGradientLayer *)self.layer;
        CAGradientLayer *brand = ABTheme.brandGradientLayer;
        layer.colors = brand.colors;
        layer.startPoint = brand.startPoint;
        layer.endPoint = brand.endPoint;
    }
    return self;
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    CAGradientLayer *layer = (CAGradientLayer *)self.layer;
    [layer removeAnimationForKey:@"abGradientDrift"];
    if (!self.window || UIAccessibilityIsReduceMotionEnabled()) return;
    // 品牌渐变缓慢流动，很克制
    CABasicAnimation *drift = [CABasicAnimation animationWithKeyPath:@"locations"];
    drift.fromValue = @[@0.0, @0.45, @1.0];
    drift.toValue = @[@0.0, @0.65, @1.0];
    drift.duration = 6;
    drift.autoreverses = YES;
    drift.repeatCount = HUGE_VALF;
    drift.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    layer.locations = @[@0.0, @0.45, @1.0];
    [layer addAnimation:drift forKey:@"abGradientDrift"];
}
@end

#pragma mark - Toast

@implementation ABToast

+ (void)show:(NSString *)message inView:(UIView *)view {
    [self show:message symbol:@"checkmark.circle.fill" inView:view];
}

+ (void)show:(NSString *)message symbol:(NSString *)symbol inView:(UIView *)view {
    if (!view || message.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *host = view.window ?: view;
        // 顶部胶囊提示：图标 + 文字，iOS 26 用液态玻璃，老系统用厚材质
        UIVisualEffect *effect = nil;
        Class glassClass = NSClassFromString(@"UIGlassEffect");
        if (glassClass) {
            effect = [[glassClass alloc] init];
        } else {
            effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial];
        }
        UIVisualEffectView *pill = [[UIVisualEffectView alloc] initWithEffect:effect];
        pill.layer.cornerRadius = 22;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.clipsToBounds = YES;
        pill.layer.borderWidth = 0.5;
        pill.layer.borderColor = [UIColor.separatorColor
            colorWithAlphaComponent:0.5].CGColor;
        pill.alpha = 0;
        pill.translatesAutoresizingMaskIntoConstraints = NO;

        UIImageView *icon = [[UIImageView alloc] initWithImage:
            [ABTheme symbol:symbol pointSize:17 weight:UIImageSymbolWeightSemibold]];
        icon.tintColor = ABTheme.accentColor;
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *label = [UILabel new];
        label.text = message;
        label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        label.textColor = UIColor.labelColor;
        label.numberOfLines = 2;
        label.translatesAutoresizingMaskIntoConstraints = NO;

        [pill.contentView addSubview:icon];
        [pill.contentView addSubview:label];
        [host addSubview:pill];
        [NSLayoutConstraint activateConstraints:@[
            [icon.leadingAnchor constraintEqualToAnchor:pill.contentView.leadingAnchor constant:14],
            [icon.centerYAnchor constraintEqualToAnchor:pill.contentView.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:20],
            [icon.heightAnchor constraintEqualToConstant:20],
            [label.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:8],
            [label.trailingAnchor constraintEqualToAnchor:pill.contentView.trailingAnchor constant:-16],
            [label.topAnchor constraintEqualToAnchor:pill.contentView.topAnchor constant:11],
            [label.bottomAnchor constraintEqualToAnchor:pill.contentView.bottomAnchor constant:-11],
            [pill.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
            [pill.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor constant:10],
            [pill.widthAnchor constraintLessThanOrEqualToAnchor:host.widthAnchor multiplier:0.9],
        ]];
        pill.transform = CGAffineTransformMakeTranslation(0, -16);
        [ABMotion bounceSymbolInImageView:icon];
        [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.82
              initialSpringVelocity:0.5 options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            pill.alpha = 1;
            pill.transform = CGAffineTransformIdentity;
        } completion:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.4 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.3 animations:^{
                pill.alpha = 0;
                pill.transform = CGAffineTransformMakeTranslation(0, -12);
            } completion:^(BOOL finished) { [pill removeFromSuperview]; }];
        });
    });
}

+ (void)showError:(NSError *)error inView:(UIView *)view {
    [ABTheme errorHaptic];
    [self show:error.localizedDescription ?: @"出错了，请稍后再试" symbol:@"exclamationmark.circle.fill" inView:view];
}

@end

#pragma mark - Empty view

@interface ABEmptyView ()
@property (nonatomic, strong) UIButton *actionButton;
@property (nonatomic, strong) UIImageView *symbolView;
@property (nonatomic, strong) UIStackView *stackView;
@end

@implementation ABEmptyView

- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                       message:(NSString *)message
                   actionTitle:(NSString *)actionTitle {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;

    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [ABTheme symbol:symbol pointSize:44 weight:UIImageSymbolWeightLight]];
    icon.tintColor = UIColor.tertiaryLabelColor;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *titleLabel = [UILabel new];
    titleLabel.text = title;
    titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3];
    titleLabel.textColor = UIColor.labelColor;
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.numberOfLines = 0;
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *messageLabel = [UILabel new];
    messageLabel.text = message;
    messageLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    messageLabel.textColor = UIColor.secondaryLabelColor;
    messageLabel.textAlignment = NSTextAlignmentCenter;
    messageLabel.numberOfLines = 0;
    messageLabel.adjustsFontForContentSizeCategory = YES;
    messageLabel.translatesAutoresizingMaskIntoConstraints = NO;

    self.symbolView = icon;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, titleLabel, messageLabel]];
    self.stackView = stack;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [stack setCustomSpacing:16 afterView:icon];
    [self addSubview:stack];

    NSMutableArray<NSLayoutConstraint *> *constraints = [NSMutableArray arrayWithArray:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-20],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor constant:32],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-32],
        [icon.heightAnchor constraintEqualToConstant:56],
    ]];

    if (actionTitle.length > 0) {
        UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
        config.title = actionTitle;
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.contentInsets = NSDirectionalEdgeInsetsMake(10, 20, 10, 20);
        config.baseBackgroundColor = ABTheme.accentColor;
        self.actionButton = [UIButton buttonWithConfiguration:config primaryAction:nil];
        self.actionButton.translatesAutoresizingMaskIntoConstraints = NO;
        [self.actionButton addTarget:self action:@selector(actionTapped)
                    forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.actionButton];
        [constraints addObjectsFromArray:@[
            [self.actionButton.topAnchor constraintEqualToAnchor:stack.bottomAnchor constant:20],
            [self.actionButton.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        ]];
    }
    [NSLayoutConstraint activateConstraints:constraints];
    return self;
}

- (void)actionTapped {
    if (self.actionHandler) self.actionHandler();
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || ![ABMotion enabled]) return;
    [ABMotion pulseSymbolInImageView:self.symbolView];
    self.stackView.alpha = 0;
    self.stackView.transform = CGAffineTransformMakeTranslation(0, 12);
    [UIView animateWithDuration:0.5 delay:0.05 usingSpringWithDamping:0.85
          initialSpringVelocity:0.4 options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.stackView.alpha = 1;
        self.stackView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

@end

#pragma mark - Icon view

@interface ABIconView ()
@property (nonatomic, strong, nullable) NSURL *requestedURL;
@end

@implementation ABIconView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentMode = UIViewContentModeScaleAspectFill;
        self.clipsToBounds = YES;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.backgroundColor = UIColor.secondarySystemFillColor;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = MIN(self.bounds.size.width, self.bounds.size.height) * 0.225;
}

- (void)setIconURL:(NSURL *)url name:(NSString *)name tintHex:(NSString *)tintHex {
    UIColor *tint = [ABTheme colorFromHex:tintHex fallback:ABTheme.accentColor];
    UIImage *cached = url ? [ABImageLoader cachedImageAtURL:url] : nil;
    self.image = cached ?: [ABImageLoader placeholderImageForName:name tint:tint];
    self.requestedURL = url;
    if (!url) return;
    __weak typeof(self) weakSelf = self;
    [ABImageLoader loadImageAtURL:url completion:^(UIImage *image) {
        // 单元格复用后旧请求回来不能盖掉新图标
        if (image && [weakSelf.requestedURL isEqual:url]) {
            if ([ABMotion enabled] && weakSelf.window) {
                [UIView transitionWithView:weakSelf duration:0.32
                                   options:UIViewAnimationOptionTransitionCrossDissolve
                                animations:^{ weakSelf.image = image; } completion:nil];
            } else {
                weakSelf.image = image;
            }
        }
    }];
}

@end

#pragma mark - Motion

@implementation ABMotion

+ (BOOL)enabled {
    return !UIAccessibilityIsReduceMotionEnabled();
}

+ (void)animateCell:(UITableViewCell *)cell atIndexPath:(NSIndexPath *)indexPath {
    if (![self enabled]) return;
    cell.contentView.alpha = 0;
    cell.contentView.transform = CGAffineTransformMakeTranslation(0, 10);
    NSTimeInterval delay = MIN(indexPath.row * 0.035, 0.28);
    [UIView animateWithDuration:0.42 delay:delay
         usingSpringWithDamping:0.86 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        cell.contentView.alpha = 1;
        cell.contentView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

+ (void)addEffectNamed:(NSString *)className toImageView:(UIImageView *)imageView {
    if (![self enabled]) return;
    if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion < 17) return;
    Class effectClass = NSClassFromString(className);
    if (!effectClass || ![imageView respondsToSelector:@selector(addSymbolEffect:)]) return;
    // NSSymbolEffect 禁止 new/init，必须用 +effect 工厂方法
    if (![effectClass respondsToSelector:@selector(effect)]) return;
    id effect = [effectClass performSelector:@selector(effect)];
    if (effect) [imageView performSelector:@selector(addSymbolEffect:) withObject:effect];
}

+ (void)bounceSymbolInImageView:(UIImageView *)imageView {
    [self addEffectNamed:@"NSSymbolBounceEffect" toImageView:imageView];
}

+ (void)pulseSymbolInImageView:(UIImageView *)imageView {
    [self addEffectNamed:@"NSSymbolPulseEffect" toImageView:imageView];
}

@end

#pragma mark - View controller helpers

@implementation UIViewController (ABHelpers)

- (void)ab_showError:(NSError *)error title:(NSString *)title {
    [ABTheme errorHaptic];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:error.localizedDescription ?: @"请稍后再试"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)ab_confirmTitle:(NSString *)title
                message:(NSString *)message
            actionTitle:(NSString *)actionTitle
            destructive:(BOOL)destructive
                handler:(void (^)(void))handler {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:actionTitle
        style:destructive ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) { if (handler) handler(); }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)ab_copyText:(NSString *)text toast:(NSString *)toast {
    if (text.length == 0) return;
    UIPasteboard.generalPasteboard.string = text;
    [ABTheme successHaptic];
    [ABToast show:toast ?: @"已复制" inView:self.view];
}

@end
