#import "ABReposViewController.h"
#import "ABConnectViewController.h"
#import "ABFormViewController.h"
#import "ABTheme.h"
#import "ABComponents.h"
#import "ABStore.h"
#import "ABAPIClient.h"
#import "ABDemoData.h"
#import "ABLocalSource.h"

typedef NS_ENUM(NSInteger, ABReposSection) {
    ABReposSectionWatch = 0,
    ABReposSectionFeeds,
    ABReposSectionTools,
    ABReposSectionConnect,
    ABReposSectionCount,
};

@interface ABReposViewController ()
@property (nonatomic, strong, nullable) ABConfig *config;
@property (nonatomic, strong, nullable) NSError *loadError;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) BOOL saving;
@property (nonatomic, strong, nullable) NSDictionary<NSString *, ABSourceApp *> *appsByRepo;
@property (nonatomic, assign) BOOL managingLocal;
@property (nonatomic, strong) NSArray<UIButton *> *scopeButtons;
@end

@implementation ABReposViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) _managingLocal = YES;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"源";
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.tableView.backgroundColor = UIColor.systemBackgroundColor;
    [self.tableView registerClass:ABRepoCell.class forCellReuseIdentifier:@"repo"];

    __weak typeof(self) weakSelf = self;
    UIMenu *addMenu = [UIMenu menuWithChildren:@[
        [UIAction actionWithTitle:@"添加仓库"
                            image:[UIImage systemImageNamed:@"chevron.left.forwardslash.chevron.right"]
                       identifier:nil
                          handler:^(__kindof UIAction *action) { [weakSelf addRepo]; }],
        [UIAction actionWithTitle:@"添加外部源"
                            image:[UIImage systemImageNamed:@"link"]
                       identifier:nil
                          handler:^(__kindof UIAction *action) { [weakSelf addFeed]; }],
        [UIAction actionWithTitle:@"推荐源"
                            image:[UIImage systemImageNamed:@"star"]
                       identifier:nil
                          handler:^(__kindof UIAction *action) { [weakSelf recommendedSources]; }],
        [UIAction actionWithTitle:@"批量导入"
                            image:[UIImage systemImageNamed:@"square.and.arrow.down"]
                       identifier:nil
                          handler:^(__kindof UIAction *action) { [weakSelf batchImport]; }],
    ]];
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:nil action:nil],
        self.editButtonItem,
    ];
    self.navigationItem.rightBarButtonItems.firstObject.menu = addMenu;

    UIRefreshControl *refresh = [UIRefreshControl new];
    [refresh addTarget:self action:@selector(reloadData)
      forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    NSMutableArray *scopeButtons = [NSMutableArray array];
    for (NSInteger i = 0; i < 2; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.tag = i;
        [button addTarget:self action:@selector(scopeChanged:)
         forControlEvents:UIControlEventTouchUpInside];
        [scopeButtons addObject:button];
    }
    self.scopeButtons = scopeButtons;
    [self updateScopeButtons];
    [NSNotificationCenter.defaultCenter addObserver:self
        selector:@selector(connectionChanged)
            name:ABConnectionDidChangeNotification object:nil];
    [self updateScopeHeader];
    [self reloadData];
}

- (void)updateScopeButtons {
    NSArray *titles = @[@"本地收录", @"服务端收录"];
    for (UIButton *button in self.scopeButtons) {
        BOOL selected = (button.tag == 0) == self.managingLocal;
        UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
        config.title = titles[button.tag];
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

- (void)scopeChanged:(UIButton *)sender {
    self.managingLocal = sender.tag == 0;
    [self updateScopeButtons];
    [ABTheme selectionHaptic];
    self.config = nil;
    self.appsByRepo = nil;
    [self reloadData];
}

- (void)updateScopeHeader {
    if (!ABStore.shared.isConnected && !ABStore.shared.demoMode) {
        self.managingLocal = YES;
        self.tableView.tableHeaderView = nil;
        return;
    }
    if (self.tableView.tableHeaderView) return;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 48)];
    header.backgroundColor = UIColor.systemBackgroundColor;
    UIStackView *stack = [[UIStackView alloc]
        initWithArrangedSubviews:self.scopeButtons];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [stack.topAnchor constraintEqualToAnchor:header.topAnchor constant:6],
        [stack.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-6],
    ]];
    self.tableView.tableHeaderView = header;
}

