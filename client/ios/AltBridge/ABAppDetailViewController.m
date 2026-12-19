#import "ABAppDetailViewController.h"
#import "ABTheme.h"
#import "ABComponents.h"
#import "ABAPIClient.h"
#import <SafariServices/SafariServices.h>

typedef NS_ENUM(NSInteger, ABDetailSection) {
    ABDetailSectionHero = 0,
    ABDetailSectionInfoStrip,
    ABDetailSectionAbout,
    ABDetailSectionScreenshots,
    ABDetailSectionVersions,
    ABDetailSectionInfo,
    ABDetailSectionCount,
};

@interface ABAppDetailViewController ()
@property (nonatomic, strong) ABSourceApp *app;
@property (nonatomic, assign) BOOL aboutExpanded;
@end

@implementation ABAppDetailViewController

- (instancetype)initWithApp:(ABSourceApp *)app {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) _app = app;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.app.name;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.tableView.backgroundColor = UIColor.systemBackgroundColor;
    self.tableView.separatorColor = UIColor.separatorColor;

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
        case ABDetailSectionInfoStrip: return YES;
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
        case ABDetailSectionAbout: return self.app.sourceURL.length > 0 ? 2 : 1;
        case ABDetailSectionVersions: return self.app.versions.count;
        case ABDetailSectionInfo: return [self infoRows].count;
        case ABDetailSectionInfoStrip: return 1;
        default: return 1;
    }
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    NSString *title = [self tableView:tableView titleForHeaderInSection:section];
    if (title.length == 0) return nil;
    UIView *header = [UIView new];
    header.backgroundColor = UIColor.systemBackgroundColor;
    UILabel *label = [UILabel new];
    label.text = title;
    label.font = [UIFont systemFontOfSize:
        [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3].pointSize
        weight:UIFontWeightBold];
    label.adjustsFontForContentSizeCategory = YES;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [label.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16],
        [label.topAnchor constraintEqualToAnchor:header.topAnchor constant:12],
        [label.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-4],
    ]];
    return header;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return [self tableView:tableView titleForHeaderInSection:section].length > 0
        ? UITableViewAutomaticDimension : 0.01;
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
        case ABDetailSectionInfoStrip: return [self infoStripCell];
        case ABDetailSectionAbout:
            return indexPath.row == 0 ? [self aboutCell] : [self sourceLinkCell];
        case ABDetailSectionScreenshots: return [self screenshotsCell];
        case ABDetailSectionVersions: return [self versionCellAtRow:indexPath.row];
        case ABDetailSectionInfo: return [self infoCellAtRow:indexPath.row];
        default: return [UITableViewCell new];
    }
}

