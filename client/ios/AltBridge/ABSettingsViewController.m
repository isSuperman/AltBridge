#import "ABSettingsViewController.h"
#import "ABConnectViewController.h"
#import "ABFormViewController.h"
#import "ABMirrorsViewController.h"
#import "ABBackupsViewController.h"
#import "ABTheme.h"
#import "ABComponents.h"
#import "ABStore.h"
#import "ABAPIClient.h"
#import "ABDemoData.h"
#import <SafariServices/SafariServices.h>
#import <PhotosUI/PhotosUI.h>

/// 带开关的设置行
@interface ABSwitchCell : UITableViewCell
@property (nonatomic, strong) UISwitch *toggle;
@property (nonatomic, copy, nullable) void (^onToggle)(BOOL isOn);
@end

@implementation ABSwitchCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _toggle = [UISwitch new];
        _toggle.onTintColor = ABTheme.accentColor;
        [_toggle addTarget:self action:@selector(toggled)
          forControlEvents:UIControlEventValueChanged];
        self.accessoryView = _toggle;
    }
    return self;
}
- (void)toggled {
    [ABTheme selectionHaptic];
    if (self.onToggle) self.onToggle(self.toggle.isOn);
}
@end

@interface ABSettingsViewController () <PHPickerViewControllerDelegate>
@property (nonatomic, strong, nullable) ABConfig *config;
@property (nonatomic, strong, nullable) NSError *loadError;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, strong) NSArray<NSArray<NSDictionary *> *> *sections;
@property (nonatomic, strong) NSArray<NSString *> *sectionTitles;
@property (nonatomic, strong) NSArray<NSString *> *sectionFooters;
@end

@implementation ABSettingsViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"我的";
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
    [self rebuildSections];
    [self reloadData];
}

- (void)connectionChanged {
    self.config = nil;
    self.loadError = nil;
    [self rebuildSections];
    [self.tableView reloadData];
    [self reloadData];
}

- (void)reloadData {
    if (ABStore.shared.demoMode) {
        self.config = ABDemoData.config;
        [self.refreshControl endRefreshing];
        [self rebuildSections];
        [self.tableView reloadData];
        return;
    }
    if (!ABStore.shared.isConnected) {
        self.config = nil;
        [self.refreshControl endRefreshing];
        [self rebuildSections];
        [self.tableView reloadData];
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
        [weakSelf rebuildSections];
        [weakSelf.tableView reloadData];
    }];
}

#pragma mark - 行模型

- (NSDictionary *)row:(NSString *)key
                title:(NSString *)title
                value:(NSString *)value
               symbol:(NSString *)symbol
                color:(UIColor *)color
           disclosure:(BOOL)disclosure {
    return @{@"key": key, @"title": title, @"value": value ?: @"",
             @"symbol": symbol, @"color": color, @"disclosure": @(disclosure)};
}

- (NSDictionary *)switchRow:(NSString *)key
                      title:(NSString *)title
                     symbol:(NSString *)symbol
                      color:(UIColor *)color
                         on:(BOOL)on
                    enabled:(BOOL)enabled {
    return @{@"key": key, @"title": title, @"symbol": symbol, @"color": color,
             @"switch": @YES, @"on": @(on), @"enabled": @(enabled)};
}

- (NSString *)ttlLabel:(NSInteger)ttl {
    if (ttl < 60) return [NSString stringWithFormat:@"%ld 秒", (long)ttl];
    if (ttl < 3600) return [NSString stringWithFormat:@"%ld 分钟", (long)(ttl / 60)];
    if (ttl < 86400) return [NSString stringWithFormat:@"%ld 小时", (long)(ttl / 3600)];
    return @"1 天";
}