- (void)connectionChanged {
    [self updateScopeHeader];
    self.config = nil;
    self.loadError = nil;
    [self reloadData];
}

- (void)reloadData {
    if (ABStore.shared.demoMode && !self.managingLocal) {
        self.config = ABDemoData.config;
        self.loadError = nil;
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
        [self updateEmptyState];
        return;
    }
    if (self.managingLocal) {
        ABConfig *config = [ABConfig new];
        config.watch = [ABStore.shared.localRepos mutableCopy];
        config.feeds = [ABStore.shared.localFeeds mutableCopy];
        config.exclude = [NSMutableArray array];
        self.config = config;
        self.loadError = nil;
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
        [self updateEmptyState];
        __weak typeof(self) weakSelf2 = self;
        [ABLocalSource fetchForceRefresh:NO completion:^(ABSource *source, NSError *error) {
            if (!source) return;
            NSMutableDictionary *map = [NSMutableDictionary dictionary];
            for (ABSourceApp *app in source.apps) {
                NSString *url = app.sourceURL ?: @"";
                NSRange range = [url rangeOfString:@"github.com/"];
                if (range.location == NSNotFound) continue;
                NSString *repo = [[url substringFromIndex:range.location + range.length]
                    componentsSeparatedByString:@"?"].firstObject;
                repo = [repo stringByTrimmingCharactersInSet:
                        [NSCharacterSet characterSetWithCharactersInString:@"/"]];
                NSArray *parts = [repo componentsSeparatedByString:@"/"];
                if (parts.count >= 2)
                    map[[NSString stringWithFormat:@"%@/%@", parts[0], parts[1]]] = app;
            }
            weakSelf2.appsByRepo = map;
            [weakSelf2.tableView reloadData];
        }];
        return;
    }
    if (!ABStore.shared.isConnected) {
        self.config = nil;
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
        [self updateEmptyState];
        return;
    }
    if (self.loading) return;
    self.loading = YES;
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared fetchConfigWithCompletion:^(ABConfig *config, NSError *error) {
        weakSelf.loading = NO;
        [weakSelf.refreshControl endRefreshing];
        if (error) {
            if (!weakSelf.config) weakSelf.loadError = error;
            else [ABToast showError:error inView:weakSelf.view];
        } else {
            weakSelf.config = config;
            weakSelf.loadError = nil;
        }
        [weakSelf.tableView reloadData];
        [weakSelf updateEmptyState];
    }];
    // 顺带拉源数据，把仓库和源里的应用对应起来（图标/名称/版本）
    [ABAPIClient.shared fetchSourceForceRefresh:NO
        completion:^(ABSource *source, NSError *error) {
        if (!source) return;
        NSMutableDictionary *map = [NSMutableDictionary dictionary];
        for (ABSourceApp *app in source.apps) {
            NSString *url = app.sourceURL ?: @"";
            NSRange range = [url rangeOfString:@"github.com/"];
            if (range.location == NSNotFound) continue;
            NSString *repo = [url substringFromIndex:range.location + range.length];
            repo = [repo componentsSeparatedByString:@"?"].firstObject;
            repo = [repo stringByTrimmingCharactersInSet:
                    [NSCharacterSet characterSetWithCharactersInString:@"/"]];
            NSArray *parts = [repo componentsSeparatedByString:@"/"];
            if (parts.count >= 2)
                map[[NSString stringWithFormat:@"%@/%@", parts[0], parts[1]]] = app;
        }
        weakSelf.appsByRepo = map;
        [weakSelf.tableView reloadData];
    }];
}

