#import "ABAppDetailViewController.h"
#import "ABTheme.h"
#import "ABComponents.h"
#import "ABAPIClient.h"
#import <SafariServices/SafariServices.h>

typedef NS_ENUM(NSInteger, ABDetailSection) {
    ABDetailSectionHero = 0,
    ABDetailSectionActions,
    ABDetailSectionAbout,
    ABDetailSectionScreenshots,
    ABDetailSectionVersions,
    ABDetailSectionInfo,
    ABDetailSectionCount,
};

@interface ABAppDetailViewController ()
@property (nonatomic, strong) ABSourceApp *app;
@end

@implementation ABAppDetailViewController

- (instancetype)initWithApp:(ABSourceApp *)app {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) _app = app;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.app.name;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    NSMutableArray *actions = [NSMutableArray array];
    if (self.app.sourceURL.length > 0) {
        [actions addObject:[UIAction actionWithTitle:@"查看来源仓库"
                                               image:[UIImage systemImageNamed:@"chevron.left.forwardslash.chevron.right"]
                                          identifier:nil
                                             handler:^(__kindof UIAction *action) {
            [self openURLString:self.app.sourceURL];
        }]];
    }
    [actions addObject:[UIAction actionWithTitle:@"复制 Bundle ID"
                                           image:[UIImage systemImageNamed:@"doc.on.doc"]
                                      identifier:nil
                                         handler:^(__kindof UIAction *action) {
        [self ab_copyText:self.app.bundleIdentifier toast:@"Bundle ID 已复制"];
    }]];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"]
                 menu:[UIMenu menuWithChildren:actions]];
}

- (void)openURLString:(NSString *)string {
    NSURL *url = [NSURL URLWithString:string];
    if (!url) return;
    if ([url.scheme hasPrefix:@"http"]) {
        SFSafariViewController *safari = [[SFSafariViewController alloc] initWithURL:url];
        safari.preferredControlTintColor = ABTheme.accentColor;
        [self presentViewController:safari animated:YES completion:nil];
    } else {
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
    }
}

#pragma mark - Sections

- (BOOL)sectionVisible:(ABDetailSection)section {
    switch (section) {
        case ABDetailSectionHero: return YES;
        case ABDetailSectionActions: return self.app.latestVersion.downloadURL.length > 0;
        case ABDetailSectionAbout: return self.app.localizedDescription.length > 0;
        case ABDetailSectionScreenshots: return self.app.screenshotURLs.count > 0;
        case ABDetailSectionVersions: return self.app.versions.count > 0;
        case ABDetailSectionInfo: return YES;
        default: return NO;
    }
}

