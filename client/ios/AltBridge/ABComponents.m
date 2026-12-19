#import "ABTheme.h"
#import "ABStore.h"
#import "ABLocalSource.h"
#import "ABComponents.h"

@interface ABAppCell ()
@property (nonatomic, strong) ABIconView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic, strong) UIButton *getButton;
@end

@implementation ABAppCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;

    _iconView = [ABIconView new];
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;

    _nameLabel = [UILabel new];
    _nameLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    _nameLabel.adjustsFontForContentSizeCategory = YES;
    _nameLabel.numberOfLines = 1;

    _subtitleLabel = [UILabel new];
    _subtitleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _subtitleLabel.textColor = UIColor.secondaryLabelColor;
    _subtitleLabel.adjustsFontForContentSizeCategory = YES;
    _subtitleLabel.numberOfLines = 1;

    _metaLabel = [UILabel new];
    _metaLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    _metaLabel.textColor = UIColor.tertiaryLabelColor;
    _metaLabel.adjustsFontForContentSizeCategory = YES;
    _metaLabel.numberOfLines = 1;

    UIStackView *stack = [[UIStackView alloc]
        initWithArrangedSubviews:@[_nameLabel, _subtitleLabel, _metaLabel]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 3;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    UIButtonConfiguration *getConfig = [UIButtonConfiguration tintedButtonConfiguration];
    getConfig.title = @"获取";
    getConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    getConfig.contentInsets = NSDirectionalEdgeInsetsMake(5, 14, 5, 14);
    getConfig.baseForegroundColor = ABTheme.accentColor;
    getConfig.titleTextAttributesTransformer =
        ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *attrs) {
            NSMutableDictionary *updated = [attrs mutableCopy];
            updated[NSFontAttributeName] =
                [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
            return updated;
        };
    __weak typeof(self) weakSelf = self;
    _getButton = [UIButton buttonWithConfiguration:getConfig
        primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            if (weakSelf.onGet) weakSelf.onGet();
        }]];
    _getButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_getButton];

    [self.contentView addSubview:_iconView];
    [self.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [_iconView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16],
        [_iconView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [_iconView.widthAnchor constraintEqualToConstant:48],
        [_iconView.heightAnchor constraintEqualToConstant:48],
        [_iconView.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.topAnchor constant:10],
        [_iconView.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-10],
        [stack.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:_getButton.leadingAnchor constant:-10],
        [_getButton.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-14],
        [_getButton.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [stack.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.topAnchor constant:10],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-10],
    ]];
    return self;
}

- (void)configureWithApp:(ABSourceApp *)app {
    [self configureWithApp:app showOrigin:NO];
}

- (void)configureWithApp:(ABSourceApp *)app showOrigin:(BOOL)showOrigin {
    self.nameLabel.text = app.name;
    self.getButton.hidden = app.latestVersion.downloadURL.length == 0;
    // 只保留真实功能副标题；「应用名 · by 作者」这类不显示，作者在详情页看
    NSString *subtitle = app.subtitle;
    if ([subtitle hasPrefix:app.name] ||
        [subtitle hasPrefix:@"by "] ||
        [subtitle isEqualToString:app.developerName]) {
        subtitle = nil;
    }
    self.subtitleLabel.text = subtitle;
    self.subtitleLabel.hidden = subtitle.length == 0;

    ABAppVersion *version = app.latestVersion;
    NSMutableAttributedString *meta = [NSMutableAttributedString new];
    UIFont *metaFont = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    if (version) {
        [meta appendAttributedString:[[NSAttributedString alloc]
            initWithString:[NSString stringWithFormat:@"v%@", version.displayVersion]
                attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:metaFont.pointSize
                                                                     weight:UIFontWeightSemibold],
                             NSForegroundColorAttributeName: ABTheme.accentColor}]];
        NSMutableArray *rest = [NSMutableArray array];
        if (version.date) [rest addObject:[ABTheme formatRelativeDate:version.date]];
        if (version.size > 0) [rest addObject:[ABTheme formatBytes:version.size]];
        if (showOrigin && app.origin == ABAppOriginSelfBuilt) [rest addObject:@"自建"];
        if (showOrigin && app.origin == ABAppOriginThirdParty) [rest addObject:@"三方"];
        if (rest.count > 0) {
            [meta appendAttributedString:[[NSAttributedString alloc]
                initWithString:[@"  ·  " stringByAppendingString:
                                [rest componentsJoinedByString:@"  ·  "]]
                    attributes:@{NSFontAttributeName: metaFont,
                                 NSForegroundColorAttributeName: UIColor.tertiaryLabelColor}]];
        }
    }
    self.metaLabel.attributedText = meta;
    self.metaLabel.hidden = meta.length == 0;

    NSURL *iconURL = app.iconURL.length > 0 ? [NSURL URLWithString:app.iconURL] : nil;
    [self.iconView setIconURL:iconURL name:app.name tintHex:app.tintColor];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@，%@，%@",
        app.name, subtitle ?: @"", self.metaLabel.text ?: @""];
}