- (void)updateEmptyState {
    if (self.config) {
        self.tableView.backgroundView = nil;
        return;
    }
    __weak typeof(self) weakSelf = self;
    ABEmptyView *empty;
    if (!self.managingLocal && !ABStore.shared.isConnected && !ABStore.shared.demoMode) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"server.rack"
            title:@"还没有配置服务端"
            message:@"配置后可以在这里管理服务端要转换的 GitHub 仓库和外部源。"
            actionTitle:@"配置服务端"];
        empty.actionHandler = ^{
            ABConnectViewController *connect = [ABConnectViewController new];
            UINavigationController *nav = [[UINavigationController alloc]
                initWithRootViewController:connect];
            [weakSelf presentViewController:nav animated:YES completion:nil];
        };
    } else if (self.loadError) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"wifi.exclamationmark"
            title:@"加载失败"
            message:self.loadError.localizedDescription
            actionTitle:@"重试"];
        empty.actionHandler = ^{ [weakSelf reloadData]; };
    } else {
        empty = [[ABEmptyView alloc] initWithSymbol:@"arrow.triangle.2.circlepath"
            title:@"正在加载" message:@"" actionTitle:nil];
    }
    self.tableView.backgroundView = empty;
}

#pragma mark - 保存

/// 把 watch/exclude/feeds 整体提交（和网页管理页一样），成功后用服务端返回的配置刷新
- (void)saveListsWithToast:(NSString *)toast {
    if (self.managingLocal) {
        ABStore.shared.localRepos = self.config.watch ?: @[];
        ABStore.shared.localFeeds = self.config.feeds ?: @[];
        [ABLocalSource invalidateCache];
        [self.tableView reloadData];
        if (toast.length > 0) {
            [ABTheme successHaptic];
            [ABToast show:toast inView:self.view];
        }
        return;
    }
    if (ABStore.shared.demoMode) {
        [ABToast show:@"演示模式下改动不会保存，连接服务器后即可管理" inView:self.view];
        self.config = ABDemoData.config;
        [self.tableView reloadData];
        return;
    }
    if (self.saving) return;
    self.saving = YES;
    NSDictionary *body = @{
        @"watch": self.config.watch ?: @[],
        @"exclude": self.config.exclude ?: @[],
        @"feeds": self.config.feeds ?: @[],
    };
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared saveConfig:body completion:^(ABConfig *config, NSError *error) {
        weakSelf.saving = NO;
        if (error) {
            [ABToast showError:error inView:weakSelf.view];
            [weakSelf reloadData];
            return;
        }
        weakSelf.config = config;
        [weakSelf.tableView reloadData];
        if (toast.length > 0) {
            [ABTheme successHaptic];
            [ABToast show:toast inView:weakSelf.view];
        }
    }];
}

#pragma mark - 添加