- (ABDetailSection)sectionAtIndex:(NSInteger)index {
    NSInteger current = -1;
    for (NSInteger section = 0; section < ABDetailSectionCount; section++) {
        if ([self sectionVisible:(ABDetailSection)section]) {
            current++;
            if (current == index) return (ABDetailSection)section;
        }
    }
    return ABDetailSectionHero;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    NSInteger count = 0;
    for (NSInteger section = 0; section < ABDetailSectionCount; section++) {
        if ([self sectionVisible:(ABDetailSection)section]) count++;
    }
    return count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch ([self sectionAtIndex:section]) {
        case ABDetailSectionVersions: return self.app.versions.count;
        case ABDetailSectionInfo: return [self infoRows].count;
        case ABDetailSectionActions: return 4;
        default: return 1;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch ([self sectionAtIndex:section]) {
        case ABDetailSectionAbout: return @"关于";
        case ABDetailSectionScreenshots: return @"预览";
        case ABDetailSectionVersions: return @"版本历史";
        case ABDetailSectionInfo: return @"信息";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if ([self sectionAtIndex:section] == ABDetailSectionActions) {
        return @"点「导入 LCSign」可一键导入 LCSign 签名安装；「分享 IPA」下载后可用系统分享交给 Gnoix 等自签工具。";
    }
    if ([self sectionAtIndex:section] == ABDetailSectionVersions &&
        self.app.latestVersion.sha256.length > 0) {
        return @"点任意版本可以复制它的下载链接或 SHA256 校验值。";
    }
    return nil;
}

- (NSArray<NSDictionary *> *)infoRows {
    NSMutableArray *rows = [NSMutableArray array];
    ABAppVersion *version = self.app.latestVersion;
    if (self.app.developerName.length > 0) {
        [rows addObject:@{@"title": @"开发者", @"value": self.app.developerName}];
    }
    if (version) {
        [rows addObject:@{@"title": @"版本", @"value": version.displayVersion}];
        if (version.size > 0) {
            [rows addObject:@{@"title": @"大小", @"value": [ABTheme formatBytes:version.size]}];
        }
        if (version.date) {
            [rows addObject:@{@"title": @"更新日期", @"value": [ABTheme formatDate:version.date]}];
        }
        if (version.minOSVersion.length > 0) {
            [rows addObject:@{@"title": @"需要 iOS", @"value":
                [NSString stringWithFormat:@"%@ 或更高版本", version.minOSVersion]}];
        }
    }
    if (self.app.category.length > 0) {
        [rows addObject:@{@"title": @"类别", @"value": self.app.category}];
    }
    [rows addObject:@{@"title": @"Bundle ID", @"value": self.app.bundleIdentifier}];
    return rows;
}

#pragma mark - Cells

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch ([self sectionAtIndex:indexPath.section]) {
        case ABDetailSectionHero: return [self heroCell];
        case ABDetailSectionActions: return [self actionCellAtRow:indexPath.row];
        case ABDetailSectionAbout: return [self aboutCell];
        case ABDetailSectionScreenshots: return [self screenshotsCell];
        case ABDetailSectionVersions: return [self versionCellAtRow:indexPath.row];
        case ABDetailSectionInfo: return [self infoCellAtRow:indexPath.row];
        default: return [UITableViewCell new];
    }
}

- (UITableViewCell *)heroCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    ABIconView *icon = [ABIconView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    NSURL *iconURL = self.app.iconURL.length > 0 ? [NSURL URLWithString:self.app.iconURL] : nil;
    [icon setIconURL:iconURL name:self.app.name tintHex:self.app.tintColor];

    UILabel *name = [UILabel new];
    name.text = self.app.name;
    name.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    name.adjustsFontForContentSizeCategory = YES;
    name.numberOfLines = 0;

    UILabel *subtitle = [UILabel new];
    subtitle.text = self.app.subtitle.length > 0 ? self.app.subtitle : self.app.developerName;
    subtitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.numberOfLines = 0;

    ABAppVersion *version = self.app.latestVersion;
    NSMutableArray *meta = [NSMutableArray array];
    if (version) {
        [meta addObject:[NSString stringWithFormat:@"v%@", version.displayVersion]];
        if (version.size > 0) [meta addObject:[ABTheme formatBytes:version.size]];
        if (version.date) [meta addObject:[ABTheme formatRelativeDate:version.date]];
    }
    UILabel *metaLabel = [UILabel new];
    metaLabel.text = [meta componentsJoinedByString:@"  ·  "];
    metaLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    metaLabel.textColor = ABTheme.accentColor;
    metaLabel.adjustsFontForContentSizeCategory = YES;

    UIStackView *stack = [[UIStackView alloc]
        initWithArrangedSubviews:@[name, subtitle, metaLabel]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 4;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    [cell.contentView addSubview:icon];
    [cell.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [icon.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
        [icon.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:16],
        [icon.bottomAnchor constraintLessThanOrEqualToAnchor:cell.contentView.bottomAnchor constant:-16],
        [icon.widthAnchor constraintEqualToConstant:84],
        [icon.heightAnchor constraintEqualToConstant:84],
        [stack.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
        [stack.centerYAnchor constraintEqualToAnchor:icon.centerYAnchor],
        [stack.topAnchor constraintGreaterThanOrEqualToAnchor:cell.contentView.topAnchor constant:16],
        [stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-16],
    ]];
    return cell;
}

- (UITableViewCell *)actionCellAtRow:(NSInteger)row {
    UITableViewCell *cell = [UITableViewCell new];
    if (row == 0) {
        cell.contentConfiguration = [ABCells contentWithTitle:@"导入 LCSign"
                                                      subtitle:nil
                                                        symbol:@"square.and.arrow.down"
                                                         color:ABTheme.accentColor];
    } else if (row == 1) {
        cell.contentConfiguration = [ABCells contentWithTitle:@"分享 IPA"
                                                      subtitle:nil
                                                        symbol:@"square.and.arrow.up"
                                                         color:ABTheme.accentColor];
    } else if (row == 2) {
        cell.contentConfiguration = [ABCells contentWithTitle:@"复制 IPA 下载链接"
                                                      subtitle:nil
                                                        symbol:@"link"
                                                         color:ABTheme.accentColor];
    } else {
        cell.contentConfiguration = [ABCells contentWithTitle:@"在浏览器中打开下载链接"
                                                      subtitle:nil
                                                        symbol:@"safari"
                                                         color:UIColor.systemBlueColor];
    }
    return cell;
}

- (UITableViewCell *)aboutCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UILabel *label = [UILabel new];
    label.text = self.app.localizedDescription;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:14],
        [label.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-14],
        [label.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
        [label.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
    ]];
    return cell;
}

- (UITableViewCell *)screenshotsCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UIScrollView *scrollView = [UIScrollView new];
    scrollView.showsHorizontalScrollIndicator = NO;
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:scrollView];

    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:stack];

    for (NSString *urlString in self.app.screenshotURLs) {
        ABIconView *shot = [ABIconView new];
        shot.contentMode = UIViewContentModeScaleAspectFill;
        shot.layer.cornerRadius = 16;
        shot.translatesAutoresizingMaskIntoConstraints = NO;
        [shot setIconURL:[NSURL URLWithString:urlString] name:self.app.name tintHex:self.app.tintColor];
        [stack addArrangedSubview:shot];
        [NSLayoutConstraint activateConstraints:@[
            [shot.widthAnchor constraintEqualToConstant:180],
            [shot.heightAnchor constraintEqualToConstant:320],
        ]];
    }
    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12],
        [scrollView.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-12],
        [scrollView.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor constant:-16],
    ]];
    return cell;
}

