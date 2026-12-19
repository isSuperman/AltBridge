#import "ABBackupsViewController.h"
#import "ABConnectViewController.h"
#import "ABTheme.h"
#import "ABComponents.h"
#import "ABStore.h"
#import "ABAPIClient.h"

@interface ABBackupsViewController ()
@property (nonatomic, strong, nullable) NSArray<ABBackupApp *> *items;
@property (nonatomic, assign) BOOL backupEnabled;
@property (nonatomic, copy, nullable) NSString *backupRoot;
@property (nonatomic, strong, nullable) NSError *loadError;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, strong, nullable) UIProgressView *downloadProgress;
@property (nonatomic, strong, nullable) NSDictionary<NSString *, NSString *> *iconURLs; // bundleId -> iconURL（从源里匹配）
@end

@implementation ABBackupsViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"IPA 备份";
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.tableView.backgroundColor = UIColor.systemBackgroundColor;

    UIRefreshControl *refresh = [UIRefreshControl new];
    [refresh addTarget:self action:@selector(reloadData)
      forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    [NSNotificationCenter.defaultCenter addObserver:self
        selector:@selector(connectionChanged)
            name:ABConnectionDidChangeNotification object:nil];
    [self reloadData];
}

- (void)connectionChanged {
    self.items = nil;
    self.loadError = nil;
    [self reloadData];
}

- (void)reloadData {
    if (ABStore.shared.demoMode) {
        self.items = @[];
        self.backupEnabled = NO;
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
        [self updateEmptyState];
        return;
    }
    if (!ABStore.shared.isConnected) {
        self.items = nil;
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
        [self updateEmptyState];
        return;
    }
    if (self.loading) return;
    self.loading = YES;
    // 顺带拉一次源，用 bundleId 匹配每个备份应用的图标（失败不影响备份列表）
    __weak typeof(self) weakSelf0 = self;
    [ABAPIClient.shared fetchSourceForceRefresh:NO
        completion:^(ABSource *source, NSError *error) {
            if (!source) return;
            NSMutableDictionary *map = [NSMutableDictionary dictionary];
            for (ABSourceApp *app in source.apps) {
                if (app.bundleIdentifier.length > 0 && app.iconURL.length > 0) {
                    map[app.bundleIdentifier] = app.iconURL;
                }
            }
            weakSelf0.iconURLs = map;
            [weakSelf0.tableView reloadData];
        }];
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared fetchBackupsWithCompletion:
        ^(NSArray<ABBackupApp *> *items, BOOL enabled, NSString *root, NSError *error) {
            weakSelf.loading = NO;
            [weakSelf.refreshControl endRefreshing];
            if (error) {
                if (!weakSelf.items) weakSelf.loadError = error;
                else [ABToast showError:error inView:weakSelf.view];
            } else {
                weakSelf.items = items;
                weakSelf.backupEnabled = enabled;
                weakSelf.backupRoot = root;
                weakSelf.loadError = nil;
            }
            [weakSelf.tableView reloadData];
            [weakSelf updateEmptyState];
        }];
}