/// 和服务端 parseRepo 一样的归一化：owner/repo 或 GitHub 地址都行
+ (NSString *)parseRepoInput:(NSString *)input {
    NSString *value = [input stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (value.length == 0) return nil;
    value = [value stringByReplacingOccurrencesOfString:@"git@github.com:" withString:@""];
    for (NSString *prefix in @[@"https://", @"http://", @"ssh://"]) {
        if ([value.lowercaseString hasPrefix:prefix]) {
            value = [value substringFromIndex:prefix.length];
            break;
        }
    }
    if ([value.lowercaseString hasPrefix:@"www.github.com/"]) {
        value = [value substringFromIndex:@"www.github.com/".length];
    } else if ([value.lowercaseString hasPrefix:@"github.com/"]) {
        value = [value substringFromIndex:@"github.com/".length];
    }
    value = [[value componentsSeparatedByString:@"?"].firstObject
             componentsSeparatedByString:@"#"].firstObject;
    NSArray<NSString *> *segments = [value componentsSeparatedByString:@"/"];
    NSMutableArray *clean = [NSMutableArray array];
    for (NSString *segment in segments) {
        if (segment.length > 0) [clean addObject:segment];
    }
    if (clean.count < 2) return nil;
    NSString *owner = clean[0];
    NSString *repo = clean[1];
    if ([repo.lowercaseString hasSuffix:@".git"]) {
        repo = [repo substringToIndex:repo.length - 4];
    }
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-"];
    if ([owner rangeOfCharacterFromSet:allowed.invertedSet].location != NSNotFound ||
        [repo rangeOfCharacterFromSet:allowed.invertedSet].location != NSNotFound) {
        return nil;
    }
    if ([owner containsString:@"."] &&
        ([owner hasSuffix:@".com"] || [owner hasSuffix:@".org"] ||
         [owner hasSuffix:@".net"] || [owner hasSuffix:@".io"])) {
        return nil;
    }
    return [NSString stringWithFormat:@"%@/%@", owner, repo];
}

- (void)recommendedSources {
    if (!self.managingLocal) {
        // 推荐源订阅到本地收录，先切过去
        self.managingLocal = YES;
        [self updateScopeButtons];
        self.config = nil;
        [self reloadData];
    }
    ABRecommendedSourcesViewController *picker = [ABRecommendedSourcesViewController new];
    __weak typeof(self) weakSelf = self;
    picker.onSubscribed = ^{ [weakSelf reloadData]; };
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)addRepo {
    if (![self ensureConnected]) return;
    ABFormField *field = [ABFormField fieldWithKey:@"repo" title:@"仓库"];
    field.placeholder = @"owner/repo 或 GitHub 地址";
    field.footer = self.managingLocal
        ? @"填带 IPA 的 GitHub 仓库，客户端直连 GitHub 把它的 Release 列进商店。也可以直接粘贴仓库主页地址。"
        : @"填带 IPA 的 GitHub 仓库，服务器会把它的 Release 转成源里的应用。也可以直接粘贴仓库主页地址。";
    ABFormViewController *form = [ABFormViewController new];
    form.formTitle = @"添加仓库";
    form.saveTitle = @"添加";
    form.fields = @[field];
    __weak typeof(self) weakSelf = self;
    __weak ABFormViewController *weakForm = form;
    form.onSave = ^BOOL(NSDictionary<NSString *, NSString *> *values) {
        NSString *repo = [ABReposViewController parseRepoInput:values[@"repo"]];
        if (!repo) {
            [ABToast show:@"认不出这个仓库，格式是 owner/repo" inView:weakForm.view];
            return NO;
        }
        if ([weakSelf.config.watch containsObject:repo]) {
            [ABToast show:@"这个仓库已经在列表里了" inView:weakForm.view];
            return NO;
        }
        [weakSelf.config.watch addObject:repo];
        [weakSelf.tableView reloadData];
        [weakSelf saveListsWithToast:weakSelf.managingLocal
            ? [NSString stringWithFormat:@"已添加 %@", repo]
            : [NSString stringWithFormat:@"已添加 %@，服务器正在重建源", repo]];
        return YES;
    };
    [self presentForm:form];
}

- (void)addFeed {
    if (![self ensureConnected]) return;
    ABFormField *field = [ABFormField fieldWithKey:@"feed" title:@"外部源"];
    field.placeholder = @"https://…/apps.json";
    field.keyboardType = UIKeyboardTypeURL;
    field.footer = @"别人做好的 AltStore / SideStore 源地址（apps.json），应用会合并进商店的三方源。";
    ABFormViewController *form = [ABFormViewController new];
    form.formTitle = @"添加外部源";
    form.saveTitle = @"添加";
    form.fields = @[field];
    __weak typeof(self) weakSelf = self;
    __weak ABFormViewController *weakForm = form;
    form.onSave = ^BOOL(NSDictionary<NSString *, NSString *> *values) {
        NSString *url = [values[@"feed"] stringByTrimmingCharactersInSet:
                         NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSURL *parsed = [NSURL URLWithString:url];
        if (!parsed.host || ![parsed.scheme hasPrefix:@"http"]) {
            [ABToast show:@"这不是一个有效的源地址" inView:weakForm.view];
            return NO;
        }
        if ([weakSelf.config.feeds containsObject:url]) {
            [ABToast show:@"这个外部源已经在列表里了" inView:weakForm.view];
            return NO;
        }
        [weakSelf.config.feeds addObject:url];
        [weakSelf.tableView reloadData];
        [weakSelf saveListsWithToast:weakSelf.managingLocal
            ? @"外部源已添加" : @"外部源已添加，服务器正在重建源"];
        return YES;
    };
    [self presentForm:form];
}

- (void)batchImport {
    if (![self ensureConnected]) return;
    ABImportViewController *importer = [ABImportViewController new];
    __weak typeof(self) weakSelf = self;
    importer.onImport = ^(NSString *text, BOOL replace) {
        if (ABStore.shared.demoMode && !weakSelf.managingLocal) {
            [ABToast show:@"演示模式下不会真正导入" inView:weakSelf.view];
            return;
        }
        if (weakSelf.managingLocal) {
            if (replace) {
                weakSelf.config.watch = [NSMutableArray array];
                weakSelf.config.feeds = [NSMutableArray array];
            }
            NSInteger added = 0;
            for (NSString *rawLine in [text componentsSeparatedByCharactersInSet:
                     NSCharacterSet.newlineCharacterSet]) {
                NSString *line = [rawLine stringByTrimmingCharactersInSet:
                    [NSCharacterSet characterSetWithCharactersInString:@" \t-•*"]];
                if (line.length == 0 || [line hasPrefix:@"#"]) continue;
                // 去掉编号前缀如 "1. "
                NSRange dot = [line rangeOfString:@". "];
                if (dot.location != NSNotFound && dot.location <= 3)
                    line = [line substringFromIndex:dot.location + 2];
                NSString *repo = [ABReposViewController parseRepoInput:line];
                NSURL *url = [NSURL URLWithString:line];
                if (repo && ![line containsString:@"apps.json"]) {
                    if (![weakSelf.config.watch containsObject:repo]) {
                        [weakSelf.config.watch addObject:repo]; added++;
                    }
                } else if (url.host && [url.scheme hasPrefix:@"http"]) {
                    if (![weakSelf.config.feeds containsObject:line]) {
                        [weakSelf.config.feeds addObject:line]; added++;
                    }
                }
            }
            [weakSelf saveListsWithToast:
                [NSString stringWithFormat:@"导入完成，新增 %ld 项", (long)added]];
            return;
        }
        [ABToast show:@"正在导入…" inView:weakSelf.view];
        [ABAPIClient.shared saveConfig:@{@"text": text, @"replace": @(replace)}
            completion:^(ABConfig *config, NSError *error) {
                if (error) {
                    [ABToast showError:error inView:weakSelf.view];
                    return;
                }
                weakSelf.config = config;
                [weakSelf.tableView reloadData];
                [ABTheme successHaptic];
                [ABToast show:@"导入完成，服务器正在重建源" inView:weakSelf.view];
            }];
    };
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:importer];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)exportLists {
    if (!self.config) return;
    NSMutableArray *lines = [NSMutableArray array];
    [lines addObject:@"# AltBridge 导出"];
    for (NSString *repo in self.config.watch) [lines addObject:repo];
    for (NSString *feed in self.config.feeds) [lines addObject:feed];
    [self ab_copyText:[lines componentsJoinedByString:@"\n"]
                toast:@"已复制，粘贴到任意 AltBridge 的批量导入即可"];
}

- (BOOL)ensureConnected {
    if (self.managingLocal || ABStore.shared.isConnected || ABStore.shared.demoMode) return YES;
    ABConnectViewController *connect = [ABConnectViewController new];
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:connect];
    [self presentViewController:nav animated:YES completion:nil];
    return NO;
}

