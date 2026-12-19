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

typedef NS_ENUM(NSInteger, ABStoreScope) {
    ABStoreScopeAll = 0,
    ABStoreScopeSelfBuilt,
    ABStoreScopeThirdParty,
};

@interface ABBrowseViewController () <UISearchResultsUpdating>
@property (nonatomic, strong, nullable) ABSource *source; // 服务端源（概览卡片用）
@property (nonatomic, strong) NSArray<ABSourceApp *> *selfApps;
@property (nonatomic, strong) NSArray<ABSourceApp *> *thirdApps;
@property (nonatomic, assign) ABStoreScope scope;
@property (nonatomic, strong) UISegmentedControl *scopeControl;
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
    self.title = @"商店";
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.visibleApps = @[];
    self.selfApps = @[];
    self.thirdApps = @[];
    self.scopeControl = [[UISegmentedControl alloc]
        initWithItems:@[@"全部", @"自建源", @"三方源"]];
    self.scopeControl.selectedSegmentIndex = ABStoreScopeAll;
    [self.scopeControl addTarget:self action:@selector(scopeChanged)
                forControlEvents:UIControlEventValueChanged];
    [self.tableView registerClass:ABAppCell.class forCellReuseIdentifier:@"app"];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"搜索应用、开发者或 Bundle ID";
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
    self.selfApps = @[];
    self.thirdApps = @[];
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
                [ABToast show:@"配置服务端后才能复制源地址" inView:weakSelf.view];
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
        [ABToast show:@"先在「我的」页配置 AltBridge 服务端" inView:self.view];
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

- (void)scopeChanged {
    self.scope = (ABStoreScope)self.scopeControl.selectedSegmentIndex;
    [ABTheme selectionHaptic];
    [self applyFilterAndSort];
    [self updateEmptyState];
}

- (NSArray<ABSourceApp *> *)allApps {
    // 全部 = 自建 + 三方去重：同 bundleIdentifier 保留版本日期新的
    NSMutableDictionary<NSString *, ABSourceApp *> *byBundle = [NSMutableDictionary dictionary];
    NSMutableArray<ABSourceApp *> *result = [NSMutableArray array];
    for (ABSourceApp *app in [self.selfApps arrayByAddingObjectsFromArray:self.thirdApps]) {
        NSString *key = app.bundleIdentifier.length > 0
            ? app.bundleIdentifier : [NSString stringWithFormat:@"name:%@", app.name];
        ABSourceApp *existing = byBundle[key];
        if (!existing) {
            byBundle[key] = app;
            [result addObject:app];
        } else {
            NSDate *newDate = app.latestVersion.date ?: NSDate.distantPast;
            NSDate *oldDate = existing.latestVersion.date ?: NSDate.distantPast;
            if ([newDate compare:oldDate] == NSOrderedDescending) {
                [result replaceObjectAtIndex:[result indexOfObject:existing] withObject:app];
                byBundle[key] = app;
            }
        }
    }
    return result;
}

- (void)reloadData {
    if (ABStore.shared.demoMode) {
        self.source = ABDemoData.source;
        for (ABSourceApp *app in self.source.apps) app.origin = ABAppOriginSelfBuilt;
        self.selfApps = self.source.apps ?: @[];
        self.thirdApps = @[];
        self.loadError = nil;
        [self.refreshControl endRefreshing];
        [self applyFilterAndSort];
        [self updateEmptyState];
        return;
    }
    if (self.loading) return;
    self.loading = YES;
    if (self.selfApps.count == 0 && self.thirdApps.count == 0) [self updateEmptyState];
    __weak typeof(self) weakSelf = self;
    dispatch_group_t group = dispatch_group_create();
    __block NSArray<ABSourceApp *> *repoApps = @[];
    __block NSArray<ABSourceApp *> *feedApps = @[];
    __block ABSource *serverSource = nil;
    __block NSError *firstError = nil;

    dispatch_group_enter(group);
    [ABLocalSource fetchSplitForceRefresh:NO
        completion:^(NSArray<ABSourceApp *> *repos, NSArray<ABSourceApp *> *feeds, NSError *error) {
            repoApps = repos ?: @[];
            feedApps = feeds ?: @[];
            if (error && !firstError) firstError = error;
            dispatch_group_leave(group);
        }];
    if (ABStore.shared.isConnected) {
        dispatch_group_enter(group);
        [ABAPIClient.shared fetchSourceForceRefresh:NO
            completion:^(ABSource *source, NSError *error) {
                serverSource = source;
                if (error && !firstError) firstError = error;
                dispatch_group_leave(group);
            }];
    }
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        weakSelf.loading = NO;
        [weakSelf.refreshControl endRefreshing];
        NSMutableArray *selfApps = [repoApps mutableCopy];
        if (serverSource) {
            weakSelf.source = serverSource;
            for (ABSourceApp *app in serverSource.apps) {
                app.origin = ABAppOriginSelfBuilt;
                [selfApps addObject:app];
            }
        } else if (!ABStore.shared.isConnected) {
            weakSelf.source = nil;
        }
        weakSelf.selfApps = selfApps;
        weakSelf.thirdApps = feedApps;
        if (firstError && selfApps.count == 0 && feedApps.count == 0) {
            weakSelf.loadError = firstError;
        } else {
            weakSelf.loadError = nil;
            if (firstError) [ABToast showError:firstError inView:weakSelf.view];
        }
        [weakSelf applyFilterAndSort];
        [weakSelf updateEmptyState];
    });
}