- (void)rebuildSections {
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *titles = [NSMutableArray array];
    NSMutableArray *footers = [NSMutableArray array];
    BOOL connected = ABStore.shared.isConnected;
    BOOL demo = ABStore.shared.demoMode;
    ABConfig *config = self.config;

    // 服务器
    NSMutableArray *server = [NSMutableArray array];
    if (demo) {
        [server addObject:[self row:@"connect" title:@"连接服务器" value:@"演示模式"
                             symbol:@"server.rack" color:ABTheme.accentColor disclosure:YES]];
        [server addObject:[self row:@"exitDemo" title:@"退出演示模式" value:nil
                             symbol:@"xmark.circle" color:UIColor.systemGrayColor disclosure:NO]];
    } else if (connected) {
        NSURL *url = [NSURL URLWithString:ABStore.shared.serverURLString];
        NSString *host = url.port
            ? [NSString stringWithFormat:@"%@:%@", url.host, url.port] : url.host;
        [server addObject:[self row:@"server" title:@"服务器" value:host
                             symbol:@"server.rack" color:ABTheme.accentColor disclosure:YES]];
        NSString *cacheValue = @"—";
        if ([config.cacheState isEqualToString:@"fresh"]) cacheValue = @"新鲜";
        else if ([config.cacheState isEqualToString:@"expired"]) cacheValue = @"已过期，下次访问自动刷新";
        else if ([config.cacheState isEqualToString:@"missing"]) cacheValue = @"还没生成";
        if (config.cacheGeneratedAt) {
            cacheValue = [cacheValue stringByAppendingFormat:@" · %@",
                          [ABTheme formatRelativeDate:config.cacheGeneratedAt]];
        }
        [server addObject:[self row:@"cache" title:@"源缓存" value:cacheValue
                             symbol:@"clock.arrow.circlepath" color:UIColor.systemTealColor
                         disclosure:NO]];
        NSString *versionValue = config.serverVersion.length > 0
            ? [NSString stringWithFormat:@"v%@", config.serverVersion] : @"未知（服务端较旧）";
        if (config.buildTime.length > 0) {
            versionValue = [versionValue stringByAppendingFormat:@" · %@ 构建",
                [config.buildTime substringWithRange:NSMakeRange(5, MIN((NSUInteger)5, config.buildTime.length - 5))]];
        }
        [server addObject:[self row:@"serverVersion" title:@"服务端版本" value:versionValue
                             symbol:@"info.circle" color:UIColor.systemIndigoColor disclosure:NO]];
        [server addObject:[self row:@"webAdmin" title:@"打开网页管理页" value:nil
                             symbol:@"safari" color:UIColor.systemBlueColor disclosure:YES]];
        [server addObject:[self row:@"disconnect" title:@"断开连接" value:nil
                             symbol:@"link.badge.plus" color:UIColor.systemRedColor disclosure:NO]];
    } else {
        [server addObject:[self row:@"connect" title:@"连接服务器" value:@"未连接"
                             symbol:@"server.rack" color:ABTheme.accentColor disclosure:YES]];
    }
    // 本地 GitHub Token 始终可用（商店直连 GitHub 时提限额）
    [server insertObject:[self row:@"localToken" title:@"GitHub Token（本地）"
                          value:ABStore.shared.githubToken.length > 0 ? @"已设置" : @"未设置"
                         symbol:@"key" color:UIColor.systemGrayColor disclosure:YES]
                 atIndex:0];
    if (!connected && !demo) {
        // 未配置服务端：只留配置入口，服务端管理配置好才出现
        [server removeAllObjects];
        [server addObject:[self row:@"localToken" title:@"GitHub Token"
                              value:ABStore.shared.githubToken.length > 0 ? @"已设置" : @"未设置"
                             symbol:@"key" color:UIColor.systemGrayColor disclosure:YES]];
        [server addObject:[self row:@"connect" title:@"配置 AltBridge 服务端（可选）"
                              value:@"未配置"
                             symbol:@"server.rack" color:ABTheme.accentColor disclosure:YES]];
    }
    [sections addObject:server];
    [titles addObject:@""];
    [footers addObject:connected
        ? @"服务端是可选的自建源；管理密钥只保存在这台设备的钥匙串里。"
        : @"不配服务端也能逛商店：本地收录和订阅源存在手机上。填 GitHub Token 可提高接口限额。"];

    if (config) {
        // 源设置
        [sections addObject:@[
            [self row:@"name" title:@"源名称" value:config.name
               symbol:@"textformat" color:UIColor.systemIndigoColor disclosure:YES],
            [self row:@"icon" title:@"源图标"
                value:config.iconUploaded ? @"已上传" : (config.icon.length > 0 ? @"自定义链接" : @"默认")
               symbol:@"photo" color:UIColor.systemPinkColor disclosure:YES],
            [self row:@"sort" title:@"源内应用排序"
                value:[config.sort isEqualToString:@"added"] ? @"按添加时间" : @"按名称升序"
               symbol:@"arrow.up.arrow.down" color:UIColor.systemBlueColor disclosure:YES],
            [self switchRow:@"prerelease" title:@"包含预发布版本"
                     symbol:@"flask" color:UIColor.systemOrangeColor
                         on:config.prerelease enabled:YES],
            [self row:@"ttl" title:@"缓存刷新间隔" value:[self ttlLabel:config.ttl]
               symbol:@"timer" color:UIColor.systemTealColor disclosure:YES],
            [self row:@"refresh" title:@"立即刷新源" value:nil
               symbol:@"arrow.clockwise" color:ABTheme.accentColor disclosure:NO],
        ]];
        [titles addObject:@"源设置"];
        [footers addObject:@"包含预发布后，beta / alpha 版本也会出现在源里。刷新间隔是主源缓存多久重建一次。"];

        // GitHub
        NSString *tokenValue = config.tokenSet
            ? [NSString stringWithFormat:@"%@ · %@",
               [config.tokenSource isEqualToString:@"env"] ? @"环境变量" : @"已设置",
               config.tokenHint ?: @""]
            : @"未设置（匿名 60 次/小时）";
        NSString *proxyValue = config.proxy.length > 0
            ? ([NSURL URLWithString:config.proxy].host ?: config.proxy)
            : @"直连";
        [sections addObject:@[
            [self row:@"token" title:@"GitHub Token" value:tokenValue
               symbol:@"key.fill" color:UIColor.systemGrayColor disclosure:YES],
            [self row:@"mirrors" title:@"GitHub 镜像加速" value:proxyValue
               symbol:@"antenna.radiowaves.left.and.right" color:UIColor.systemGreenColor
             disclosure:YES],
            [self row:@"proxyTest" title:@"测速当前镜像" value:nil
               symbol:@"speedometer" color:UIColor.systemGreenColor disclosure:NO],
            [self switchRow:@"autoProxy" title:@"自动选择最快的镜像"
                     symbol:@"wand.and.stars" color:UIColor.systemGreenColor
                         on:config.autoProxy enabled:YES],
            [self switchRow:@"proxyInSource" title:@"主源里也使用镜像地址"
                     symbol:@"link" color:UIColor.systemGreenColor
                         on:config.proxyInSource enabled:YES],
        ]];
        [titles addObject:@"GitHub"];
        [footers addObject:@"Token 让服务端拉 GitHub 时不受匿名限额。镜像默认只加速服务端；打开最后一项后，源里的图标地址也会套镜像，适合客户端网络不通的环境。"];

        // 备份
        [sections addObject:@[
            [self row:@"backups" title:@"IPA 备份" value:nil
               symbol:@"externaldrive" color:UIColor.systemPurpleColor disclosure:YES],
            [self switchRow:@"backup" title:@"备份 IPA"
                     symbol:@"externaldrive.fill" color:UIColor.systemPurpleColor
                         on:config.backup enabled:config.backupAvailable],
        ]];
        [titles addObject:@"备份"];
        [footers addObject:config.backupAvailable
            ? @"打开后，有更新时服务器会把最新版 IPA 存到本地，每个应用保留 3 个版本。点上方「IPA 备份」查看和下载。"
            : @"仅 Docker / Node 版可用，当前服务器不支持本地备份。"];

        // 描述本地化
        NSString *llmValue = config.llmModel.length > 0
            ? config.llmModel : @"未配置";
        [sections addObject:@[
            [self switchRow:@"localize" title:@"描述本地化（简体中文）"
                     symbol:@"character.book.closed" color:UIColor.systemPinkColor
                         on:config.localize enabled:YES],
            [self row:@"llm" title:@"翻译模型" value:llmValue
               symbol:@"sparkles" color:UIColor.systemPinkColor disclosure:YES],
        ]];
        [titles addObject:@"描述本地化"];
        [footers addObject:@"只翻译英文为主的描述和更新日志，译文会缓存。用 OpenAI 兼容接口，支持 DeepSeek、OpenAI 或自建网关。"];
    }

    // 关于
    NSString *version = [NSBundle.mainBundle
        objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"1.0";
    NSString *build = [NSBundle.mainBundle
        objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"1";
    [sections addObject:@[
        [self row:@"about" title:@"AltBridge"
            value:[NSString stringWithFormat:@"%@ (%@)", version, build]
           symbol:@"info.circle" color:UIColor.systemGrayColor disclosure:NO],
        [self row:@"github" title:@"AltBridge 项目主页" value:nil
           symbol:@"chevron.left.forwardslash.chevron.right"
            color:UIColor.labelColor disclosure:YES],
    ]];
    [titles addObject:@"关于"];
    [footers addObject:@"AltBridge 是 GitHub Release 应用商店：本地收录、订阅三方源，也可连接自建服务端统一管理。"];

    self.sections = sections;
    self.sectionTitles = titles;
    self.sectionFooters = footers;
    [self updateStatusHeader];
}

/// 已配置服务端时顶部状态小卡片：地址 + 版本 + 缓存状态
- (void)updateStatusHeader {
    if (!ABStore.shared.isConnected) {
        self.tableView.tableHeaderView = nil;
        return;
    }
    NSURL *url = [NSURL URLWithString:ABStore.shared.serverURLString];
    NSString *host = url.port
        ? [NSString stringWithFormat:@"%@:%@", url.host, url.port] : (url.host ?: @"服务端");
    NSMutableArray *bits = [NSMutableArray array];
    if (self.config.serverVersion.length > 0)
        [bits addObject:[NSString stringWithFormat:@"服务端 v%@", self.config.serverVersion]];
    if ([self.config.cacheState isEqualToString:@"fresh"]) [bits addObject:@"源缓存新鲜"];
    else if ([self.config.cacheState isEqualToString:@"expired"]) [bits addObject:@"源缓存已过期"];
    else if ([self.config.cacheState isEqualToString:@"missing"]) [bits addObject:@"源还没生成"];
    if (self.config.cacheGeneratedAt)
        [bits addObject:[NSString stringWithFormat:@"%@更新",
                         [ABTheme formatRelativeDate:self.config.cacheGeneratedAt]]];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 84)];
    header.backgroundColor = UIColor.systemBackgroundColor;
    UIView *card = [UIView new];
    card.backgroundColor = UIColor.secondarySystemBackgroundColor;
    card.layer.cornerRadius = 16;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [ABTheme symbol:@"server.rack" pointSize:20 weight:UIImageSymbolWeightSemibold]];
    icon.tintColor = ABTheme.accentColor;
    icon.contentMode = UIViewContentModeCenter;
    UILabel *title = [UILabel new];
    title.text = host;
    title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    title.adjustsFontForContentSizeCategory = YES;
    UILabel *subtitle = [UILabel new];
    subtitle.text = bits.count > 0 ? [bits componentsJoinedByString:@" · "] : @"已连接";
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.adjustsFontForContentSizeCategory = YES;
    UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[title, subtitle]];
    labels.axis = UILayoutConstraintAxisVertical;
    labels.spacing = 2;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, labels]];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];
    [header addSubview:card];
    [NSLayoutConstraint activateConstraints:@[
        [card.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [card.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16],
        [card.topAnchor constraintEqualToAnchor:header.topAnchor constant:8],
        [card.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-8],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12],
    ]];
    self.tableView.tableHeaderView = header;
}

