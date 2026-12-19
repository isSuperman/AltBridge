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
    ABStoreScopeFeed, // 某个订阅三方源，见 selectedFeedURL
};

@interface ABBrowseViewController () <UISearchResultsUpdating>
@property (nonatomic, strong, nullable) ABSource *source; // 服务端源（概览卡片用）
@property (nonatomic, strong) NSArray<ABSourceApp *> *selfApps;
@property (nonatomic, strong) NSArray<ABSourceApp *> *thirdApps;
@property (nonatomic, strong) NSArray<ABFeedGroup *> *feedGroups;
@property (nonatomic, assign) ABStoreScope scope;
@property (nonatomic, copy, nullable) NSString *selectedFeedURL;
@property (nonatomic, strong) NSArray<UIButton *> *scopeButtons;
@property (nonatomic, strong) NSArray<NSString *> *scopeTitles;
@property (nonatomic, strong) NSArray<ABSourceApp *> *recentApps;
@property (nonatomic, strong) NSArray<ABSourceApp *> *visibleApps;
@property (nonatomic, assign) ABSortMode sortMode;
@property (nonatomic, strong, nullable) NSError *loadError;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, copy) NSArray<NSString *> *lastLocalRepos;
@property (nonatomic, copy) NSArray<NSString *> *lastLocalFeeds;
@end


#pragma mark - 最近更新卡片

@interface ABRecentCardCell : UICollectionViewCell
@property (nonatomic, copy, nullable) void (^onGet)(void);
- (void)configureWithApp:(ABSourceApp *)app;
@end

@implementation ABRecentCardCell {
    ABIconView *_iconView;
    UILabel *_nameLabel;
    UILabel *_subtitleLabel;
    UILabel *_versionLabel;
    UIButton *_getButton;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.contentView.backgroundColor = UIColor.secondarySystemBackgroundColor;
    self.contentView.layer.cornerRadius = 18;
    self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = 0.08;
    self.layer.shadowRadius = 10;
    self.layer.shadowOffset = CGSizeMake(0, 3);
    self.layer.masksToBounds = NO;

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
    _subtitleLabel.numberOfLines = 2;
    _versionLabel = [UILabel new];
    _versionLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    _versionLabel.textColor = UIColor.tertiaryLabelColor;
    _versionLabel.adjustsFontForContentSizeCategory = YES;
    _versionLabel.numberOfLines = 1;

    UIButtonConfiguration *getConfig = [UIButtonConfiguration filledButtonConfiguration];
    getConfig.title = @"获取";
    getConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    getConfig.contentInsets = NSDirectionalEdgeInsetsMake(5, 14, 5, 14);
    getConfig.baseBackgroundColor = UIColor.secondarySystemFillColor;
    getConfig.baseForegroundColor = ABTheme.accentColor;
    getConfig.titleTextAttributesTransformer =
        ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *attrs) {
            NSMutableDictionary *updated = [attrs mutableCopy];
            updated[NSFontAttributeName] =
                [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
            return updated;
        };
    __weak typeof(self) weakSelf = self;
    _getButton = [UIButton buttonWithConfiguration:getConfig
        primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            if (weakSelf.onGet) weakSelf.onGet();
        }]];
    _getButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_getButton setContentHuggingPriority:UILayoutPriorityRequired
                                  forAxis:UILayoutConstraintAxisVertical];
    [_getButton setContentCompressionResistancePriority:UILayoutPriorityRequired
                                                forAxis:UILayoutConstraintAxisVertical];

    UIStackView *textStack = [[UIStackView alloc]
        initWithArrangedSubviews:@[_nameLabel, _subtitleLabel]];
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.spacing = 2;
    textStack.translatesAutoresizingMaskIntoConstraints = NO;

    [self.contentView addSubview:_iconView];
    [self.contentView addSubview:textStack];
    [self.contentView addSubview:_versionLabel];
    [self.contentView addSubview:_getButton];
    [NSLayoutConstraint activateConstraints:@[
        [_iconView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16],
        [_iconView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:16],
        [_iconView.widthAnchor constraintEqualToConstant:56],
        [_iconView.heightAnchor constraintEqualToConstant:56],
        [textStack.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:12],
        [textStack.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16],
        [textStack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:18],
        [_versionLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16],
        [_versionLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_getButton.leadingAnchor constant:-10],
        [_versionLabel.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-22],
        [_getButton.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16],
        [_getButton.topAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-46],
        [_getButton.widthAnchor constraintEqualToConstant:72],
        [_getButton.heightAnchor constraintEqualToConstant:32],
    ]];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.shadowPath = [UIBezierPath
        bezierPathWithRoundedRect:self.bounds cornerRadius:18].CGPath;
}

