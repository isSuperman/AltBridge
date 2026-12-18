#import "ABMirrorsViewController.h"
#import "ABTheme.h"
#import "ABComponents.h"
#import "ABAPIClient.h"
#import "ABStore.h"

@interface ABMirrorsViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) NSArray<ABMirror *> *mirrors;
@property (nonatomic, strong) NSArray<ABMirror *> *visibleMirrors;
@property (nonatomic, strong, nullable) NSError *loadError;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, strong) UISearchController *searchController;
@end

@implementation ABMirrorsViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"GitHub 镜像";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.mirrors = @[];
    self.visibleMirrors = @[];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"搜索镜像域名";
    self.navigationItem.searchController = self.searchController;
    self.definesPresentationContext = YES;

    UIRefreshControl *refresh = [UIRefreshControl new];
    [refresh addTarget:self action:@selector(pullToRefresh)
      forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    [self loadForceRefresh:NO];
}

- (void)pullToRefresh {
    [self loadForceRefresh:YES];
}

- (void)loadForceRefresh:(BOOL)force {
    if (self.loading) return;
    self.loading = YES;
    if (self.mirrors.count == 0) [self updateEmptyState];
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared fetchMirrorsForceRefresh:force
        completion:^(NSArray<ABMirror *> *mirrors, NSString *currentProxy,
                     BOOL autoProxy, NSError *error) {
            weakSelf.loading = NO;
            [weakSelf.refreshControl endRefreshing];
            if (error) {
                if (weakSelf.mirrors.count == 0) weakSelf.loadError = error;
                else [ABToast showError:error inView:weakSelf.view];
            } else {
                weakSelf.loadError = nil;
                weakSelf.currentProxy = currentProxy ?: @"";
                // 可用且测速快的排前面，没测过的放中间，挂了的沉底
                weakSelf.mirrors = [mirrors sortedArrayUsingComparator:
                    ^NSComparisonResult(ABMirror *a, ABMirror *b) {
                        NSInteger rankA = [weakSelf rankOfMirror:a];
                        NSInteger rankB = [weakSelf rankOfMirror:b];
                        if (rankA != rankB) return rankA < rankB
                            ? NSOrderedAscending : NSOrderedDescending;
                        if (a.healthMs != b.healthMs) return a.healthMs < b.healthMs
                            ? NSOrderedAscending : NSOrderedDescending;
                        return [a.host compare:b.host];
                    }];
            }
            [weakSelf applyFilter];
            [weakSelf updateEmptyState];
        }];
}

- (NSInteger)rankOfMirror:(ABMirror *)mirror {
    if (mirror.retired) return 3;
    if (mirror.hasHealth && mirror.healthOK) return 0;
    if (!mirror.hasHealth) return 1;
    return 2;
}

- (void)applyFilter {
    NSString *query = [self.searchController.searchBar.text
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (query.length == 0) {
        self.visibleMirrors = self.mirrors;
    } else {
        self.visibleMirrors = [self.mirrors filteredArrayUsingPredicate:
            [NSPredicate predicateWithBlock:^BOOL(ABMirror *mirror, NSDictionary *bindings) {
                return [mirror.host localizedCaseInsensitiveContainsString:query] ||
                       [mirror.network localizedCaseInsensitiveContainsString:query];
            }]];
    }
    [self.tableView reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self applyFilter];
}

- (void)updateEmptyState {
    if (self.mirrors.count > 0) {
        self.tableView.backgroundView = nil;
        return;
    }
    __weak typeof(self) weakSelf = self;
    ABEmptyView *empty;
    if (self.loadError) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"wifi.exclamationmark"
            title:@"镜像列表加载失败"
            message:self.loadError.localizedDescription
            actionTitle:@"重试"];
        empty.actionHandler = ^{ [weakSelf loadForceRefresh:YES]; };
    } else {
        empty = [[ABEmptyView alloc] initWithSymbol:@"antenna.radiowaves.left.and.right"
            title:@"正在加载镜像列表"
            message:@"服务端会轮换测速每个镜像，列表按实测速度排序。"
            actionTitle:nil];
    }
    self.tableView.backgroundView = empty;
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : (NSInteger)self.visibleMirrors.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 1 && self.visibleMirrors.count > 0) {
        return [NSString stringWithFormat:@"可用镜像 · %lu（按实测速度排序）",
                (unsigned long)self.visibleMirrors.count];
    }
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"镜像只加速服务端自己拉 GitHub（读 IPA、合成图标、备份下载），源里给客户端的地址默认仍是 GitHub 原始地址。";
    }
    return nil;
}

- (void)tableView:(UITableView *)tableView
  willDisplayCell:(UITableViewCell *)cell
forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!tableView.isDragging && !tableView.isDecelerating) {
        [ABMotion animateCell:cell atIndexPath:indexPath];
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [UITableViewCell new];
    if (indexPath.section == 0) {
        cell.contentConfiguration = [ABCells contentWithTitle:@"直连 GitHub"
                                                      subtitle:@"不使用镜像"
                                                        symbol:@"globe"
                                                         color:UIColor.systemGrayColor];
        cell.accessoryType = self.currentProxy.length == 0
            ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return cell;
    }
    ABMirror *mirror = self.visibleMirrors[indexPath.row];
    NSMutableArray *detail = [NSMutableArray array];
    if (mirror.network.length > 0) [detail addObject:mirror.network];
    if (mirror.hasHealth) {
        if (mirror.healthOK) {
            [detail addObject:[NSString stringWithFormat:@"实测 %ld ms", (long)mirror.healthMs]];
        } else {
            [detail addObject:@"最近测速失败"];
        }
        if (mirror.healthCheckedAt) {
            [detail addObject:[ABTheme formatRelativeDate:mirror.healthCheckedAt]];
        }
    } else {
        [detail addObject:@"还没测过"];
    }
    if (mirror.retired) [detail addObject:@"已下线"];

    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = mirror.host;
    content.secondaryText = [detail componentsJoinedByString:@"  ·  "];
    BOOL usable = !mirror.retired && (!mirror.hasHealth || mirror.healthOK);
    content.textProperties.color = usable ? UIColor.labelColor : UIColor.secondaryLabelColor;
    cell.contentConfiguration = content;
    BOOL isCurrent = self.currentProxy.length > 0 &&
        ([self.currentProxy isEqualToString:mirror.base] ||
         [self.currentProxy hasPrefix:mirror.base] ||
         [mirror.base hasPrefix:self.currentProxy]);
    cell.accessoryType = isCurrent
        ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *proxy = @"";
    NSString *label = @"已切换为直连";
    if (indexPath.section == 1) {
        ABMirror *mirror = self.visibleMirrors[indexPath.row];
        proxy = mirror.base;
        label = [NSString stringWithFormat:@"已切换镜像 %@", mirror.host];
    }
    self.currentProxy = proxy;
    [self.tableView reloadData];
    [ABTheme successHaptic];
    [ABToast show:label inView:self.view];
    if (self.onSelectProxy) self.onSelectProxy(proxy);
}

@end
