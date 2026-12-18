#import "ABBrowseViewController.h"
#import "ABAppDetailViewController.h"
#import "ABConnectViewController.h"
#import "ABTheme.h"
#import "ABComponents.h"
#import "ABStore.h"
#import "ABAPIClient.h"
#import "ABDemoData.h"
#import "ABLocalSource.h"

typedef NS_ENUM(NSInteger, ABSortMode) {
    ABSortModeDefault = 0,
    ABSortModeRecent,
    ABSortModeName,
    ABSortModeSize,
};

@interface ABBrowseViewController () <UISearchResultsUpdating>
@property (nonatomic, strong, nullable) ABSource *source;
@property (nonatomic, strong) NSArray<ABSourceApp *> *visibleApps;
@property (nonatomic, assign) ABSortMode sortMode;
@property (nonatomic, strong, nullable) NSError *loadError;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, strong) UISearchController *searchController;
@end

@implementation ABBrowseViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) _sortMode = ABSortModeName; // 默认按名称升序
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ABStore.shared.localMode ? @"商店" : @"源应用";
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.visibleApps = @[];
    [self.tableView registerClass:ABAppCell.class forCellReuseIdentifier:@"app"];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"搜索源内应用、开发者或 Bundle ID";
    self.navigationItem.searchController = self.searchController;
    self.definesPresentationContext = YES;

    UIRefreshControl *refresh = [UIRefreshControl new];
    [refresh addTarget:self action:@selector(pullToRefresh)
      forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    [self updateNavButtons];
    [NSNotificationCenter.defaultCenter addObserver:self
        selector:@selector(connectionChanged)
            name:ABConnectionDidChangeNotification object:nil];
    [self reloadData];
}

- (void)connectionChanged {
    self.source = nil;
    self.loadError = nil;
    [self reloadData];
}

- (void)updateNavButtons {
    __weak typeof(self) weakSelf = self;
    NSArray *sortActions = @[
        [self sortAction:@"源内顺序" mode:ABSortModeDefault],
        [self sortAction:@"最近更新" mode:ABSortModeRecent],
        [self sortAction:@"名称" mode:ABSortModeName],
        [self sortAction:@"大小" mode:ABSortModeSize],
    ];
    UIMenu *sortMenu = [UIMenu menuWithTitle:@"排序" children:sortActions];
    UIBarButtonItem *sortButton = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"arrow.up.arrow.down"] menu:sortMenu];

    NSMutableArray *moreActions = [NSMutableArray array];
    [moreActions addObject:[UIAction actionWithTitle:@"强制刷新源"
        image:[UIImage systemImageNamed:@"arrow.clockwise"] identifier:nil
        handler:^(__kindof UIAction *action) { [weakSelf forceRefresh]; }]];
    [moreActions addObject:[UIAction actionWithTitle:@"复制源地址"
        image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil
        handler:^(__kindof UIAction *action) {
            NSString *url = ABStore.shared.serverURLString;
            if (url.length > 0) {
                [weakSelf ab_copyText:[url stringByAppendingString:@"/"]
                                toast:@"源地址已复制，粘贴到 SideStore / AltStore 即可"];
            } else {
                [ABToast show:@"连接服务器后才能复制源地址" inView:weakSelf.view];
            }
        }]];
    [moreActions addObject:[UIAction actionWithTitle:@"添加到 SideStore"
        image:[UIImage systemImageNamed:@"plus.app"] identifier:nil
        handler:^(__kindof UIAction *action) { [weakSelf addToStore:@"sidestore"]; }]];
    [moreActions addObject:[UIAction actionWithTitle:@"添加到 AltStore"
        image:[UIImage systemImageNamed:@"plus.app"] identifier:nil
        handler:^(__kindof UIAction *action) { [weakSelf addToStore:@"altstore"]; }]];

    UIBarButtonItem *moreButton = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"]
                 menu:[UIMenu menuWithChildren:moreActions]];
    self.navigationItem.rightBarButtonItems = @[moreButton, sortButton];
}