#pragma mark - 保存

- (void)saveBody:(NSDictionary *)body toast:(NSString *)toast {
    if (ABStore.shared.demoMode) {
        [ABToast show:@"演示模式下改动不会保存" inView:self.view];
        self.config = ABDemoData.config;
        [self rebuildSections];
        [self.tableView reloadData];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared saveConfig:body completion:^(ABConfig *config, NSError *error) {
        if (error) {
            [ABToast showError:error inView:weakSelf.view];
            [weakSelf reloadData];
            return;
        }
        weakSelf.config = config;
        [weakSelf rebuildSections];
        [weakSelf.tableView reloadData];
        if (toast.length > 0) {
            [ABTheme successHaptic];
            [ABToast show:toast inView:weakSelf.view];
        }
    }];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sectionTitles[section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.sectionFooters[section];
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
    NSDictionary *row = self.sections[indexPath.section][indexPath.row];
    if ([row[@"switch"] boolValue]) {
        ABSwitchCell *cell = [ABSwitchCell new];
        cell.contentConfiguration = [ABCells contentWithTitle:row[@"title"]
                                                      subtitle:nil
                                                        symbol:row[@"symbol"]
                                                         color:row[@"color"]];
        cell.toggle.on = [row[@"on"] boolValue];
        cell.toggle.enabled = [row[@"enabled"] boolValue];
        NSString *key = row[@"key"];
        __weak typeof(self) weakSelf = self;
        cell.onToggle = ^(BOOL isOn) { [weakSelf switchToggled:key isOn:isOn]; };
        return cell;
    }
    UITableViewCell *cell = [ABCells valueCellWithTitle:row[@"title"]
                                                  value:row[@"value"]
                                                 symbol:row[@"symbol"]
                                                  color:row[@"color"]
                                             disclosure:[row[@"disclosure"] boolValue]];
    if ([row[@"key"] isEqualToString:@"disconnect"]) {
        UIListContentConfiguration *content =
            (UIListContentConfiguration *)cell.contentConfiguration;
        content.textProperties.color = UIColor.systemRedColor;
        cell.contentConfiguration = content;
    }
    return cell;
}

- (void)switchToggled:(NSString *)key isOn:(BOOL)isOn {
    // 先本地更新，保存失败会重新拉配置回滚
    if ([key isEqualToString:@"prerelease"]) self.config.prerelease = isOn;
    if ([key isEqualToString:@"autoProxy"]) self.config.autoProxy = isOn;
    if ([key isEqualToString:@"proxyInSource"]) self.config.proxyInSource = isOn;
    if ([key isEqualToString:@"backup"]) self.config.backup = isOn;
    if ([key isEqualToString:@"localize"]) self.config.localize = isOn;
    NSString *toast = nil;
    if ([key isEqualToString:@"backup"] && isOn) toast = @"备份已打开，正在补备份现有应用";
    if ([key isEqualToString:@"prerelease"]) toast = isOn ? @"将包含预发布版本" : @"只显示正式版";
    [self saveBody:@{key: @(isOn)} toast:toast];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row = self.sections[indexPath.section][indexPath.row];
    NSString *key = row[@"key"];
    if ([key isEqualToString:@"connect"] || [key isEqualToString:@"server"]) {
        [self presentConnect];
    } else if ([key isEqualToString:@"exitDemo"]) {
        ABStore.shared.demoMode = NO;
        [NSNotificationCenter.defaultCenter
            postNotificationName:ABConnectionDidChangeNotification object:nil];
    } else if ([key isEqualToString:@"disconnect"]) {
        [self confirmDisconnect];
    } else if ([key isEqualToString:@"backups"]) {
        [self.navigationController pushViewController:[ABBackupsViewController new]
                                             animated:YES];
    } else if ([key isEqualToString:@"webAdmin"]) {
        [self openWebAdmin];
    } else if ([key isEqualToString:@"name"]) {
        [self editSourceName];
    } else if ([key isEqualToString:@"icon"]) {
        [self editSourceIcon];
    } else if ([key isEqualToString:@"sort"]) {
        [self editSort];
    } else if ([key isEqualToString:@"ttl"]) {
        [self editTTL];
    } else if ([key isEqualToString:@"refresh"]) {
        [self refreshSource];
    } else if ([key isEqualToString:@"localToken"]) {
        [self editLocalToken];
    } else if ([key isEqualToString:@"token"]) {
        [self editToken];
    } else if ([key isEqualToString:@"mirrors"]) {
        [self openMirrors];
    } else if ([key isEqualToString:@"proxyTest"]) {
        [self testCurrentProxy];
    } else if ([key isEqualToString:@"llm"]) {
        [self editLLM];
    } else if ([key isEqualToString:@"github"]) {
        SFSafariViewController *safari = [[SFSafariViewController alloc]
            initWithURL:[NSURL URLWithString:@"https://github.com/isSuperman/AltBridge"]];
        safari.preferredControlTintColor = ABTheme.accentColor;
        [self presentViewController:safari animated:YES completion:nil];
    }
}

#pragma mark - 动作

- (void)presentConnect {
    ABConnectViewController *connect = [ABConnectViewController new];
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:connect];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)editLocalToken {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"GitHub Token"
                         message:@"可选。匿名限额 60 次/小时，填 Token 后 5000 次/小时。只存在钥匙串里。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"ghp_… / github_pat_…";
        field.secureTextEntry = YES;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存"
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSString *value = [alert.textFields.firstObject.text
                stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            ABStore.shared.githubToken = value.length > 0 ? value : nil;
            [ABToast show:value.length > 0 ? @"Token 已保存" : @"Token 已清除" inView:weakSelf.view];
            [weakSelf rebuildSections];
            [weakSelf.tableView reloadData];
        }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)confirmDisconnect {
    __weak typeof(self) weakSelf = self;
    [self ab_confirmTitle:@"断开连接？"
                  message:@"服务器地址和管理密钥会从这台设备上移除，服务器上的配置不受影响。"
              actionTitle:@"断开" destructive:YES handler:^{
        [ABStore.shared disconnect];
        [ABToast show:@"已断开" inView:weakSelf.view];
    }];
}