- (void)pullToRefresh {
    [ABLocalSource invalidateCache];
    [self reloadData];
}

- (void)forceRefresh {
    if (ABStore.shared.demoMode) {
        [ABToast show:@"演示模式下没有可刷新的数据" inView:self.view];
        return;
    }
    [ABLocalSource invalidateCache];
    if (!ABStore.shared.isConnected) {
        [self reloadData];
        return;
    }
    [ABToast show:@"正在让服务器重建源，可能需要一会儿…" inView:self.view];
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared refreshSourceWithCompletion:^(ABSource *source, NSError *error) {
        if (error) {
            [ABToast showError:error inView:weakSelf.view];
        } else {
            [ABTheme successHaptic];
            [ABToast show:@"源已刷新" inView:weakSelf.view];
        }
        [weakSelf reloadData];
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
    if (self.visibleApps.count > 0) {
        self.tableView.backgroundView = nil;
        return;
    }
    ABEmptyView *empty;
    __weak typeof(self) weakSelf = self;
    BOOL searching = self.searchController.searchBar.text.length > 0;
    if (searching) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"magnifyingglass"
            title:@"没有匹配的应用" message:@"换个关键词试试。" actionTitle:nil];
    } else if (self.loading && self.selfApps.count == 0 && self.thirdApps.count == 0) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"arrow.triangle.2.circlepath"
            title:@"正在加载" message:@"正在读取自建源和三方源…" actionTitle:nil];
    } else if (self.loadError) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"wifi.exclamationmark"
            title:@"加载失败" message:self.loadError.localizedDescription
            actionTitle:@"重试"];
        empty.actionHandler = ^{ [weakSelf reloadData]; };
    } else if (self.scope == ABStoreScopeThirdParty) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"link"
            title:@"还没有订阅三方源"
            message:@"订阅 AltStore / SideStore 的源地址，应用就会出现在这里。"
            actionTitle:@"选择推荐源"];
        empty.actionHandler = ^{ [weakSelf presentRecommendedSources]; };
    } else if (self.scope == ABStoreScopeSelfBuilt) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"chevron.left.forwardslash.chevron.right"
            title:@"自建源还是空的"
            message:@"到「源」页添加 GitHub 仓库，或在「我的」页配置 AltBridge 服务端。"
            actionTitle:@"选择推荐源"];
        empty.actionHandler = ^{ [weakSelf presentRecommendedSources]; };
    } else {
        empty = [[ABEmptyView alloc] initWithSymbol:@"bag"
            title:@"商店还是空的"
            message:@"订阅推荐源，或到「源」页添加 GitHub 仓库，这里就会列出应用。"
            actionTitle:@"选择推荐源"];
        empty.actionHandler = ^{ [weakSelf presentRecommendedSources]; };
    }
    self.tableView.backgroundView = empty;
}

#pragma mark - Filter & sort

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self applyFilterAndSort];
    [self updateEmptyState];
}

- (void)applyFilterAndSort {
    NSArray<ABSourceApp *> *apps;
    switch (self.scope) {
        case ABStoreScopeSelfBuilt: apps = self.selfApps; break;
        case ABStoreScopeThirdParty: apps = self.thirdApps; break;
        default: apps = [self allApps]; break;
    }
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
    return 2;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section != 1) return nil;
    UIView *header = [UIView new];
    header.backgroundColor = UIColor.clearColor;
    if (self.scopeControl.superview == header) return header;
    self.scopeControl.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:self.scopeControl];
    [NSLayoutConstraint activateConstraints:@[
        [self.scopeControl.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [self.scopeControl.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16],
        [self.scopeControl.topAnchor constraintEqualToAnchor:header.topAnchor constant:6],
        [self.scopeControl.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-6],
    ]];
    return header;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 1 ? 44 : 0.01;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : (NSInteger)self.visibleApps.count;
}



- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return [self headerCell];
    ABAppCell *cell = [tableView dequeueReusableCellWithIdentifier:@"app"
                                                      forIndexPath:indexPath];
    ABSourceApp *app = self.visibleApps[indexPath.row];
    [cell configureWithApp:app showOrigin:self.scope == ABStoreScopeAll];
    __weak typeof(self) weakSelf = self;
    cell.onGet = ^{ [weakSelf presentGetActionsForApp:app]; };
    return cell;
}