- (void)presentForm:(ABFormViewController *)form {
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:form];
    if (nav.sheetPresentationController) {
        nav.sheetPresentationController.detents =
            @[UISheetPresentationControllerDetent.mediumDetent,
              UISheetPresentationControllerDetent.largeDetent];
        nav.sheetPresentationController.prefersGrabberVisible = YES;
    }
    [self presentViewController:nav animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.config ? ABReposSectionCount : 0;
}

- (BOOL)showsConnectEntry {
    return !ABStore.shared.isConnected && !ABStore.shared.demoMode;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch ((ABReposSection)section) {
        case ABReposSectionWatch: return MAX((NSInteger)self.config.watch.count, 1);
        case ABReposSectionFeeds: return MAX((NSInteger)self.config.feeds.count, 1);
        case ABReposSectionTools: return 2;
        case ABReposSectionConnect: return [self showsConnectEntry] ? 1 : 0;
        default: return 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch ((ABReposSection)section) {
        case ABReposSectionWatch:
            return [NSString stringWithFormat:@"仓库 · %lu",
                    (unsigned long)self.config.watch.count];
        case ABReposSectionFeeds:
            return [NSString stringWithFormat:@"外部源 · %lu",
                    (unsigned long)self.config.feeds.count];
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch ((ABReposSection)section) {
        case ABReposSectionWatch:
            return @"顺序就是应用在源里的显示顺序，点「编辑」可以拖动排序。隐藏的仓库保留配置，但不会出现在源里。";
        case ABReposSectionFeeds:
            return @"外部源会原样合并进来，和自有仓库一起显示。";
        default: return nil;
    }
}

- (void)tableView:(UITableView *)tableView
  willDisplayCell:(UITableViewCell *)cell
forRowAtIndexPath:(NSIndexPath *)indexPath {
    cell.backgroundColor = UIColor.systemBackgroundColor;
    cell.contentView.backgroundColor = UIColor.systemBackgroundColor;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return [self tableView:tableView titleForHeaderInSection:section].length > 0
        ? UITableViewAutomaticDimension : 6;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return [self tableView:tableView titleForFooterInSection:section].length > 0
        ? UITableViewAutomaticDimension : 6;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch ((ABReposSection)indexPath.section) {
        case ABReposSectionWatch: {
            if (self.config.watch.count == 0) {
                return [self placeholderCell:@"还没有仓库，点右上角 + 添加"];
            }
            ABRepoCell *cell = [tableView dequeueReusableCellWithIdentifier:@"repo"
                                                               forIndexPath:indexPath];
            NSString *repo = self.config.watch[indexPath.row];
            [cell configureWithRepo:repo
                             hidden:[self.config.exclude containsObject:repo]
                                app:self.appsByRepo[repo]];
            cell.showsReorderControl = YES;
            return cell;
        }
        case ABReposSectionFeeds: {
            if (self.config.feeds.count == 0) {
                return [self placeholderCell:@"还没有外部源"];
            }
            NSString *feed = self.config.feeds[indexPath.row];
            NSURL *url = [NSURL URLWithString:feed];
            UITableViewCell *cell = [UITableViewCell new];
            cell.contentConfiguration = [ABCells
                contentWithTitle:url.host ?: feed
                        subtitle:feed
                          symbol:@"link"
                           color:UIColor.systemTealColor];
            return cell;
        }
        case ABReposSectionTools: {
            if (indexPath.row == 0) {
                return [ABCells valueCellWithTitle:@"批量导入" value:nil
                                            symbol:@"square.and.arrow.down"
                                             color:ABTheme.accentColor disclosure:YES];
            }
            return [ABCells valueCellWithTitle:@"导出仓库与外部源" value:nil
                                        symbol:@"square.and.arrow.up"
                                         color:UIColor.systemIndigoColor disclosure:NO];
        }
        case ABReposSectionConnect: {
            return [ABCells valueCellWithTitle:@"配置 AltBridge 服务端（可选）" value:@"未配置"
                                        symbol:@"server.rack"
                                         color:ABTheme.accentColor disclosure:YES];
        }
        default:
            return [UITableViewCell new];
    }
}

- (UITableViewCell *)placeholderCell:(NSString *)text {
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UIListContentConfiguration *content = [UIListContentConfiguration cellConfiguration];
    content.text = text;
    content.textProperties.color = UIColor.secondaryLabelColor;
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == ABReposSectionTools) {
        if (indexPath.row == 0) [self batchImport];
        else [self exportLists];
        return;
    }
    if (indexPath.section == ABReposSectionConnect) {
        ABConnectViewController *connect = [ABConnectViewController new];
        UINavigationController *nav = [[UINavigationController alloc]
            initWithRootViewController:connect];
        [self presentViewController:nav animated:YES completion:nil];
        return;
    }
    if (indexPath.section == ABReposSectionWatch && self.config.watch.count > 0) {
        NSString *repo = self.config.watch[indexPath.row];
        [self showRepoActions:repo indexPath:indexPath];
    }
    if (indexPath.section == ABReposSectionFeeds && self.config.feeds.count > 0) {
        NSString *feed = self.config.feeds[indexPath.row];
        [self ab_copyText:feed toast:@"外部源地址已复制"];
    }
}

- (void)showRepoActions:(NSString *)repo indexPath:(NSIndexPath *)indexPath {
    BOOL hidden = [self.config.exclude containsObject:repo];
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:repo message:nil
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction
        actionWithTitle:hidden ? @"在源中显示" : @"在源中隐藏"
                  style:UIAlertActionStyleDefault
                handler:^(UIAlertAction *action) {
                    if (hidden) [weakSelf.config.exclude removeObject:repo];
                    else [weakSelf.config.exclude addObject:repo];
                    [weakSelf.tableView reloadData];
                    [weakSelf saveListsWithToast:hidden ? @"已恢复显示" : @"已隐藏"];
                }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"复制仓库地址"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf ab_copyText:[@"https://github.com/" stringByAppendingString:repo]
                            toast:@"仓库地址已复制"];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"删除仓库"
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [weakSelf confirmDeleteRepo:repo];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)confirmDeleteRepo:(NSString *)repo {
    __weak typeof(self) weakSelf = self;
    [self ab_confirmTitle:[NSString stringWithFormat:@"删除 %@？", repo]
                  message:@"它会从应用源里消失。已备份的 IPA 不受影响。"
              actionTitle:@"删除" destructive:YES handler:^{
        [weakSelf.config.watch removeObject:repo];
        [weakSelf.config.exclude removeObject:repo];
        [weakSelf.tableView reloadData];
        [weakSelf saveListsWithToast:@"仓库已删除"];
    }];
}