- (UITableViewCell *)heroCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = UIColor.systemBackgroundColor;
    cell.contentView.backgroundColor = UIColor.systemBackgroundColor;
    cell.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);

    ABIconView *icon = [ABIconView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    NSURL *iconURL = self.app.iconURL.length > 0 ? [NSURL URLWithString:self.app.iconURL] : nil;
    [icon setIconURL:iconURL name:self.app.name tintHex:self.app.tintColor];

    UILabel *name = [UILabel new];
    name.text = self.app.name;
    name.font = [UIFont systemFontOfSize:
        [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2].pointSize
        weight:UIFontWeightBold];
    name.adjustsFontForContentSizeCategory = YES;
    name.numberOfLines = 2;

    UILabel *subtitle = [UILabel new];
    NSString *subtitleText = self.app.subtitle;
    if ([subtitleText hasPrefix:self.app.name] || [subtitleText hasPrefix:@"by "] ||
        [subtitleText isEqualToString:self.app.developerName]) {
        subtitleText = self.app.developerName;
    }
    subtitle.text = subtitleText;
    subtitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.numberOfLines = 2;
    subtitle.hidden = subtitleText.length == 0;

    UIButtonConfiguration *getConfig = [UIButtonConfiguration filledButtonConfiguration];
    getConfig.title = @"获取";
    getConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    getConfig.contentInsets = NSDirectionalEdgeInsetsMake(7, 28, 7, 28);
    getConfig.baseBackgroundColor = ABTheme.accentColor;
    getConfig.baseForegroundColor = UIColor.whiteColor;
    getConfig.titleTextAttributesTransformer =
        ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *attrs) {
            NSMutableDictionary *updated = [attrs mutableCopy];
            updated[NSFontAttributeName] =
                [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
            return updated;
        };
    __weak typeof(self) weakSelf = self;
    UIButton *getButton = [UIButton buttonWithConfiguration:getConfig
        primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            [weakSelf presentGetActions];
        }]];
    getButton.hidden = self.app.latestVersion.downloadURL.length == 0;
    getButton.translatesAutoresizingMaskIntoConstraints = NO;
    [getButton setContentHuggingPriority:UILayoutPriorityRequired
                                 forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView *stack = [[UIStackView alloc]
        initWithArrangedSubviews:@[name, subtitle, getButton]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentLeading;
    stack.spacing = 5;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    [cell.contentView addSubview:icon];
    [cell.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [icon.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
        [icon.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:16],
        [icon.bottomAnchor constraintLessThanOrEqualToAnchor:cell.contentView.bottomAnchor constant:-16],
        [icon.widthAnchor constraintEqualToConstant:100],
        [icon.heightAnchor constraintEqualToConstant:100],
        [stack.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:16],
        [stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-16],
    ]];
    return cell;
}

- (void)presentGetActions {
    ABAppVersion *version = self.app.latestVersion;
    if (version.downloadURL.length == 0) return;
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:self.app.name
                         message:[NSString stringWithFormat:@"v%@ · %@",
                                  version.displayVersion,
                                  [ABTheme formatBytes:version.size]]
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"导入 LCSign"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf importVersionToLCSign:version];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"分享 IPA"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [ABIPAShare shareFrom:weakSelf url:version.downloadURL
                             name:version.downloadURL.lastPathComponent];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"复制下载链接"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf ab_copyText:version.downloadURL toast:@"下载链接已复制"];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"在浏览器中打开"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf openURLString:version.downloadURL];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (UITableViewCell *)infoStripCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = UIColor.systemBackgroundColor;
    cell.contentView.backgroundColor = UIColor.systemBackgroundColor;
    cell.separatorInset = UIEdgeInsetsMake(0, 16, 0, 16);

    ABAppVersion *version = self.app.latestVersion;
    NSArray *items = @[
        @[@"版本", version ? [NSString stringWithFormat:@"v%@", version.displayVersion] : @"—"],
        @[@"大小", version.size > 0 ? [ABTheme formatBytes:version.size] : @"—"],
        @[@"更新", version.date ? [ABTheme formatRelativeDate:version.date] : @"—"],
        @[@"来源", self.app.origin == ABAppOriginThirdParty ? @"三方源" : @"自建源"],
    ];
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSInteger i = 0; i < (NSInteger)items.count; i++) {
        UILabel *caption = [UILabel new];
        caption.text = items[i][0];
        caption.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption2];
        caption.textColor = UIColor.tertiaryLabelColor;
        caption.textAlignment = NSTextAlignmentCenter;
        caption.adjustsFontForContentSizeCategory = YES;
        UILabel *value = [UILabel new];
        value.text = items[i][1];
        value.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        value.textAlignment = NSTextAlignmentCenter;
        value.adjustsFontForContentSizeCategory = YES;
        value.numberOfLines = 1;
        value.adjustsFontSizeToFitWidth = YES;
        value.minimumScaleFactor = 0.7;
        UIStackView *column = [[UIStackView alloc]
            initWithArrangedSubviews:@[caption, value]];
        column.axis = UILayoutConstraintAxisVertical;
        column.spacing = 3;
        if (i > 0) {
            UIView *divider = [UIView new];
            divider.backgroundColor = UIColor.separatorColor;
            divider.translatesAutoresizingMaskIntoConstraints = NO;
            [column addSubview:divider];
            [NSLayoutConstraint activateConstraints:@[
                [divider.leadingAnchor constraintEqualToAnchor:column.leadingAnchor],
                [divider.topAnchor constraintEqualToAnchor:column.topAnchor constant:2],
                [divider.bottomAnchor constraintEqualToAnchor:column.bottomAnchor constant:-2],
                [divider.widthAnchor constraintEqualToConstant:0.5],
            ]];
        }
        [row addArrangedSubview:column];
    }
    [cell.contentView addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:8],
        [row.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-8],
        [row.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12],
        [row.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-12],
    ]];
    return cell;
}