- (UIAction *)sortAction:(NSString *)title mode:(ABSortMode)mode {
    __weak typeof(self) weakSelf = self;
    UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil
        handler:^(__kindof UIAction *action) {
            weakSelf.sortMode = mode;
            [weakSelf applyFilterAndSort];
            [weakSelf updateNavButtons];
        }];
    action.state = self.sortMode == mode ? UIMenuElementStateOn : UIMenuElementStateOff;
    return action;
}

- (void)addToStore:(NSString *)scheme {
    NSString *server = ABStore.shared.serverURLString;
    if (server.length == 0) {
        [ABToast show:@"先连接你的 AltBridge 服务器" inView:self.view];
        return;
    }
    NSString *sourceURL = [server stringByAppendingString:@"/"];
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    NSString *encoded = [sourceURL stringByAddingPercentEncodingWithAllowedCharacters:allowed];
    NSURL *url = [NSURL URLWithString:
        [NSString stringWithFormat:@"%@://source?url=%@", scheme, encoded]];
    __weak typeof(self) weakSelf = self;
    [UIApplication.sharedApplication openURL:url options:@{}
        completionHandler:^(BOOL success) {
            if (!success) {
                [weakSelf ab_copyText:sourceURL
                    toast:@"没检测到这个应用，源地址已复制，手动粘贴添加即可"];
            }
        }];
}

#pragma mark - Loading

- (void)reloadData {
    if (ABStore.shared.demoMode) {
        self.source = ABDemoData.source;
        self.loadError = nil;
        [self applyFilterAndSort];
        [self updateEmptyState];
        return;
    }
    if (!ABStore.shared.isConnected && !ABStore.shared.localMode) {
        self.source = nil;
        [self applyFilterAndSort];
        [self updateEmptyState];
        return;
    }
    if (self.loading) return;
    self.loading = YES;
    if (!self.source) [self updateEmptyState];
    __weak typeof(self) weakSelf = self;
    if (ABStore.shared.localMode) {
        [ABLocalSource fetchForceRefresh:NO completion:^(ABSource *source, NSError *error) {
            weakSelf.loading = NO;
            [weakSelf.refreshControl endRefreshing];
            if (error) {
                if (!weakSelf.source) weakSelf.loadError = error;
                else [ABToast showError:error inView:weakSelf.view];
            } else {
                weakSelf.source = source;
                weakSelf.loadError = nil;
            }
            [weakSelf applyFilterAndSort];
            [weakSelf updateEmptyState];
        }];
        return;
    }
    [ABAPIClient.shared fetchSourceForceRefresh:NO
        completion:^(ABSource *source, NSError *error) {
            weakSelf.loading = NO;
            [weakSelf.refreshControl endRefreshing];
            if (error) {
                if (!weakSelf.source) weakSelf.loadError = error;
                else [ABToast showError:error inView:weakSelf.view];
            } else {
                weakSelf.source = source;
                weakSelf.loadError = nil;
            }
            [weakSelf applyFilterAndSort];
            [weakSelf updateEmptyState];
        }];
}

- (void)pullToRefresh {
    if (ABStore.shared.localMode) {
        [ABLocalSource invalidateCache];
        [self reloadData];
        return;
    }
    if (ABStore.shared.demoMode || !ABStore.shared.isConnected) {
        [self.refreshControl endRefreshing];
        [self reloadData];
        return;
    }
    [self reloadData];
}

- (void)forceRefresh {
    if (ABStore.shared.demoMode) {
        [ABToast show:@"演示模式下没有服务器可刷新" inView:self.view];
        return;
    }
    if (ABStore.shared.localMode) {
        [ABLocalSource invalidateCache];
        [self reloadData];
        return;
    }
    if (!ABStore.shared.isConnected) {
        [self presentConnect];
        return;
    }
    [ABToast show:@"正在让服务器重建源，可能需要一会儿…" inView:self.view];
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared refreshSourceWithCompletion:^(ABSource *source, NSError *error) {
        if (error) {
            [ABToast showError:error inView:weakSelf.view];
            return;
        }
        weakSelf.source = source;
        weakSelf.loadError = nil;
        [weakSelf applyFilterAndSort];
        [weakSelf updateEmptyState];
        [ABTheme successHaptic];
        [ABToast show:@"源已刷新" inView:weakSelf.view];
    }];
}