- (void)updateEmptyState {
    if (self.items.count > 0) {
        self.tableView.backgroundView = nil;
        return;
    }
    __weak typeof(self) weakSelf = self;
    ABEmptyView *empty;
    if (!ABStore.shared.isConnected && !ABStore.shared.demoMode) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"server.rack"
            title:@"还没有配置服务端"
            message:@"IPA 备份是服务端功能，配置 AltBridge 服务端后可用。"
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
    } else if (ABStore.shared.demoMode) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"externaldrive"
            title:@"演示模式"
            message:@"连接服务器并打开「备份 IPA」后，服务器会把每个应用最新 3 个版本的 IPA 存到本地，这里可以下载或删除。"
            actionTitle:nil];
    } else if (!self.backupEnabled) {
        empty = [[ABEmptyView alloc] initWithSymbol:@"externaldrive.badge.plus"
            title:@"备份还没打开"
            message:@"到「我的」页打开「备份 IPA」，之后源里有更新时服务器会自动把最新版 IPA 存下来，每个应用保留 3 个版本。"
            actionTitle:nil];
    } else {
        empty = [[ABEmptyView alloc] initWithSymbol:@"externaldrive"
            title:@"还没有备份"
            message:@"备份已打开。等源下一次重建、发现新版本时，服务器会在后台自动下载备份。"
            actionTitle:nil];
    }
    self.tableView.backgroundView = empty;
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.items.count > 0 ? (NSInteger)self.items.count + 1 : 0;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 1; // 状态卡
    return (NSInteger)self.items[section - 1].versions.count + 1; // 应用行 + 版本行
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0 && self.backupRoot.length > 0) {
        return [NSString stringWithFormat:@"备份目录：%@", self.backupRoot];
    }
    return nil;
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
    if (indexPath.section == 0) {
        long long total = 0;
        NSInteger files = 0;
        for (ABBackupApp *app in self.items) {
            total += app.size;
            files += (NSInteger)app.versions.count;
        }
        UITableViewCell *cell = [UITableViewCell new];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.contentConfiguration = [ABCells
            contentWithTitle:[NSString stringWithFormat:@"已备份 %lu 个应用 · %ld 个版本",
                              (unsigned long)self.items.count, (long)files]
                    subtitle:[NSString stringWithFormat:@"共占用 %@%@",
                              [ABTheme formatBytes:total],
                              self.backupEnabled ? @"" : @" · 备份开关已关闭"]
                      symbol:@"externaldrive.fill"
                       color:UIColor.systemPurpleColor];
        return cell;
    }

    ABBackupApp *app = self.items[indexPath.section - 1];
    if (indexPath.row == 0) {
        // 应用行：图标 + 名称 + 版本数/总大小
        UITableViewCell *cell = [UITableViewCell new];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        ABIconView *icon = [ABIconView new];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        NSString *iconURL = self.iconURLs[app.bundleIdentifier];
        [icon setIconURL:iconURL.length > 0 ? [NSURL URLWithString:iconURL] : nil
                    name:app.name tintHex:nil];
        UILabel *name = [UILabel new];
        name.text = app.name;
        name.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        name.adjustsFontForContentSizeCategory = YES;
        UILabel *meta = [UILabel new];
        meta.text = [NSString stringWithFormat:@"%lu 个版本 · 共 %@",
                     (unsigned long)app.versions.count, [ABTheme formatBytes:app.size]];
        meta.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        meta.textColor = UIColor.secondaryLabelColor;
        meta.adjustsFontForContentSizeCategory = YES;
        UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[name, meta]];
        labels.axis = UILayoutConstraintAxisVertical;
        labels.spacing = 2;
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, labels]];
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.spacing = 12;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [cell.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [icon.widthAnchor constraintEqualToConstant:44],
            [icon.heightAnchor constraintEqualToConstant:44],
            [stack.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
            [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
            [stack.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:8],
            [stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-8],
        ]];
        return cell;
    }

    ABBackupFile *file = app.versions[indexPath.row - 1];
    UITableViewCell *cell = [UITableViewCell new];
    NSMutableArray *detail = [NSMutableArray array];
    [detail addObject:[ABTheme formatBytes:file.size]];
    if (file.savedAt) [detail addObject:[ABTheme formatRelativeDate:file.savedAt]];
    NSString *title = file.version.length > 0
        ? [NSString stringWithFormat:@"%@%@",
           file.version,
           file.buildVersion.length > 0 &&
           ![file.buildVersion isEqualToString:file.version]
               ? [NSString stringWithFormat:@" (%@)", file.buildVersion] : @""]
        : file.file;
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = title;
    content.secondaryText = [detail componentsJoinedByString:@"  ·  "];
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(7, 16, 7, 16);
    cell.contentConfiguration = content;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 || indexPath.row == 0) return;
    ABBackupApp *app = self.items[indexPath.section - 1];
    ABBackupFile *file = app.versions[indexPath.row - 1];
    [self showActionsForApp:app file:file indexPath:indexPath];
}