#pragma mark - 编辑（排序 / 删除）

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == ABReposSectionWatch) return self.config.watch.count > 0;
    if (indexPath.section == ABReposSectionFeeds) return self.config.feeds.count > 0;
    return NO;
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == ABReposSectionWatch && self.config.watch.count > 1;
}

- (NSIndexPath *)tableView:(UITableView *)tableView
    targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)sourceIndexPath
                         toProposedIndexPath:(NSIndexPath *)proposedDestinationIndexPath {
    if (proposedDestinationIndexPath.section != ABReposSectionWatch) {
        return sourceIndexPath;
    }
    return proposedDestinationIndexPath;
}

- (void)tableView:(UITableView *)tableView
    moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath
           toIndexPath:(NSIndexPath *)destinationIndexPath {
    NSString *repo = self.config.watch[sourceIndexPath.row];
    [self.config.watch removeObjectAtIndex:sourceIndexPath.row];
    [self.config.watch insertObject:repo atIndex:destinationIndexPath.row];
    [self saveListsWithToast:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    __weak typeof(self) weakSelf = self;
    if (indexPath.section == ABReposSectionWatch && self.config.watch.count > 0) {
        NSString *repo = self.config.watch[indexPath.row];
        BOOL hidden = [self.config.exclude containsObject:repo];
        UIContextualAction *toggle = [UIContextualAction
            contextualActionWithStyle:UIContextualActionStyleNormal
                                title:hidden ? @"显示" : @"隐藏"
                              handler:^(UIContextualAction *action, UIView *sourceView,
                                        void (^completion)(BOOL)) {
            if (hidden) [weakSelf.config.exclude removeObject:repo];
            else [weakSelf.config.exclude addObject:repo];
            [weakSelf.tableView reloadData];
            [weakSelf saveListsWithToast:hidden ? @"已恢复显示" : @"已隐藏"];
            completion(YES);
        }];
        toggle.backgroundColor = UIColor.systemOrangeColor;
        toggle.image = [UIImage systemImageNamed:hidden ? @"eye" : @"eye.slash"];

        UIContextualAction *delete = [UIContextualAction
            contextualActionWithStyle:UIContextualActionStyleDestructive
                                title:@"删除"
                              handler:^(UIContextualAction *action, UIView *sourceView,
                                        void (^completion)(BOOL)) {
            completion(YES);
            [weakSelf confirmDeleteRepo:repo];
        }];
        delete.image = [UIImage systemImageNamed:@"trash"];
        return [UISwipeActionsConfiguration configurationWithActions:@[delete, toggle]];
    }
    if (indexPath.section == ABReposSectionFeeds && self.config.feeds.count > 0) {
        NSString *feed = self.config.feeds[indexPath.row];
        UIContextualAction *delete = [UIContextualAction
            contextualActionWithStyle:UIContextualActionStyleDestructive
                                title:@"删除"
                              handler:^(UIContextualAction *action, UIView *sourceView,
                                        void (^completion)(BOOL)) {
            [weakSelf.config.feeds removeObject:feed];
            [weakSelf.tableView reloadData];
            [weakSelf saveListsWithToast:@"外部源已删除"];
            completion(YES);
        }];
        delete.image = [UIImage systemImageNamed:@"trash"];
        return [UISwipeActionsConfiguration configurationWithActions:@[delete]];
    }
    return nil;
}

@end

#pragma mark - 批量导入

@interface ABImportViewController ()
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UISwitch *replaceSwitch;
@end

@implementation ABImportViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"批量导入";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                      target:self action:@selector(cancelTapped)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"导入" style:UIBarButtonItemStyleDone
                                        target:self action:@selector(importTapped)];

    UILabel *hint = [UILabel new];
    hint.text = @"一行一个，仓库和外部源可以混着写，带项目符号、编号、注释都行：";
    hint.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    hint.textColor = UIColor.secondaryLabelColor;
    hint.numberOfLines = 0;
    hint.adjustsFontForContentSizeCategory = YES;
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:hint];

    self.textView = [UITextView new];
    self.textView.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightRegular];
    self.textView.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    self.textView.layer.cornerRadius = 14;
    self.textView.layer.cornerCurve = kCACornerCurveContinuous;
    self.textView.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);
    self.textView.autocorrectionType = UITextAutocorrectionTypeNo;
    self.textView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.textView.text = @"";
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.textView];

    UILabel *example = [UILabel new];
    example.text = @"示例：\n"
                    @"# 我的源\n"
                    @"- SideStore/SideStore\n"
                    @"1. https://github.com/LiveContainer/LiveContainer\n"
                    @"https://example.com/apps.json";
    example.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    example.textColor = UIColor.tertiaryLabelColor;
    example.numberOfLines = 0;
    example.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:example];

    UILabel *replaceLabel = [UILabel new];
    replaceLabel.text = @"替换现有列表（而不是追加）";
    replaceLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    replaceLabel.adjustsFontForContentSizeCategory = YES;
    replaceLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:replaceLabel];

    self.replaceSwitch = [UISwitch new];
    self.replaceSwitch.onTintColor = ABTheme.accentColor;
    self.replaceSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.replaceSwitch];

    [NSLayoutConstraint activateConstraints:@[
        [hint.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:16],
        [hint.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [hint.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [self.textView.topAnchor constraintEqualToAnchor:hint.bottomAnchor constant:12],
        [self.textView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [self.textView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [self.textView.heightAnchor constraintEqualToConstant:220],
        [example.topAnchor constraintEqualToAnchor:self.textView.bottomAnchor constant:12],
        [example.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [example.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [replaceLabel.topAnchor constraintEqualToAnchor:example.bottomAnchor constant:24],
        [replaceLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [self.replaceSwitch.centerYAnchor constraintEqualToAnchor:replaceLabel.centerYAnchor],
        [self.replaceSwitch.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
    ]];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.textView becomeFirstResponder];
}

- (void)cancelTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)importTapped {
    NSString *text = [self.textView.text stringByTrimmingCharactersInSet:
                      NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length == 0) {
        [ABToast show:@"先粘贴要导入的内容" inView:self.view];
        return;
    }
    BOOL replace = self.replaceSwitch.isOn;
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onImport) self.onImport(text, replace);
    }];
}

@end