- (void)presentRecommendedSources {
    ABRecommendedSourcesViewController *picker = [ABRecommendedSourcesViewController new];
    __weak typeof(self) weakSelf = self;
    picker.onSubscribed = ^{ [weakSelf reloadData]; };
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)presentConnect {
    ABConnectViewController *connect = [ABConnectViewController new];
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:connect];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)updateEmptyState {
    if (self.source && self.visibleApps.count > 0) {
        self.tableView.backgroundView = nil;
        return;
    }
    ABEmptyView *empty;
    __weak typeof(self) weakSelf = self;
    if (ABStore.shared.localMode && ABStore.shared.localRepos.count == 0 &&
        ABStore.shared.localFeeds.count == 0) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"bag"
            title:@"本地商店还是空的"
            message:@"订阅推荐源，或到「收录」页添加 GitHub 仓库，这里就会列出应用。"
            actionTitle:@"选择推荐源"];
        empty.actionHandler = ^{ [weakSelf presentRecommendedSources]; };
    } else if (!ABStore.shared.isConnected && !ABStore.shared.demoMode && !ABStore.shared.localMode) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"server.rack"
            title:@"还没有连接服务器"
            message:@"连接你的 AltBridge 服务器管理源，或者切换到本地模式直接逛 GitHub Release。"
            actionTitle:@"连接服务器"];
        empty.actionHandler = ^{ [weakSelf presentConnect]; };
    } else if (self.loading && !self.source) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"arrow.triangle.2.circlepath"
            title:@"正在读取源数据"
            message:@"服务器冷启动时重建源需要 10~60 秒，请稍等。"
            actionTitle:nil];
    } else if (self.loadError) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"wifi.exclamationmark"
            title:@"加载失败"
            message:self.loadError.localizedDescription
            actionTitle:@"重试"];
        empty.actionHandler = ^{ [weakSelf reloadData]; };
    } else if (self.searchController.searchBar.text.length > 0) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"magnifyingglass"
            title:@"源内没有匹配的应用"
            message:@"换个关键词试试。"
            actionTitle:nil];
    } else {
        empty = [[ABEmptyView alloc] initWithSymbol:@"tray"
            title:@"源内还没有应用"
            message:@"到「收录」页添加 GitHub 仓库，服务端会自动把 Release 生成源内应用。"
            actionTitle:nil];
    }
    self.tableView.backgroundView = empty;
}

#pragma mark - Filter & sort

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self applyFilterAndSort];
    [self updateEmptyState];
}

- (void)applyFilterAndSort {
    NSArray<ABSourceApp *> *apps = self.source.apps ?: @[];
    NSString *query = [self.searchController.searchBar.text
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (query.length > 0) {
        apps = [apps filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:
            ^BOOL(ABSourceApp *app, NSDictionary *bindings) {
                return [app.name localizedCaseInsensitiveContainsString:query] ||
                       [app.developerName localizedCaseInsensitiveContainsString:query] ||
                       [app.subtitle localizedCaseInsensitiveContainsString:query] ||
                       [app.bundleIdentifier localizedCaseInsensitiveContainsString:query];
            }]];
    }
    switch (self.sortMode) {
        case ABSortModeRecent:
            apps = [apps sortedArrayUsingComparator:^NSComparisonResult(ABSourceApp *a, ABSourceApp *b) {
                NSDate *dateA = a.latestVersion.date ?: NSDate.distantPast;
                NSDate *dateB = b.latestVersion.date ?: NSDate.distantPast;
                return [dateB compare:dateA];
            }];
            break;
        case ABSortModeName:
            apps = [apps sortedArrayUsingComparator:^NSComparisonResult(ABSourceApp *a, ABSourceApp *b) {
                return [a.name localizedStandardCompare:b.name];
            }];
            break;
        case ABSortModeSize:
            apps = [apps sortedArrayUsingComparator:^NSComparisonResult(ABSourceApp *a, ABSourceApp *b) {
                if (a.latestVersion.size == b.latestVersion.size) return NSOrderedSame;
                return a.latestVersion.size > b.latestVersion.size
                    ? NSOrderedAscending : NSOrderedDescending;
            }];
            break;
        case ABSortModeDefault:
            break;
    }
    self.visibleApps = apps;
    [self.tableView reloadData];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.source ? 2 : 0;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : (NSInteger)self.visibleApps.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 1 && self.visibleApps.count > 0) {
        return [NSString stringWithFormat:@"源内应用 · %lu", (unsigned long)self.visibleApps.count];
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return [self headerCell];
    ABAppCell *cell = [tableView dequeueReusableCellWithIdentifier:@"app"
                                                      forIndexPath:indexPath];
    [cell configureWithApp:self.visibleApps[indexPath.row]];
    return cell;
}