@end

@interface ABRepoCell ()
@property (nonatomic, strong) ABIconView *iconView;
@property (nonatomic, strong) UILabel *repoLabel;
@property (nonatomic, strong) UILabel *ownerLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic, strong) UILabel *hiddenBadge;
@end

@implementation ABRepoCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;

    _iconView = [ABIconView new];
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.layer.cornerRadius = 20; // 头像是圆的，和应用图标区分

    _repoLabel = [UILabel new];
    _repoLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    _repoLabel.adjustsFontForContentSizeCategory = YES;

    _ownerLabel = [UILabel new];
    _ownerLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _ownerLabel.textColor = UIColor.secondaryLabelColor;
    _ownerLabel.adjustsFontForContentSizeCategory = YES;
    _ownerLabel.numberOfLines = 2;

    _metaLabel = [UILabel new];
    _metaLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    _metaLabel.textColor = UIColor.tertiaryLabelColor;
    _metaLabel.adjustsFontForContentSizeCategory = YES;
    _metaLabel.numberOfLines = 1;

    UIStackView *stack = [[UIStackView alloc]
        initWithArrangedSubviews:@[_repoLabel, _ownerLabel, _metaLabel]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 1;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    _hiddenBadge = [UILabel new];
    _hiddenBadge.text = @"已隐藏";
    _hiddenBadge.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption2];
    _hiddenBadge.textColor = UIColor.secondaryLabelColor;
    _hiddenBadge.backgroundColor = UIColor.secondarySystemFillColor;
    _hiddenBadge.layer.cornerRadius = 8;
    _hiddenBadge.layer.cornerCurve = kCACornerCurveContinuous;
    _hiddenBadge.clipsToBounds = YES;
    _hiddenBadge.textAlignment = NSTextAlignmentCenter;
    _hiddenBadge.translatesAutoresizingMaskIntoConstraints = NO;

    [self.contentView addSubview:_iconView];
    [self.contentView addSubview:stack];
    [self.contentView addSubview:_hiddenBadge];
    [NSLayoutConstraint activateConstraints:@[
        [_iconView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16],
        [_iconView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [_iconView.widthAnchor constraintEqualToConstant:48],
        [_iconView.heightAnchor constraintEqualToConstant:48],
        [_iconView.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.topAnchor constant:8],
        [_iconView.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-8],
        [stack.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:12],
        [stack.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [stack.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.topAnchor constant:10],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-10],
        [_hiddenBadge.leadingAnchor constraintGreaterThanOrEqualToAnchor:stack.trailingAnchor constant:8],
        [_hiddenBadge.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16],
        [_hiddenBadge.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [_hiddenBadge.widthAnchor constraintEqualToConstant:52],
        [_hiddenBadge.heightAnchor constraintEqualToConstant:22],
    ]];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.iconView.layer.cornerRadius = 12;
}

- (void)configureWithRepo:(NSString *)repo hidden:(BOOL)hidden {
    [self configureWithRepo:repo hidden:hidden app:nil];
}

- (void)configureWithRepo:(NSString *)repo hidden:(BOOL)hidden app:(ABSourceApp *)app {
    NSArray<NSString *> *parts = [repo componentsSeparatedByString:@"/"];
    NSString *owner = parts.count > 0 ? parts[0] : repo;
    NSString *name = parts.count > 1 ? parts[1] : repo;
    self.hiddenBadge.hidden = !hidden;
    if (app) {
        // 主：应用名；次：副标题/开发者（最多两行）；弱：仓库 · 版本
        self.repoLabel.text = app.name;
        NSString *sub = app.subtitle.length > 0 ? app.subtitle : app.developerName;
        self.ownerLabel.text = sub;
        self.ownerLabel.hidden = sub.length == 0;
        NSMutableArray *meta = [NSMutableArray arrayWithObject:repo];
        if (app.latestVersion) {
            [meta addObject:[NSString stringWithFormat:@"v%@", app.latestVersion.displayVersion]];
        }
        self.metaLabel.text = [meta componentsJoinedByString:@"  ·  "];
        self.metaLabel.hidden = NO;
        NSURL *icon = app.iconURL.length > 0 ? [NSURL URLWithString:app.iconURL] : nil;
        [self.iconView setIconURL:icon name:app.name tintHex:app.tintColor];
    } else {
        self.repoLabel.text = name;
        self.ownerLabel.text = owner;
        self.ownerLabel.hidden = NO;
        self.metaLabel.text = hidden ? @"已隐藏，不在源里" : @"源里暂未生成应用";
        self.metaLabel.hidden = NO;
        NSURL *avatar = [NSURL URLWithString:
            [NSString stringWithFormat:@"https://github.com/%@.png?size=96", owner]];
        [self.iconView setIconURL:avatar name:owner tintHex:nil];
    }
    self.repoLabel.textColor = hidden ? UIColor.secondaryLabelColor : UIColor.labelColor;
    self.accessibilityLabel = hidden
        ? [NSString stringWithFormat:@"%@，已隐藏", repo] : repo;
}

@end

@implementation ABCells

/// 设置页那种彩色圆角底 + 白色 SF Symbol，自己画一张图最稳妥
+ (UIImage *)badgeImageWithSymbol:(NSString *)symbol color:(UIColor *)color {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%@-%@", symbol, color];
    UIImage *cached = [cache objectForKey:key];
    if (cached) return cached;

    CGSize size = CGSizeMake(30, 30);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 30, 30)
                                                        cornerRadius:7];
        [color setFill];
        [path fill];
        UIImage *glyph = [[ABTheme symbol:symbol pointSize:15 weight:UIImageSymbolWeightSemibold]
            imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        CGSize glyphSize = glyph.size;
        [glyph drawInRect:CGRectMake((30 - glyphSize.width) / 2,
                                     (30 - glyphSize.height) / 2,
                                     glyphSize.width, glyphSize.height)];
    }];
    [cache setObject:image forKey:key];
    return image;
}