- (NSString *)cleanedAboutText {
    NSString *text = self.app.localizedDescription ?: @"";
    // 服务端把「来源：<裸URL>」拼在描述末尾，去掉它，改用下面的可点行
    NSRegularExpression *regex = [NSRegularExpression
        regularExpressionWithPattern:@"\\s*来源[:：]\\s*https?://\\S+\\s*$"
                             options:0 error:nil];
    text = [regex stringByReplacingMatchesInString:text options:0
        range:NSMakeRange(0, text.length) withTemplate:@""];
    return [text stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (UITableViewCell *)aboutCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = UIColor.systemBackgroundColor;
    cell.contentView.backgroundColor = UIColor.systemBackgroundColor;
    cell.separatorInset = UIEdgeInsetsMake(0, 16, 0, 0);
    NSString *text = [self cleanedAboutText];
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:15];
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = self.aboutExpanded ? 0 : 3;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[label]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentLeading;
    stack.spacing = 4;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    if (text.length > 90) {
        UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
        config.title = self.aboutExpanded ? @"收起" : @"更多";
        config.contentInsets = NSDirectionalEdgeInsetsZero;
        config.baseForegroundColor = ABTheme.accentColor;
        config.titleTextAttributesTransformer =
            ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *attrs) {
                NSMutableDictionary *updated = [attrs mutableCopy];
                updated[NSFontAttributeName] =
                    [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
                return updated;
            };
        __weak typeof(self) weakSelf = self;
        UIButton *more = [UIButton buttonWithConfiguration:config
            primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
                weakSelf.aboutExpanded = !weakSelf.aboutExpanded;
                [weakSelf.tableView reloadData];
            }]];
        [stack addArrangedSubview:more];
    }
    [cell.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:8],
        [stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-8],
        [stack.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
    ]];
    return cell;
}

- (UITableViewCell *)sourceLinkCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.backgroundColor = UIColor.systemBackgroundColor;
    cell.contentView.backgroundColor = UIColor.systemBackgroundColor;
    cell.separatorInset = UIEdgeInsetsMake(0, 16, 0, 0);
    UIListContentConfiguration *content = [UIListContentConfiguration cellConfiguration];
    content.text = @"在 GitHub 查看";
    content.textProperties.color = ABTheme.accentColor;
    content.textProperties.font = [UIFont systemFontOfSize:15];
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(8, 16, 8, 16);
    cell.contentConfiguration = content;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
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
    content.textProperties.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    content.secondaryTextProperties.font = [UIFont systemFontOfSize:13];
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(7, 16, 7, 16);
    cell.backgroundColor = UIColor.systemBackgroundColor;
    cell.contentView.backgroundColor = UIColor.systemBackgroundColor;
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
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(8, 16, 8, 16);
    cell.backgroundColor = UIColor.systemBackgroundColor;
    cell.contentView.backgroundColor = UIColor.systemBackgroundColor;
    cell.contentConfiguration = content;
    return cell;
}

#pragma mark - Selection

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    ABDetailSection section = [self sectionAtIndex:indexPath.section];
    if (section == ABDetailSectionAbout && indexPath.row == 1) {
        [self openURLString:self.app.sourceURL];
        return;
    }
    if (section == ABDetailSectionVersions) {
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
                         mirrorHint:@"服务端未配置镜像，到「我的」页设置 GitHub 镜像加速"
                               name:name sha256:version.sha256];
    }];
}

@end