- (UITableViewCell *)headerCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = UIColor.clearColor;
    cell.contentView.backgroundColor = UIColor.clearColor;

    ABGradientView *card = [ABGradientView new];
    card.layer.cornerRadius = 22;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:card];

    ABIconView *icon = [ABIconView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    NSURL *iconURL = self.source.iconURL.length > 0
        ? [NSURL URLWithString:self.source.iconURL] : nil;
    [icon setIconURL:iconURL name:self.source.name tintHex:self.source.tintColor];
    [card addSubview:icon];

    UILabel *name = [UILabel new];
    name.text = ABStore.shared.demoMode
        ? [self.source.name stringByAppendingString:@"（演示）"] : self.source.name;
    name.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    name.textColor = UIColor.whiteColor;
    name.adjustsFontForContentSizeCategory = YES;
    name.numberOfLines = 0;
    name.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:name];

    UILabel *subtitle = [UILabel new];
    subtitle.text = self.source.subtitle.length > 0
        ? self.source.subtitle : @"AltBridge 源服务端 · GitHub Release → AltStore / SideStore 源";
    subtitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    subtitle.textColor = [UIColor.whiteColor colorWithAlphaComponent:0.88];
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.numberOfLines = 0;
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:subtitle];

    NSMutableArray *stats = [NSMutableArray array];
    [stats addObject:[NSString stringWithFormat:@"收录 %lu 个应用",
                      (unsigned long)self.source.apps.count]];
    if (self.source.generatedAt) {
        [stats addObject:[NSString stringWithFormat:@"更新于 %@",
                          [ABTheme formatRelativeDate:self.source.generatedAt]]];
    }
    if (ABStore.shared.serverURLString.length > 0) {
        NSURL *server = [NSURL URLWithString:ABStore.shared.serverURLString];
        if (server.host) [stats addObject:server.host];
    }
    UILabel *statsLabel = [UILabel new];
    statsLabel.text = [stats componentsJoinedByString:@"  ·  "];
    statsLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    statsLabel.textColor = [UIColor.whiteColor colorWithAlphaComponent:0.75];
    statsLabel.adjustsFontForContentSizeCategory = YES;
    statsLabel.numberOfLines = 0;
    statsLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:statsLabel];

    // 源地址操作：复制 / 分享，放在卡片上不用进菜单找
    __weak typeof(self) weakSelf = self;
    UIButtonConfiguration *copyConfig = [ABTheme glassButtonConfiguration];
    copyConfig.title = @"复制源地址";
    copyConfig.image = [ABTheme symbol:@"doc.on.doc" pointSize:13 weight:UIImageSymbolWeightSemibold];
    copyConfig.imagePadding = 6;
    copyConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    copyConfig.contentInsets = NSDirectionalEdgeInsetsMake(8, 14, 8, 14);
    copyConfig.baseForegroundColor = UIColor.whiteColor;
    UIButton *copyButton = [UIButton buttonWithConfiguration:copyConfig
        primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            NSString *url = ABStore.shared.serverURLString;
            if (url.length > 0) {
                [weakSelf ab_copyText:[url stringByAppendingString:@"/"]
                                toast:@"源地址已复制，粘贴到 SideStore / AltStore 即可"];
            } else {
                [ABToast show:@"连接服务器后才能复制源地址" inView:weakSelf.view];
            }
        }]];
    copyButton.hidden = ABStore.shared.localMode;
    copyButton.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:copyButton];

    UIButtonConfiguration *shareConfig = [ABTheme glassButtonConfiguration];
    shareConfig.title = @"分享";
    shareConfig.image = [ABTheme symbol:@"square.and.arrow.up" pointSize:13 weight:UIImageSymbolWeightSemibold];
    shareConfig.imagePadding = 6;
    shareConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    shareConfig.contentInsets = NSDirectionalEdgeInsetsMake(8, 14, 8, 14);
    shareConfig.baseForegroundColor = UIColor.whiteColor;
    UIButton *shareButton = [UIButton buttonWithConfiguration:shareConfig
        primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            NSString *url = ABStore.shared.serverURLString;
            if (url.length == 0) {
                [ABToast show:@"连接服务器后才能分享源地址" inView:weakSelf.view];
                return;
            }
            UIActivityViewController *share = [[UIActivityViewController alloc]
                initWithActivityItems:@[[url stringByAppendingString:@"/"]] applicationActivities:nil];
            share.popoverPresentationController.sourceView = action.sender;
            [weakSelf presentViewController:share animated:YES completion:nil];
        }]];
    shareButton.hidden = ABStore.shared.localMode;
    shareButton.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:shareButton];

    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:4],
        [card.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-4],
        [card.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
        [card.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
        [icon.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [icon.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [icon.widthAnchor constraintEqualToConstant:60],
        [icon.heightAnchor constraintEqualToConstant:60],
        [name.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:14],
        [name.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-16],
        [name.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [subtitle.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [subtitle.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-16],
        [subtitle.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:3],
        [statsLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [statsLabel.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-16],
        [statsLabel.topAnchor constraintGreaterThanOrEqualToAnchor:icon.bottomAnchor constant:14],
        [copyButton.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [copyButton.topAnchor constraintEqualToAnchor:statsLabel.bottomAnchor constant:12],
        [copyButton.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
        [shareButton.leadingAnchor constraintEqualToAnchor:copyButton.trailingAnchor constant:10],
        [shareButton.centerYAnchor constraintEqualToAnchor:copyButton.centerYAnchor],
    ]];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    ABAppDetailViewController *detail =
        [[ABAppDetailViewController alloc] initWithApp:self.visibleApps[indexPath.row]];
    [self.navigationController pushViewController:detail animated:YES];
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView
    contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath
                                        point:(CGPoint)point {
    if (indexPath.section != 1) return nil;
    ABSourceApp *app = self.visibleApps[indexPath.row];
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
        previewProvider:nil
        actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggestedActions) {
            NSMutableArray *actions = [NSMutableArray array];
            if (app.latestVersion.downloadURL.length > 0) {
                [actions addObject:[UIAction actionWithTitle:@"复制下载链接"
                    image:[UIImage systemImageNamed:@"link"] identifier:nil
                    handler:^(__kindof UIAction *action) {
                        [weakSelf ab_copyText:app.latestVersion.downloadURL
                                        toast:@"下载链接已复制"];
                    }]];
            }
            if (app.sourceURL.length > 0) {
                [actions addObject:[UIAction actionWithTitle:@"复制来源仓库"
                    image:[UIImage systemImageNamed:@"chevron.left.forwardslash.chevron.right"]
                    identifier:nil
                    handler:^(__kindof UIAction *action) {
                        [weakSelf ab_copyText:app.sourceURL toast:@"来源仓库已复制"];
                    }]];
            }
            return [UIMenu menuWithTitle:app.name children:actions];
        }];
}

@end