+ (UIListContentConfiguration *)contentWithTitle:(NSString *)title
                                       subtitle:(NSString *)subtitle
                                         symbol:(NSString *)symbol
                                          color:(UIColor *)color {
    UIListContentConfiguration *content = [UIListContentConfiguration cellConfiguration];
    content.text = title;
    content.secondaryText = subtitle;
    content.image = [self badgeImageWithSymbol:symbol color:color];
    content.imageProperties.reservedLayoutSize = CGSizeMake(30, 30);
    content.imageProperties.maximumSize = CGSizeMake(30, 30);
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(10, 16, 10, 16);
    return content;
}

+ (UITableViewCell *)valueCellWithTitle:(NSString *)title
                                  value:(NSString *)value
                                 symbol:(NSString *)symbol
                                  color:(UIColor *)color
                             disclosure:(BOOL)disclosure {
    UITableViewCell *cell = [UITableViewCell new];
    UIListContentConfiguration *content =
        [self contentWithTitle:title subtitle:nil symbol:symbol color:color];
    cell.contentConfiguration = content;
    // 统一自绘 accessory：值 + 固定宽度箭头槽，所有行箭头右边缘/大小一致，不错位
    if (value.length > 0 || disclosure) {
        NSMutableArray<UIView *> *parts = [NSMutableArray array];
        if (value.length > 0) {
            UILabel *valueLabel = [UILabel new];
            valueLabel.text = value;
            valueLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
            valueLabel.textColor = UIColor.secondaryLabelColor;
            valueLabel.adjustsFontForContentSizeCategory = YES;
            [parts addObject:valueLabel];
        }
        if (disclosure) {
            UIImageView *chevron = [[UIImageView alloc] initWithImage:
                [ABTheme symbol:@"chevron.right" pointSize:13
                         weight:UIImageSymbolWeightSemibold]];
            chevron.tintColor = UIColor.tertiaryLabelColor;
            chevron.contentMode = UIViewContentModeCenter;
            [chevron.widthAnchor constraintEqualToConstant:14].active = YES;
            [parts addObject:chevron];
        }
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:parts];
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.spacing = 6;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.frame = CGRectMake(0, 0, [stack systemLayoutSizeFittingSize:
            UILayoutFittingCompressedSize].width, 30);
        cell.accessoryView = stack;
    }
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

@end