- (void)configureWithApp:(ABSourceApp *)app {
    _nameLabel.text = app.name;
    NSString *subtitle = app.subtitle;
    if ([subtitle hasPrefix:app.name] || [subtitle hasPrefix:@"by "] ||
        [subtitle isEqualToString:app.developerName]) {
        subtitle = app.developerName;
    }
    _subtitleLabel.text = subtitle;
    ABAppVersion *version = app.latestVersion;
    NSMutableArray *parts = [NSMutableArray array];
    if (version) {
        [parts addObject:[NSString stringWithFormat:@"v%@", version.displayVersion]];
        if (version.date) [parts addObject:[ABTheme formatRelativeDate:version.date]];
        if (version.size > 0) [parts addObject:[ABTheme formatBytes:version.size]];
    }
    _versionLabel.text = [parts componentsJoinedByString:@"  ·  "];
    _getButton.hidden = version.downloadURL.length == 0;
    NSURL *iconURL = app.iconURL.length > 0 ? [NSURL URLWithString:app.iconURL] : nil;
    [_iconView setIconURL:iconURL name:app.name tintHex:app.tintColor];
}

@end

@interface ABRecentRowCell : UITableViewCell <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) NSArray<ABSourceApp *> *apps;
@property (nonatomic, copy, nullable) void (^onSelect)(ABSourceApp *app);
@property (nonatomic, copy, nullable) void (^onGet)(ABSourceApp *app);
@end

@implementation ABRecentRowCell {
    UICollectionView *_collectionView;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = UIColor.systemBackgroundColor;
    self.contentView.backgroundColor = UIColor.systemBackgroundColor;
    self.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);

    UILabel *title = [UILabel new];
    title.text = @"最近更新";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3];
    title.font = [UIFont systemFontOfSize:title.font.pointSize weight:UIFontWeightBold];
    title.adjustsFontForContentSizeCategory = YES;
    title.translatesAutoresizingMaskIntoConstraints = NO;

    UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
    layout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    layout.itemSize = CGSizeMake(260, 150);
    layout.minimumLineSpacing = 14;
    layout.sectionInset = UIEdgeInsetsMake(4, 16, 12, 16);
    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero
                                         collectionViewLayout:layout];
    _collectionView.backgroundColor = UIColor.clearColor;
    _collectionView.showsHorizontalScrollIndicator = NO;
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    [_collectionView registerClass:ABRecentCardCell.class
        forCellWithReuseIdentifier:@"card"];

    [self.contentView addSubview:title];
    [self.contentView addSubview:_collectionView];
    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16],
        [title.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:14],
        [_collectionView.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:6],
        [_collectionView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
        [_collectionView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
        [_collectionView.heightAnchor constraintEqualToConstant:166],
        [_collectionView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
    ]];
    return self;
}

- (void)setApps:(NSArray<ABSourceApp *> *)apps {
    _apps = apps;
    [_collectionView reloadData];
    [_collectionView setContentOffset:CGPointZero animated:NO];
}