- (void)openWebAdmin {
    NSString *urlString = [ABStore.shared.serverURLString stringByAppendingString:@"/admin"];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) return;
    SFSafariViewController *safari = [[SFSafariViewController alloc] initWithURL:url];
    safari.preferredControlTintColor = ABTheme.accentColor;
    [self presentViewController:safari animated:YES completion:nil];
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

- (void)editSourceName {
    ABFormField *field = [ABFormField fieldWithKey:@"name" title:@"源名称"];
    field.value = self.config.name;
    field.placeholder = @"My Apps";
    field.autocapitalization = YES;
    field.footer = @"显示在 AltStore / SideStore 里的源标题。";
    ABFormViewController *form = [ABFormViewController new];
    form.formTitle = @"源名称";
    form.fields = @[field];
    __weak typeof(self) weakSelf = self;
    __weak ABFormViewController *weakForm = form;
    form.onSave = ^BOOL(NSDictionary<NSString *, NSString *> *values) {
        NSString *name = [values[@"name"] stringByTrimmingCharactersInSet:
                          NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (name.length == 0) {
            [ABToast show:@"源名称不能为空" inView:weakForm.view];
            return NO;
        }
        [weakSelf saveBody:@{@"name": name} toast:@"源名称已更新"];
        return YES;
    };
    [self presentForm:form];
}

- (void)editSourceIcon {
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"源图标"
                         message:self.config.iconUploaded ? @"当前使用本地上传的图标，保存在服务端。"
                               : (self.config.icon.length > 0 ? @"当前使用自定义图片链接。" : @"当前使用服务端默认图标。")
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"从相册上传" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
            PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
            cfg.selectionLimit = 1;
            cfg.filter = [PHPickerFilter imagesFilter];
            PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:cfg];
            picker.delegate = weakSelf;
            [weakSelf presentViewController:picker animated:YES completion:nil];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"填图片链接" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) { [weakSelf editSourceIconURL]; }]];
    if (self.config.iconUploaded) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"清除上传的图标" style:UIAlertActionStyleDestructive
            handler:^(UIAlertAction *a) {
                [ABAPIClient.shared deleteUploadedSourceIconWithCompletion:^(NSError *error) {
                    if (error) { [ABToast show:error.localizedDescription inView:weakSelf.view]; return; }
                    [ABToast show:@"已清除上传图标" inView:weakSelf.view];
                    [weakSelf reloadData];
                }];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker
    didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *provider = results.firstObject.itemProvider;
    if (!provider) return;
    __weak typeof(self) weakSelf = self;
    [provider loadObjectOfClass:UIImage.class completionHandler:^(id<NSItemProviderReading> object, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImage *image = [object isKindOfClass:UIImage.class] ? (UIImage *)object : nil;
            if (!image) { [ABToast show:@"读取图片失败" inView:weakSelf.view]; return; }
            // 缩到最大 512px 再上传
            CGFloat maxSide = 512;
            CGFloat scale = MIN(1, maxSide / MAX(image.size.width, image.size.height));
            CGSize size = CGSizeMake(image.size.width * scale, image.size.height * scale);
            UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
            UIImage *resized = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
            }];
            NSData *data = UIImagePNGRepresentation(resized);
            [ABToast show:@"正在上传图标…" inView:weakSelf.view];
            [ABAPIClient.shared uploadSourceIconData:data completion:^(NSError *uploadError) {
                if (uploadError) { [ABToast show:uploadError.localizedDescription inView:weakSelf.view]; return; }
                [ABToast show:@"源图标已上传" inView:weakSelf.view];
                [weakSelf reloadData];
            }];
        });
    }];
}