@implementation ABLCSign
+ (NSString *)encode:(NSString *)s {
    NSMutableCharacterSet *allowed = [NSMutableCharacterSet alphanumericCharacterSet];
    [allowed addCharactersInString:@"-._~"];
    return [s stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}
+ (BOOL)importURL:(NSString *)url name:(NSString *)name sha256:(NSString *)sha256 {
    if (url.length == 0) return NO;
    NSString *fileName = name.length > 0 ? name : url.lastPathComponent;
    if (![fileName.lowercaseString hasSuffix:@".ipa"]) fileName = [fileName stringByAppendingString:@".ipa"];
    NSMutableString *link = [NSMutableString stringWithFormat:
        @"loadcontroller://import?url=%@&name=%@", [self encode:url], [self encode:fileName]];
    NSString *hex = [sha256 stringByReplacingOccurrencesOfString:@"sha256:" withString:@""];
    if (hex.length == 64) [link appendFormat:@"&sha256=%@", [self encode:hex.lowercaseString]];
    NSURL *target = [NSURL URLWithString:link];
    if (!target || ![UIApplication.sharedApplication canOpenURL:target]) return NO;
    [UIApplication.sharedApplication openURL:target options:@{} completionHandler:nil];
    return YES;
}
+ (NSString *)normalizeMirrorPrefix:(NSString *)prefix {
    NSString *p = [prefix stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    if (p.length == 0) return @"";
    if (![p.lowercaseString hasPrefix:@"http://"] && ![p.lowercaseString hasPrefix:@"https://"])
        p = [@"https://" stringByAppendingString:p];
    if (![p hasSuffix:@"/"]) p = [p stringByAppendingString:@"/"];
    return p;
}
+ (NSString *)mirrorURL:(NSString *)url prefix:(NSString *)prefix {
    NSString *p = [self normalizeMirrorPrefix:prefix];
    if (p.length == 0 || url.length == 0) return url;
    if ([url hasPrefix:p]) return url;
    NSString *host = [NSURL URLWithString:url].host.lowercaseString ?: @"";
    NSSet *hosts = [NSSet setWithArray:@[@"github.com", @"www.github.com",
                                         @"raw.githubusercontent.com"]];
    if (![hosts containsObject:host]) return url;
    return [p stringByAppendingString:url];
}
+ (void)presentImportFrom:(UIViewController *)vc
              directTitle:(NSString *)directTitle directURL:(NSString *)directURL
              mirrorTitle:(NSString *)mirrorTitle mirrorURL:(NSString *)mirrorURL
               mirrorHint:(NSString *)mirrorHint
                     name:(NSString *)name sha256:(NSString *)sha256 {
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"导入 LCSign"
                         message:@"选择下载方式"
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak UIViewController *weakVC = vc;
    [sheet addAction:[UIAlertAction actionWithTitle:directTitle
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            if (![self importURL:directURL name:name sha256:sha256])
                [ABToast show:@"没检测到 LCSign，请先安装 LCSign" inView:weakVC.view];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:mirrorTitle
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            if (mirrorURL.length == 0) {
                [ABToast show:mirrorHint ?: @"服务端未配置镜像" inView:weakVC.view];
                return;
            }
            if (![self importURL:mirrorURL name:name sha256:sha256])
                [ABToast show:@"没检测到 LCSign，请先安装 LCSign" inView:weakVC.view];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = vc.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(
        CGRectGetMidX(vc.view.bounds), CGRectGetMidY(vc.view.bounds), 1, 1);
    [vc presentViewController:sheet animated:YES completion:nil];
}
@end

@implementation ABIPAShare

+ (void)shareFrom:(UIViewController *)vc url:(NSString *)url name:(NSString *)name {
    NSURL *u = [NSURL URLWithString:url];
    if (!u) return;
    NSString *fileName = name.length > 0 ? name : u.lastPathComponent;
    if (![fileName.lowercaseString hasSuffix:@".ipa"]) fileName = [fileName stringByAppendingString:@".ipa"];
    UIProgressView *progress = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar];
    progress.progressTintColor = ABTheme.accentColor;
    progress.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *host = vc.navigationController.view ?: vc.view;
    [host addSubview:progress];
    [NSLayoutConstraint activateConstraints:@[
        [progress.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor],
        [progress.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
        [progress.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
    ]];
    [ABToast show:[NSString stringWithFormat:@"正在下载 %@…", fileName] inView:vc.view];
    __weak UIViewController *weakVC = vc;
    NSURLSessionDownloadTask *task = [NSURLSession.sharedSession downloadTaskWithURL:u
        completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [progress removeFromSuperview];
                if (error || !location) {
                    [ABToast showError:error ?: [NSError errorWithDomain:@"ABIPAShare" code:-1
                        userInfo:@{NSLocalizedDescriptionKey: @"下载失败"}] inView:weakVC.view];
                    return;
                }
                NSURL *dest = [NSURL fileURLWithPath:
                    [NSTemporaryDirectory() stringByAppendingPathComponent:fileName]];
                [NSFileManager.defaultManager removeItemAtURL:dest error:nil];
                NSError *moveError = nil;
                if (![NSFileManager.defaultManager moveItemAtURL:location toURL:dest error:&moveError]) {
                    [ABToast showError:moveError inView:weakVC.view];
                    return;
                }
                [ABTheme successHaptic];
                UIActivityViewController *share = [[UIActivityViewController alloc]
                    initWithActivityItems:@[dest] applicationActivities:nil];
                share.popoverPresentationController.sourceView = weakVC.view;
                share.popoverPresentationController.sourceRect = CGRectMake(
                    CGRectGetMidX(weakVC.view.bounds), CGRectGetMidY(weakVC.view.bounds), 1, 1);
                [weakVC presentViewController:share animated:YES completion:nil];
            });
        }];
    [task resume];
    // 进度轮询更新进度条，简单可靠
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        while (task.state == NSURLSessionTaskStateRunning) {
            double f = task.progress.fractionCompleted;
            dispatch_async(dispatch_get_main_queue(), ^{ progress.progress = (float)f; });
            [NSThread sleepForTimeInterval:0.2];
        }
    });
}