- (NSInteger)collectionView:(UICollectionView *)collectionView
     numberOfItemsInSection:(NSInteger)section {
    return self.apps.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                  cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    ABRecentCardCell *cell = [collectionView
        dequeueReusableCellWithReuseIdentifier:@"card" forIndexPath:indexPath];
    ABSourceApp *app = self.apps[indexPath.item];
    [cell configureWithApp:app];
    __weak typeof(self) weakSelf = self;
    cell.onGet = ^{ if (weakSelf.onGet) weakSelf.onGet(app); };
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView
    didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (self.onSelect) self.onSelect(self.apps[indexPath.item]);
}

@end

@implementation ABBrowseViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) _sortMode = ABSortModeName; // 默认按名称升序
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"商店";
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.visibleApps = @[];
    self.recentApps = @[];
    self.selfApps = @[];
    self.thirdApps = @[];
    self.feedGroups = @[];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.tableView.backgroundColor = UIColor.systemBackgroundColor;
    self.tableView.separatorColor = UIColor.separatorColor;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 86;
    [self rebuildScopeButtons];
    [self.tableView registerClass:ABAppCell.class forCellReuseIdentifier:@"app"];
    [self.tableView registerClass:ABRecentRowCell.class forCellReuseIdentifier:@"recent"];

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
    self.lastLocalRepos = ABStore.shared.localRepos;
    self.lastLocalFeeds = ABStore.shared.localFeeds;
    [self reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // 在源页增删订阅源/仓库（推荐源、批量导入、删除）后回首页自动刷新
    NSArray<NSString *> *repos = ABStore.shared.localRepos;
    NSArray<NSString *> *feeds = ABStore.shared.localFeeds;
    if (self.lastLocalRepos && self.lastLocalFeeds &&
        (![repos isEqualToArray:self.lastLocalRepos] ||
         ![feeds isEqualToArray:self.lastLocalFeeds])) {
        if (self.loading) return; // 等下次出现再刷新，不丢变更
        self.lastLocalRepos = repos;
        self.lastLocalFeeds = feeds;
        [ABLocalSource invalidateCache];
        [self reloadData];
    }
}

- (void)connectionChanged {
    self.source = nil;
    self.selfApps = @[];
    self.thirdApps = @[];
    self.feedGroups = @[];
    self.loadError = nil;
    [self rebuildScopeButtons];
    [self reloadData];
}

/// 标签行：全部 | 自建源 | 每个订阅三方源一个胶囊；选中 feed 被删则回全部
- (void)rebuildScopeButtons {
    if (self.scope == ABStoreScopeFeed) {
        BOOL exists = NO;
        for (ABFeedGroup *group in self.feedGroups) {
            if ([group.url isEqualToString:self.selectedFeedURL]) exists = YES;
        }
        if (!exists) {
            self.scope = ABStoreScopeAll;
            self.selectedFeedURL = nil;
        }
    }
    NSMutableArray *titles = [NSMutableArray arrayWithObjects:@"全部", @"自建源", nil];
    for (ABFeedGroup *group in self.feedGroups) [titles addObject:group.name ?: @"三方源"];
    self.scopeTitles = titles;
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.tag = i;
        // 定宽：按标题自适应，禁止被 stack 拉伸；超长源名截断
        [button setContentHuggingPriority:UILayoutPriorityRequired
                                  forAxis:UILayoutConstraintAxisHorizontal];
        [button setContentCompressionResistancePriority:UILayoutPriorityRequired
                                                forAxis:UILayoutConstraintAxisHorizontal];
        button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [button.widthAnchor constraintLessThanOrEqualToConstant:180].active = YES;
        [button addTarget:self action:@selector(scopeChanged:)
         forControlEvents:UIControlEventTouchUpInside];
        [buttons addObject:button];
    }
    self.scopeButtons = buttons;
    [self updateScopeButtons];
}