- (UITableViewCell *)versionCellAtRow:(NSInteger)row {
    ABAppVersion *version = self.app.versions[row];
    UITableViewCell *cell = [UITableViewCell new];
    NSMutableArray *detail = [NSMutableArray array];
    if (version.date) [detail addObject:[ABTheme formatDate:version.date]];
    if (version.size > 0) [detail addObject:[ABTheme formatBytes:version.size]];
    if (version.minOSVersion.length > 0) {
        [detail addObject:[NSString stringWithFormat:@"iOS %@+", version.minOSVersion]];
    }
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = [NSString stringWithFormat:@"版本 %@", version.displayVersion];
    if (row == 0) content.text = [content.text stringByAppendingString:@"  ·  最新"];
    content.secondaryText = [detail componentsJoinedByString:@"  ·  "];
    cell.contentConfiguration = content;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (UITableViewCell *)infoCellAtRow:(NSInteger)row {
    NSDictionary *info = [self infoRows][row];
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UIListContentConfiguration *content = [UIListContentConfiguration valueCellConfiguration];
    content.text = info[@"title"];
    content.secondaryText = info[@"value"];
    cell.contentConfiguration = content;
    return cell;
}

#pragma mark - Selection

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    ABDetailSection section = [self sectionAtIndex:indexPath.section];
    if (section == ABDetailSectionActions) {
        NSString *url = self.app.latestVersion.downloadURL;
        if (indexPath.row == 0) {
            [self importVersionToLCSign:self.app.latestVersion];
        } else if (indexPath.row == 1) {
            [ABIPAShare shareFrom:self url:url name:url.lastPathComponent];
        } else if (indexPath.row == 2) {
            [self ab_copyText:url toast:@"下载链接已复制"];
        } else {
            [self openURLString:url];
        }
    } else if (section == ABDetailSectionVersions) {
        ABAppVersion *version = self.app.versions[indexPath.row];
        UIAlertController *sheet = [UIAlertController
            alertControllerWithTitle:[NSString stringWithFormat:@"版本 %@", version.displayVersion]
                             message:version.localizedDescription.length > 0
                                 ? version.localizedDescription : nil
                      preferredStyle:UIAlertControllerStyleActionSheet];
        if (version.downloadURL.length > 0) {
            [sheet addAction:[UIAlertAction actionWithTitle:@"导入 LCSign"
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                    [self importVersionToLCSign:version];
                }]];
            [sheet addAction:[UIAlertAction actionWithTitle:@"分享 IPA"
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                    [ABIPAShare shareFrom:self url:version.downloadURL
                                     name:version.downloadURL.lastPathComponent];
                }]];
            [sheet addAction:[UIAlertAction actionWithTitle:@"复制下载链接"
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                    [self ab_copyText:version.downloadURL toast:@"下载链接已复制"];
                }]];
            [sheet addAction:[UIAlertAction actionWithTitle:@"在浏览器中打开"
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                    [self openURLString:version.downloadURL];
                }]];
        }
        if (version.sha256.length > 0) {
            [sheet addAction:[UIAlertAction actionWithTitle:@"复制 SHA256"
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                    [self ab_copyText:version.sha256 toast:@"SHA256 已复制"];
                }]];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        sheet.popoverPresentationController.sourceView =
            [tableView cellForRowAtIndexPath:indexPath];
        sheet.popoverPresentationController.sourceRect =
            [tableView cellForRowAtIndexPath:indexPath].bounds;
        [self presentViewController:sheet animated:YES completion:nil];
    }
}

- (void)importVersionToLCSign:(ABAppVersion *)version {
    NSString *name = version.downloadURL.lastPathComponent;
    __weak typeof(self) weakSelf = self;
    // 镜像前缀来自服务端配置（config.proxy），和服务端 proxify 的拼法一致
    [ABAPIClient.shared fetchConfigWithCompletion:^(ABConfig *config, NSError *error) {
        NSString *prefix = [ABLCSign normalizeMirrorPrefix:config.proxy];
        NSString *mirror = prefix.length > 0
            ? [ABLCSign mirrorURL:version.downloadURL prefix:prefix] : nil;
        if (mirror && [mirror isEqualToString:version.downloadURL]) mirror = nil;
        NSString *mirrorTitle = prefix.length > 0
            ? [NSString stringWithFormat:@"使用镜像（%@）",
               [NSURL URLWithString:prefix].host ?: prefix]
            : @"使用镜像（服务端未配置）";
        [ABLCSign presentImportFrom:weakSelf
                        directTitle:@"直连下载" directURL:version.downloadURL
                        mirrorTitle:mirrorTitle mirrorURL:mirror
                         mirrorHint:@"服务端未配置镜像，到「服务端」页设置 GitHub 镜像加速"
                               name:name sha256:version.sha256];
    }];
}

@end