- (UITableViewCell *)headerCell {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = UIColor.clearColor;
    cell.contentView.backgroundColor = UIColor.clearColor;

    ABGradientView *card = [ABGradientView new];
    card.layer.cornerRadius = 20;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:card];

    ABIconView *icon = [ABIconView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    NSURL *iconURL = self.source.iconURL.length > 0
        ? [NSURL URLWithString:self.source.iconURL] : nil;
    [icon setIconURL:iconURL name:self.source.name ?: @"AltBridge"
             tintHex:self.source.tintColor];
    [card addSubview:icon];

    UILabel *name = [UILabel new];
    name.text = ABStore.shared.demoMode ? @"AltBridge 商店（演示）" : @"AltBridge 商店";
    name.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3];
    name.textColor = UIColor.whiteColor;
    name.adjustsFontForContentSizeCategory = YES;
    name.numberOfLines = 0;
    name.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:name];

    UILabel *subtitle = [UILabel new];
    subtitle.text = ABStore.shared.isConnected
        ? @"自建源 + 三方源，一处逛完"
        : @"GitHub Release · 本地收录 + 订阅源";
    subtitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    subtitle.textColor = [UIColor.whiteColor colorWithAlphaComponent:0.88];
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.numberOfLines = 0;
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:subtitle];

    NSMutableArray *stats = [NSMutableArray array];
    [stats addObject:[NSString stringWithFormat:@"%lu 个应用",
                      (unsigned long)[self allApps].count]];
    NSUInteger sourceCount = ABStore.shared.localFeeds.count
        + (ABStore.shared.localRepos.count > 0 ? 1 : 0)
        + (ABStore.shared.isConnected ? 1 : 0);
    [stats addObject:[NSString stringWithFormat:@"%lu 个来源",
                      (unsigned long)sourceCount]];
    if (ABStore.shared.isConnected && ABStore.shared.serverURLString.length > 0) {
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
    copyConfig.contentInsets = NSDirectionalEdgeInsetsMake(6, 12, 6, 12);
    copyConfig.baseForegroundColor = UIColor.whiteColor;
    UIButton *copyButton = [UIButton buttonWithConfiguration:copyConfig
        primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            NSString *url = ABStore.shared.serverURLString;
            if (url.length > 0) {
                [weakSelf ab_copyText:[url stringByAppendingString:@"/"]
                                toast:@"源地址已复制，粘贴到 SideStore / AltStore 即可"];
            } else {
                [ABToast show:@"配置服务端后才能复制源地址" inView:weakSelf.view];
            }
        }]];
    copyButton.hidden = !ABStore.shared.isConnected;
    copyButton.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:copyButton];

    UIButtonConfiguration *shareConfig = [ABTheme glassButtonConfiguration];
    shareConfig.title = @"分享";
    shareConfig.image = [ABTheme symbol:@"square.and.arrow.up" pointSize:13 weight:UIImageSymbolWeightSemibold];
    shareConfig.imagePadding = 6;
    shareConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    shareConfig.contentInsets = NSDirectionalEdgeInsetsMake(6, 12, 6, 12);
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
    shareButton.hidden = !ABStore.shared.isConnected;
    shareButton.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:shareButton];

    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:4],
        [card.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-4],
        [card.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
        [card.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
        [icon.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [icon.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [icon.widthAnchor constraintEqualToConstant:44],
        [icon.heightAnchor constraintEqualToConstant:44],
        [name.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:12],
        [name.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-16],
        [name.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [subtitle.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [subtitle.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-16],
        [subtitle.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:3],
        [statsLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [statsLabel.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-16],
        [statsLabel.topAnchor constraintGreaterThanOrEqualToAnchor:icon.bottomAnchor constant:10],
        [copyButton.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [copyButton.topAnchor constraintEqualToAnchor:statsLabel.bottomAnchor constant:10],
        [copyButton.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
        [shareButton.leadingAnchor constraintEqualToAnchor:copyButton.trailingAnchor constant:10],
        [shareButton.centerYAnchor constraintEqualToAnchor:copyButton.centerYAnchor],
    ]];
    if (copyButton.hidden) {
        [statsLabel.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14].active = YES;
    }
    return cell;
}

- (void)presentGetActionsForApp:(ABSourceApp *)app {
    ABAppVersion *version = app.latestVersion;
    if (version.downloadURL.length == 0) return;
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:app.name
                         message:[NSString stringWithFormat:@"v%@ · %@",
                                  version.displayVersion,
                                  [ABTheme formatBytes:version.size]]
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"导入 LCSign"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf importAppToLCSign:app];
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
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)importAppToLCSign:(ABSourceApp *)app {
    ABAppVersion *version = app.latestVersion;
    NSString *name = version.downloadURL.lastPathComponent;
    if (!ABStore.shared.isConnected) {
        if (![ABLCSign importURL:version.downloadURL name:name sha256:version.sha256]) {
            [ABToast show:@"没检测到 LCSign，请先安装 LCSign" inView:self.view];
        }
        return;
    }
    __weak typeof(self) weakSelf = self;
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