- (nullable ABFeedGroup *)selectedFeedGroup {
    if (self.scope != ABStoreScopeFeed) return nil;
    for (ABFeedGroup *group in self.feedGroups) {
        if ([group.url isEqualToString:self.selectedFeedURL]) return group;
    }
    return nil;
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

- (void)scopeChanged:(UIButton *)sender {
    ABStoreScope newScope = sender.tag == 0 ? ABStoreScopeAll
        : sender.tag == 1 ? ABStoreScopeSelfBuilt : ABStoreScopeFeed;
    NSString *newFeedURL = newScope == ABStoreScopeFeed
        ? self.feedGroups[sender.tag - 2].url : nil;
    if (self.scope == newScope &&
        (newFeedURL == self.selectedFeedURL ||
         [newFeedURL isEqualToString:self.selectedFeedURL])) return;
    self.scope = newScope;
    self.selectedFeedURL = newFeedURL;
    [ABTheme selectionHaptic];
    [self updateScopeButtons];
    [self applyFilterAndSort];
    [self updateEmptyState];
}

- (void)updateScopeButtons {
    for (UIButton *button in self.scopeButtons) {
        BOOL selected = button.tag == 0 ? self.scope == ABStoreScopeAll
            : button.tag == 1 ? self.scope == ABStoreScopeSelfBuilt
            : self.scope == ABStoreScopeFeed &&
              [self.feedGroups[button.tag - 2].url isEqualToString:self.selectedFeedURL];
        UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
        config.title = self.scopeTitles[button.tag];
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.contentInsets = NSDirectionalEdgeInsetsMake(7, 16, 7, 16);
        config.baseBackgroundColor = selected
            ? UIColor.labelColor : UIColor.secondarySystemFillColor;
        config.baseForegroundColor = selected
            ? UIColor.systemBackgroundColor : UIColor.labelColor;
        config.titleTextAttributesTransformer =
            ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *attrs) {
                NSMutableDictionary *updated = [attrs mutableCopy];
                updated[NSFontAttributeName] =
                    [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
                return updated;
            };
        button.configuration = config;
    }
}

- (NSArray<ABSourceApp *> *)allApps {
    // 全部 = 自建 + 三方去重：同 bundleIdentifier 保留版本日期新的
    NSMutableDictionary<NSString *, ABSourceApp *> *byBundle = [NSMutableDictionary dictionary];
    NSMutableArray<ABSourceApp *> *result = [NSMutableArray array];
    for (ABSourceApp *app in [self.selfApps arrayByAddingObjectsFromArray:self.thirdApps]) {
        // 同名应用跨来源重复时也去重（bundle ID 可能不同）
        NSString *key = [NSString stringWithFormat:@"name:%@",
            app.name.lowercaseString ?: @""];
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
        self.feedGroups = @[];
        [self rebuildScopeButtons];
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
    __block NSArray<ABFeedGroup *> *feedGroups = @[];
    __block ABSource *serverSource = nil;
    __block NSError *firstError = nil;

    dispatch_group_enter(group);
    [ABLocalSource fetchGroupedForceRefresh:NO
        completion:^(NSArray<ABSourceApp *> *repos, NSArray<ABFeedGroup *> *groups, NSError *error) {
            repoApps = repos ?: @[];
            feedGroups = groups ?: @[];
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
        weakSelf.feedGroups = feedGroups;
        NSMutableArray *feedApps = [NSMutableArray array];
        for (ABFeedGroup *group in feedGroups) [feedApps addObjectsFromArray:group.apps];
        weakSelf.thirdApps = feedApps;
        [weakSelf rebuildScopeButtons];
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
    } else if (self.scope == ABStoreScopeFeed) {
        ABFeedGroup *group = [self selectedFeedGroup];
        empty = [[ABEmptyView alloc] initWithSymbol:@"link"
            title:[NSString stringWithFormat:@"%@ 还没有应用", group.name ?: @"这个源"]
            message:@"这个源暂时没有可用的应用，或上次拉取失败，下拉刷新试试。"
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
        case ABStoreScopeFeed: apps = [self selectedFeedGroup].apps ?: @[]; break;
        default: apps = [self allApps]; break;
    }
    NSArray<ABSourceApp *> *byDate = [apps sortedArrayUsingComparator:
        ^NSComparisonResult(ABSourceApp *a, ABSourceApp *b) {
            NSDate *dateA = a.latestVersion.date ?: NSDate.distantPast;
            NSDate *dateB = b.latestVersion.date ?: NSDate.distantPast;
            return [dateB compare:dateA];
        }];
    self.recentApps = [byDate subarrayWithRange:
        NSMakeRange(0, MIN((NSUInteger)8, byDate.count))];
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

- (BOOL)showsRecent {
    return self.recentApps.count > 0 &&
        self.searchController.searchBar.text.length == 0;
}

- (NSInteger)appRowOffset {
    return ([self showsRecent] ? 1 : 0) + (self.visibleApps.count > 0 ? 1 : 0);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *header = [UIView new];
    header.backgroundColor = UIColor.systemBackgroundColor;
    UIScrollView *scroll = [UIScrollView new];
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:scroll];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:self.scopeButtons];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.distribution = UIStackViewDistributionFill;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:header.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:header.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:8],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-8],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-16],
        [stack.heightAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.heightAnchor constant:-16],
    ]];
    return header;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 52;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self appRowOffset] + (NSInteger)self.visibleApps.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    __weak typeof(self) weakSelf = self;
    if ([self showsRecent] && indexPath.row == 0) {
        ABRecentRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"recent"
                                                                forIndexPath:indexPath];
        cell.apps = self.recentApps;
        cell.onSelect = ^(ABSourceApp *app) {
            ABAppDetailViewController *detail =
                [[ABAppDetailViewController alloc] initWithApp:app];
            [weakSelf.navigationController pushViewController:detail animated:YES];
        };
        cell.onGet = ^(ABSourceApp *app) {
            [weakSelf presentGetActionsForApp:app];
        };
        return cell;
    }
    if (indexPath.row == [self appRowOffset] - 1 && self.visibleApps.count > 0) {
        UITableViewCell *cell = [UITableViewCell new];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = UIColor.systemBackgroundColor;
        cell.contentView.backgroundColor = UIColor.systemBackgroundColor;
        cell.separatorInset = UIEdgeInsetsMake(0, 10000, 0, 0);
        UILabel *title = [UILabel new];
        BOOL searching = self.searchController.searchBar.text.length > 0;
        title.text = searching ? @"搜索结果"
            : self.scope == ABStoreScopeSelfBuilt ? @"自建源"
            : self.scope == ABStoreScopeFeed ? ([self selectedFeedGroup].name ?: @"三方源")
            : @"全部应用";
        title.font = [UIFont systemFontOfSize:
            [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3].pointSize
            weight:UIFontWeightBold];
        title.adjustsFontForContentSizeCategory = YES;
        title.translatesAutoresizingMaskIntoConstraints = NO;
        [cell.contentView addSubview:title];
        [NSLayoutConstraint activateConstraints:@[
            [title.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
            [title.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:16],
            [title.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-6],
        ]];
        return cell;
    }
    ABAppCell *cell = [tableView dequeueReusableCellWithIdentifier:@"app"
                                                      forIndexPath:indexPath];
    ABSourceApp *app = self.visibleApps[indexPath.row - [self appRowOffset]];
    [cell configureWithApp:app showOrigin:self.scope == ABStoreScopeAll];
    cell.onGet = ^{ [weakSelf presentGetActionsForApp:app]; };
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
    if (indexPath.row < [self appRowOffset]) return;
    ABAppDetailViewController *detail = [[ABAppDetailViewController alloc]
        initWithApp:self.visibleApps[indexPath.row - [self appRowOffset]]];
    [self.navigationController pushViewController:detail animated:YES];
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView
    contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath
                                        point:(CGPoint)point {
    if (indexPath.row < [self appRowOffset]) return nil;
    ABSourceApp *app = self.visibleApps[indexPath.row - [self appRowOffset]];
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