- (void)showActionsForApp:(ABBackupApp *)app
                     file:(ABBackupFile *)file
                indexPath:(NSIndexPath *)indexPath {
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:@"%@ %@", app.name, file.version]
                         message:file.file
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"导入 LCSign"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf importToLCSignFile:file forApp:app];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"分享 IPA"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf downloadFile:file forApp:app];
        }]];
    if (file.sha256.length > 0) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"复制 SHA256"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                [weakSelf ab_copyText:file.sha256 toast:@"SHA256 已复制"];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"删除这个版本"
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [weakSelf confirmDeleteFile:file forApp:app];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"删除该应用全部备份"
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [weakSelf confirmDeleteAllForApp:app];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)downloadFile:(ABBackupFile *)file forApp:(ABBackupApp *)app {
    if (self.downloadProgress) return;
    UIProgressView *progress = [[UIProgressView alloc]
        initWithProgressViewStyle:UIProgressViewStyleBar];
    progress.progressTintColor = ABTheme.accentColor;
    progress.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *host = self.navigationController.view ?: self.view;
    [host addSubview:progress];
    [NSLayoutConstraint activateConstraints:@[
        [progress.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor],
        [progress.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
        [progress.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
    ]];
    self.downloadProgress = progress;
    [ABToast show:[NSString stringWithFormat:@"正在下载 %@…", file.file] inView:self.view];

    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared downloadBackupFileForBundle:app.bundleIdentifier
                                               file:file.file
        progress:^(double fraction) {
            weakSelf.downloadProgress.progress = (float)fraction;
        }
        completion:^(NSURL *fileURL, NSError *error) {
            [weakSelf.downloadProgress removeFromSuperview];
            weakSelf.downloadProgress = nil;
            if (error) {
                [ABToast showError:error inView:weakSelf.view];
                return;
            }
            [ABTheme successHaptic];
            UIActivityViewController *share = [[UIActivityViewController alloc]
                initWithActivityItems:@[fileURL] applicationActivities:nil];
            share.popoverPresentationController.sourceView = weakSelf.view;
            share.popoverPresentationController.sourceRect =
                CGRectMake(CGRectGetMidX(weakSelf.view.bounds),
                           CGRectGetMidY(weakSelf.view.bounds), 1, 1);
            [weakSelf presentViewController:share animated:YES completion:nil];
        }];
}

- (void)confirmDeleteFile:(ABBackupFile *)file forApp:(ABBackupApp *)app {
    __weak typeof(self) weakSelf = self;
    [self ab_confirmTitle:@"删除这个备份版本？"
                  message:[NSString stringWithFormat:@"%@ %@（%@）会从服务器上删掉。",
                           app.name, file.version, [ABTheme formatBytes:file.size]]
              actionTitle:@"删除" destructive:YES handler:^{
        [ABAPIClient.shared deleteBackupFileForBundle:app.bundleIdentifier
                                                 file:file.file
            completion:^(NSError *error) {
                if (error) {
                    [ABToast showError:error inView:weakSelf.view];
                    return;
                }
                [ABToast show:@"已删除" inView:weakSelf.view];
                [weakSelf reloadData];
            }];
    }];
}

- (void)confirmDeleteAllForApp:(ABBackupApp *)app {
    __weak typeof(self) weakSelf = self;
    [self ab_confirmTitle:[NSString stringWithFormat:@"删除 %@ 的全部备份？", app.name]
                  message:[NSString stringWithFormat:@"共 %lu 个版本、%@，会从服务器上删掉。",
                           (unsigned long)app.versions.count,
                           [ABTheme formatBytes:app.size]]
              actionTitle:@"全部删除" destructive:YES handler:^{
        [ABAPIClient.shared deleteBackupsForBundles:@[app.bundleIdentifier]
            completion:^(NSError *error) {
                if (error) {
                    [ABToast showError:error inView:weakSelf.view];
                    return;
                }
                [ABToast show:@"已删除" inView:weakSelf.view];
                [weakSelf reloadData];
            }];
    }];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 || indexPath.row == 0) return nil;
    ABBackupApp *app = self.items[indexPath.section - 1];
    ABBackupFile *file = app.versions[indexPath.row - 1];
    __weak typeof(self) weakSelf = self;
    UIContextualAction *download = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleNormal
                            title:@"下载"
                          handler:^(UIContextualAction *action, UIView *sourceView,
                                    void (^completion)(BOOL)) {
            completion(YES);
            [weakSelf downloadFile:file forApp:app];
        }];
    download.backgroundColor = ABTheme.accentColor;
    download.image = [UIImage systemImageNamed:@"arrow.down.circle"];
    UIContextualAction *delete = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleDestructive
                            title:@"删除"
                          handler:^(UIContextualAction *action, UIView *sourceView,
                                    void (^completion)(BOOL)) {
            completion(YES);
            [weakSelf confirmDeleteFile:file forApp:app];
        }];
    delete.image = [UIImage systemImageNamed:@"trash"];
    return [UISwipeActionsConfiguration configurationWithActions:@[delete, download]];
}