- (void)editSourceIconURL {
    ABFormField *field = [ABFormField fieldWithKey:@"icon" title:@"图标地址"];
    field.value = self.config.icon;
    field.placeholder = @"留空用默认图标";
    field.keyboardType = UIKeyboardTypeURL;
    field.footer = @"显示在 AltStore / SideStore 源列表和本客户端首页的图标。留空使用服务端默认图标，也可以填任意 http/https 图片链接。";
    ABFormViewController *form = [ABFormViewController new];
    form.formTitle = @"源图标";
    form.fields = @[field];
    __weak typeof(self) weakSelf = self;
    __weak ABFormViewController *weakForm = form;
    form.onSave = ^BOOL(NSDictionary<NSString *, NSString *> *values) {
        NSString *icon = [values[@"icon"] stringByTrimmingCharactersInSet:
                          NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (icon.length > 0 &&
            ![icon.lowercaseString hasPrefix:@"http://"] &&
            ![icon.lowercaseString hasPrefix:@"https://"]) {
            [ABToast show:@"图标地址必须是 http/https 链接" inView:weakForm.view];
            return NO;
        }
        [weakSelf saveBody:@{@"icon": icon}
                     toast:icon.length > 0 ? @"源图标已更新" : @"已恢复默认图标"];
        return YES;
    };
    [self presentForm:form];
}

- (void)editTTL {
    NSArray<NSNumber *> *options = @[@30, @60, @300, @600, @1800, @3600, @21600, @86400];
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"缓存刷新间隔"
                         message:@"主源缓存多久重建一次。太短会频繁打 GitHub API，太长客户端看不到更新。"
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSNumber *option in options) {
        NSString *title = [self ttlLabel:option.integerValue];
        if (option.integerValue == self.config.ttl) {
            title = [title stringByAppendingString:@"  ✓"];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:title
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                [weakSelf saveBody:@{@"ttl": option}
                             toast:[NSString stringWithFormat:@"刷新间隔已设为 %@",
                                    [weakSelf ttlLabel:option.integerValue]]];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)refreshSource {
    if (ABStore.shared.demoMode) {
        [ABToast show:@"演示模式下没有服务器可刷新" inView:self.view];
        return;
    }
    [ABToast show:@"正在让服务器重建源，可能需要一会儿…" inView:self.view];
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared refreshSourceWithCompletion:^(ABSource *source, NSError *error) {
        if (error) {
            [ABToast showError:error inView:weakSelf.view];
            return;
        }
        [ABTheme successHaptic];
        [ABToast show:[NSString stringWithFormat:@"源已刷新，共 %lu 个应用",
                       (unsigned long)source.apps.count] inView:weakSelf.view];
        [weakSelf reloadData];
    }];
}

- (void)editToken {
    ABFormField *field = [ABFormField fieldWithKey:@"token" title:@"Token"];
    field.placeholder = self.config.tokenSet
        ? [NSString stringWithFormat:@"当前 %@，填新的替换", self.config.tokenHint ?: @""]
        : @"ghp_…";
    field.secure = YES;
    field.footer = @"在 GitHub 设置里生成一个 Personal Access Token（不需要任何权限范围）。"
                    @"留空保存会清除页面里设置的 Token，回退到环境变量或匿名。Token 只存在服务器上，不会回传。";
    ABFormViewController *form = [ABFormViewController new];
    form.formTitle = @"GitHub Token";
    form.fields = @[field];
    __weak typeof(self) weakSelf = self;
    form.onSave = ^BOOL(NSDictionary<NSString *, NSString *> *values) {
        NSString *token = [values[@"token"] stringByTrimmingCharactersInSet:
                           NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [weakSelf saveBody:@{@"token": token}
                     toast:token.length > 0 ? @"Token 已保存" : @"Token 已清除"];
        return YES;
    };
    [self presentForm:form];
}

- (void)openMirrors {
    if (ABStore.shared.demoMode) {
        [ABToast show:@"演示模式下没有镜像列表" inView:self.view];
        return;
    }
    ABMirrorsViewController *mirrors = [ABMirrorsViewController new];
    mirrors.currentProxy = self.config.proxy ?: @"";
    __weak typeof(self) weakSelf = self;
    mirrors.onSelectProxy = ^(NSString *proxy) {
        weakSelf.config.proxy = proxy;
        [weakSelf saveBody:@{@"proxy": proxy} toast:nil];
    };
    [self.navigationController pushViewController:mirrors animated:YES];
}

- (void)testCurrentProxy {
    if (ABStore.shared.demoMode) {
        [ABToast show:@"演示模式下无法测速" inView:self.view];
        return;
    }
    [ABToast show:@"正在测速（真实拉一截 IPA 对比）…" inView:self.view];
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared testProxy:self.config.proxy ?: @""
        completion:^(NSDictionary *json, NSError *error) {
            if (error) {
                [ABToast showError:error inView:weakSelf.view];
                return;
            }
            NSDictionary *direct = [json[@"direct"] isKindOfClass:NSDictionary.class]
                ? json[@"direct"] : @{};
            NSDictionary *proxied = [json[@"proxied"] isKindOfClass:NSDictionary.class]
                ? json[@"proxied"] : nil;
            NSString *verdict = @{
                @"faster": @"镜像更快，建议启用",
                @"slower": @"镜像更慢，建议保持直连",
                @"similar": @"速度差不多",
                @"mirror-failed": @"镜像不可用，已自动回退直连",
                @"mirror-only": @"直连失败，镜像可用",
            }[json[@"verdict"]] ?: @"测速完成";
            NSMutableArray *lines = [NSMutableArray array];
            [lines addObject:[NSString stringWithFormat:@"直连：%@",
                [direct[@"ok"] boolValue]
                    ? [NSString stringWithFormat:@"%ld ms", (long)[direct[@"ms"] integerValue]]
                    : @"失败"]];
            if (proxied) {
                [lines addObject:[NSString stringWithFormat:@"镜像：%@",
                    [proxied[@"ok"] boolValue]
                        ? [NSString stringWithFormat:@"%ld ms", (long)[proxied[@"ms"] integerValue]]
                        : @"失败"]];
            } else {
                [lines addObject:@"当前是直连，没有镜像可测。先到镜像列表里选一个。"];
            }
            UIAlertController *alert = [UIAlertController
                alertControllerWithTitle:verdict
                                 message:[lines componentsJoinedByString:@"\n"]
                          preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"好"
                style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:alert animated:YES completion:nil];
        }];
}

- (void)editLLM {
    ABFormField *base = [ABFormField fieldWithKey:@"baseURL" title:@"接口地址"];
    base.value = self.config.llmBaseURL;
    base.placeholder = @"https://api.deepseek.com";
    base.keyboardType = UIKeyboardTypeURL;
    ABFormField *model = [ABFormField fieldWithKey:@"model" title:@"模型"];
    model.value = self.config.llmModel;
    model.placeholder = @"deepseek-flash";
    ABFormField *apiKey = [ABFormField fieldWithKey:@"apiKey" title:@"API Key"];
    apiKey.secure = YES;
    apiKey.placeholder = self.config.llmAPIKeySet
        ? [NSString stringWithFormat:@"当前 %@，留空不改", self.config.llmAPIKeyHint ?: @""]
        : @"sk-…";
    apiKey.footer = @"API Key 留空表示不修改；填一个空格再保存表示清除。Key 只存在服务器上，不会回传。";

    ABFormViewController *form = [ABFormViewController new];
    form.formTitle = @"翻译模型";
    form.fields = @[base, model, apiKey];
    form.presets = @[
        @{@"title": @"DeepSeek",
          @"values": @{@"baseURL": @"https://api.deepseek.com", @"model": @"deepseek-flash"}},
        @{@"title": @"OpenAI",
          @"values": @{@"baseURL": @"https://api.openai.com/v1", @"model": @"gpt-4o-mini"}},
    ];
    __weak typeof(self) weakSelf = self;
    form.onSave = ^BOOL(NSDictionary<NSString *, NSString *> *values) {
        NSMutableDictionary *llm = [NSMutableDictionary dictionary];
        llm[@"baseURL"] = [values[@"baseURL"] stringByTrimmingCharactersInSet:
                           NSCharacterSet.whitespaceAndNewlineCharacterSet];
        llm[@"model"] = [values[@"model"] stringByTrimmingCharactersInSet:
                         NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *key = values[@"apiKey"];
        // 和服务端约定一致：不传 apiKey = 不改，传空字符串 = 清除。
        // 表单里留空 = 不改；填了内容（含空格）才传，空格会被服务端 trim 成清除。
        if (key.length > 0) {
            llm[@"apiKey"] = [key stringByTrimmingCharactersInSet:
                              NSCharacterSet.whitespaceAndNewlineCharacterSet];
        }
        [weakSelf saveBody:@{@"llm": llm} toast:@"翻译模型已保存"];
        return YES;
    };
    [self presentForm:form];
}

- (void)editSort {
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"源内应用排序"
                         message:@"决定源里应用的排列顺序，SideStore / AltStore 和本客户端看到的都是这个顺序。"
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSArray *option in @[@[@"按名称升序", @"name"], @[@"按添加时间", @"added"]]) {
        NSString *title = [self.config.sort isEqualToString:option[1]]
            ? [NSString stringWithFormat:@"✓ %@", option[0]] : option[0];
        [sheet addAction:[UIAlertAction actionWithTitle:title
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                [weakSelf saveBody:@{@"sort": option[1]} toast:@"排序已更新，源正在重建"];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消"
        style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(
        CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

@end