@end

@implementation ABRecommendedSourcesViewController {
    NSMutableSet<NSString *> *_selected;
}

+ (NSArray<NSDictionary *> *)sources {
    return @[
        @{@"name": @"AltStore 官方源", @"desc": @"AltStore / Delta 等官方应用",
          @"url": @"https://apps.altstore.io"},
        @{@"name": @"SideStore 官方源", @"desc": @"SideStore 官方应用",
          @"url": @"https://apps.sidestore.io"},
        @{@"name": @"Provenance", @"desc": @"多平台游戏模拟器",
          @"url": @"https://provenance-emu.com/apps.json"},
        @{@"name": @"OatmealDome", @"desc": @"DolphiniOS（GameCube / Wii 模拟器）",
          @"url": @"https://altstore.oatmealdome.me"},
    ];
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) _selected = [NSMutableSet set];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"推荐源";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                             target:self action:@selector(cancelTapped)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"订阅" style:UIBarButtonItemStyleDone
               target:self action:@selector(subscribeTapped)];
    self.navigationItem.rightBarButtonItem.enabled = NO;
}

- (void)cancelTapped { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)subscribeTapped {
    NSMutableArray *feeds = [ABStore.shared.localFeeds mutableCopy];
    for (NSString *url in _selected) {
        if (![feeds containsObject:url]) [feeds addObject:url];
    }
    ABStore.shared.localFeeds = feeds;
    [ABLocalSource invalidateCache];
    [ABTheme successHaptic];
    __weak typeof(self) weakSelf = self;
    [self dismissViewControllerAnimated:YES completion:^{
        if (weakSelf.onSubscribed) weakSelf.onSubscribed();
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.class sources].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @"常见可信源，勾选后订阅";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"订阅后应用会合并进商店列表，可在「源」页随时取消订阅。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *source = [self.class sources][indexPath.row];
    UITableViewCell *cell = [UITableViewCell new];
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = source[@"name"];
    content.secondaryText = source[@"desc"];
    cell.contentConfiguration = content;
    BOOL subscribed = [ABStore.shared.localFeeds containsObject:source[@"url"]];
    BOOL selected = [_selected containsObject:source[@"url"]];
    cell.accessoryType = (subscribed || selected)
        ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.selectionStyle = subscribed ? UITableViewCellSelectionStyleNone
                                    : UITableViewCellSelectionStyleDefault;
    if (subscribed) content.secondaryText = [source[@"desc"] stringByAppendingString:@" · 已订阅"];
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *url = [self.class sources][indexPath.row][@"url"];
    if ([ABStore.shared.localFeeds containsObject:url]) return;
    if ([_selected containsObject:url]) [_selected removeObject:url];
    else [_selected addObject:url];
    self.navigationItem.rightBarButtonItem.enabled = _selected.count > 0;
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

@end