- (void)importToLCSignFile:(ABBackupFile *)file forApp:(ABBackupApp *)app {
    NSString *server = ABStore.shared.serverURLString;
    if (server.length == 0) {
        [ABToast show:@"连接服务器后才能导入备份" inView:self.view];
        return;
    }
    NSCharacterSet *allowed = [NSCharacterSet URLQueryAllowedCharacterSet];
    NSString *directURL = [NSString stringWithFormat:@"%@/backup-file?bundle=%@&file=%@&key=%@",
        server,
        [app.bundleIdentifier stringByAddingPercentEncodingWithAllowedCharacters:allowed],
        [file.file stringByAddingPercentEncodingWithAllowedCharacters:allowed],
        [(ABStore.shared.adminKey ?: @"") stringByAddingPercentEncodingWithAllowedCharacters:allowed]];
    __weak typeof(self) weakSelf = self;
    // 备份文件在服务端，直连就是从服务端下载；镜像则用源里对应版本的
    // GitHub 地址套服务端配置的镜像前缀（ghproxy 类镜像代理不了服务端地址）
    [ABAPIClient.shared fetchConfigWithCompletion:^(ABConfig *config, NSError *error) {
        NSString *prefix = [ABLCSign normalizeMirrorPrefix:config.proxy];
        if (prefix.length == 0) {
            [ABLCSign presentImportFrom:weakSelf
                            directTitle:@"直连（从服务端备份下载）" directURL:directURL
                            mirrorTitle:@"使用镜像（服务端未配置）" mirrorURL:nil
                             mirrorHint:@"服务端未配置镜像，到「我的」页设置 GitHub 镜像加速"
                                   name:file.file sha256:file.sha256];
            return;
        }
        [ABAPIClient.shared fetchSourceForceRefresh:NO
            completion:^(ABSource *source, NSError *sourceError) {
            NSString *mirror = nil;
            for (ABSourceApp *sourceApp in source.apps) {
                if (![sourceApp.bundleIdentifier isEqualToString:app.bundleIdentifier]) continue;
                for (ABAppVersion *v in sourceApp.versions) {
                    if ([v.version isEqualToString:file.version] ||
                        [v.downloadURL.lastPathComponent isEqualToString:file.file]) {
                        mirror = [ABLCSign mirrorURL:v.downloadURL prefix:prefix];
                        break;
                    }
                }
                if (mirror) break;
            }
            NSString *mirrorTitle = [NSString stringWithFormat:@"使用镜像（%@，从 GitHub 下载）",
                [NSURL URLWithString:prefix].host ?: prefix];
            [ABLCSign presentImportFrom:weakSelf
                            directTitle:@"直连（从服务端备份下载）" directURL:directURL
                            mirrorTitle:mirrorTitle mirrorURL:mirror
                             mirrorHint:@"源里没找到这个版本对应的 GitHub 地址，只能直连"
                                   name:file.file sha256:file.sha256];
        }];
    }];
}

@end
