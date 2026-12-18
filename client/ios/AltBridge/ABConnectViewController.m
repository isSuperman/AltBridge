#import "ABConnectViewController.h"
#import "ABTheme.h"
#import "ABStore.h"
#import "ABAPIClient.h"

@interface ABConnectViewController () <UITextFieldDelegate>
@property (nonatomic, strong) UITextField *serverField;
@property (nonatomic, strong) UITextField *keyField;
@property (nonatomic, strong) UIButton *connectButton;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *errorLabel;
@end

@implementation ABConnectViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                      target:self action:@selector(closeTapped)];

    UIScrollView *scrollView = [UIScrollView new];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [self.view addSubview:scrollView];

    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 16;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:stack];

    // 头图卡片
    UIView *hero = [self heroView];
    [stack addArrangedSubview:hero];

    UILabel *title = [UILabel new];
    title.text = @"连接你的 AltBridge";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle1];
    title.adjustsFontForContentSizeCategory = YES;
    [stack addArrangedSubview:title];

    UILabel *subtitle = [UILabel new];
    subtitle.text = @"填上服务器地址和管理密钥，就能在手机上管理你的 AltBridge 源服务端：收录仓库、源配置和 IPA 备份。";
    subtitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.numberOfLines = 0;
    subtitle.adjustsFontForContentSizeCategory = YES;
    [stack addArrangedSubview:subtitle];
    [stack setCustomSpacing:24 afterView:subtitle];

    self.serverField = [self fieldWithPlaceholder:@"http://192.168.1.10:8080"
                                           symbol:@"server.rack" secure:NO];
    self.serverField.keyboardType = UIKeyboardTypeURL;
    self.serverField.textContentType = UITextContentTypeURL;
    self.serverField.text = ABStore.shared.serverURLString;
    [stack addArrangedSubview:[self labeledField:@"服务器地址" field:self.serverField]];

    self.keyField = [self fieldWithPlaceholder:@"管理密钥（ADMIN_KEY）"
                                        symbol:@"key.fill" secure:YES];
    self.keyField.text = ABStore.shared.adminKey;
    [stack addArrangedSubview:[self labeledField:@"管理密钥" field:self.keyField]];

    self.errorLabel = [UILabel new];
    self.errorLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.errorLabel.textColor = UIColor.systemRedColor;
    self.errorLabel.numberOfLines = 0;
    self.errorLabel.hidden = YES;
    [stack addArrangedSubview:self.errorLabel];

    UIButtonConfiguration *connectConfig = [ABTheme prominentButtonConfiguration];
    connectConfig.title = @"连接";
    connectConfig.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    connectConfig.baseBackgroundColor = ABTheme.accentColor;
    connectConfig.contentInsets = NSDirectionalEdgeInsetsMake(14, 20, 14, 20);
    connectConfig.titleTextAttributesTransformer =
        ^NSDictionary *(NSDictionary *attrs) {
            NSMutableDictionary *copy = [attrs mutableCopy];
            copy[NSFontAttributeName] =
                [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
            return copy;
        };
    self.connectButton = [UIButton buttonWithConfiguration:connectConfig primaryAction:nil];
    [self.connectButton addTarget:self action:@selector(connectTapped)
                 forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:self.connectButton];

    self.spinner = [[UIActivityIndicatorView alloc]
        initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.hidesWhenStopped = YES;
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [self.connectButton addSubview:self.spinner];
    [NSLayoutConstraint activateConstraints:@[
        [self.spinner.centerXAnchor constraintEqualToAnchor:self.connectButton.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.connectButton.centerYAnchor],
    ]];

    UIButtonConfiguration *demoConfig = [ABTheme glassButtonConfiguration];
    demoConfig.title = @"先逛逛演示数据";
    demoConfig.baseForegroundColor = ABTheme.accentColor;
    UIButton *demoButton = [UIButton buttonWithConfiguration:demoConfig primaryAction:nil];
    [demoButton addTarget:self action:@selector(demoTapped)
         forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:demoButton];

    UIButtonConfiguration *localConfig = [ABTheme glassButtonConfiguration];
    localConfig.title = @"本地使用（不连服务端）";
    localConfig.baseForegroundColor = ABTheme.accentColor;
    UIButton *localButton = [UIButton buttonWithConfiguration:localConfig primaryAction:nil];
    [localButton addTarget:self action:@selector(localTapped)
         forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:localButton];

    UILabel *help = [UILabel new];
    help.text = @"管理密钥在哪？\n"
                 @"Docker 首次启动时会在日志里打印，并保存在数据目录的 admin.key 文件里；"
                 @"也可以用环境变量 ADMIN_KEY 自己固定一个。\n\n"
                 @"密钥只保存在这台设备的钥匙串里，请求时通过请求头发送，不会出现在地址栏。";
    help.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    help.textColor = UIColor.secondaryLabelColor;
    help.numberOfLines = 0;
    help.adjustsFontForContentSizeCategory = YES;
    [stack addArrangedSubview:help];
    [stack setCustomSpacing:28 afterView:demoButton];

    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor constant:20],
        [stack.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor constant:-32],
        [stack.leadingAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.trailingAnchor constant:-20],
        [hero.heightAnchor constraintEqualToConstant:150],
    ]];
}

- (UIView *)heroView {
    ABGradientView *hero = [ABGradientView new];
    hero.layer.cornerRadius = 24;
    hero.layer.cornerCurve = kCACornerCurveContinuous;
    hero.clipsToBounds = YES;

    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [ABTheme symbol:@"arrow.triangle.branch" pointSize:52 weight:UIImageSymbolWeightMedium]];
    icon.tintColor = UIColor.whiteColor;
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [hero addSubview:icon];

    UILabel *name = [UILabel new];
    name.text = @"AltBridge";
    name.font = [UIFont systemFontOfSize:28 weight:UIFontWeightBold];
    name.textColor = UIColor.whiteColor;
    name.translatesAutoresizingMaskIntoConstraints = NO;
    [hero addSubview:name];

    UILabel *caption = [UILabel new];
    caption.text = @"源服务端管理端 · GitHub Release → AltStore / SideStore 源";
    caption.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    caption.textColor = [UIColor.whiteColor colorWithAlphaComponent:0.85];
    caption.numberOfLines = 0;
    caption.translatesAutoresizingMaskIntoConstraints = NO;
    [hero addSubview:caption];

    [NSLayoutConstraint activateConstraints:@[
        [icon.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:24],
        [icon.centerYAnchor constraintEqualToAnchor:hero.centerYAnchor],
        [name.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:18],
        [name.topAnchor constraintEqualToAnchor:hero.centerYAnchor constant:-30],
        [name.trailingAnchor constraintLessThanOrEqualToAnchor:hero.trailingAnchor constant:-20],
        [caption.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [caption.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:4],
        [caption.trailingAnchor constraintLessThanOrEqualToAnchor:hero.trailingAnchor constant:-20],
    ]];
    return hero;
}

- (UITextField *)fieldWithPlaceholder:(NSString *)placeholder
                               symbol:(NSString *)symbol
                               secure:(BOOL)secure {
    UITextField *field = [UITextField new];
    field.placeholder = placeholder;
    field.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    field.adjustsFontForContentSizeCategory = YES;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.secureTextEntry = secure;
    field.delegate = self;
    field.returnKeyType = secure ? UIReturnKeyGo : UIReturnKeyNext;
    field.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [ABTheme symbol:symbol pointSize:16 weight:UIImageSymbolWeightMedium]];
    icon.tintColor = UIColor.tertiaryLabelColor;
    icon.contentMode = UIViewContentModeCenter;
    icon.frame = CGRectMake(0, 0, 34, 24);
    field.leftView = icon;
    field.leftViewMode = UITextFieldViewModeAlways;

    if (secure) {
        UIButton *eye = [UIButton buttonWithType:UIButtonTypeSystem];
        [eye setImage:[ABTheme symbol:@"eye" pointSize:16 weight:UIImageSymbolWeightMedium]
             forState:UIControlStateNormal];
        eye.tintColor = UIColor.tertiaryLabelColor;
        eye.frame = CGRectMake(0, 0, 40, 24);
        [eye addTarget:self action:@selector(toggleKeyVisibility:)
      forControlEvents:UIControlEventTouchUpInside];
        field.rightView = eye;
        field.rightViewMode = UITextFieldViewModeAlways;
    }
    return field;
}

- (UIView *)labeledField:(NSString *)label field:(UITextField *)field {
    UILabel *titleLabel = [UILabel new];
    titleLabel.text = label;
    titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    titleLabel.textColor = UIColor.secondaryLabelColor;
    titleLabel.adjustsFontForContentSizeCategory = YES;

    UIView *container = [UIView new];
    container.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    container.layer.cornerRadius = 14;
    container.layer.cornerCurve = kCACornerCurveContinuous;
    [container addSubview:field];
    [NSLayoutConstraint activateConstraints:@[
        [field.topAnchor constraintEqualToAnchor:container.topAnchor constant:6],
        [field.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-6],
        [field.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:10],
        [field.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-10],
        [field.heightAnchor constraintGreaterThanOrEqualToConstant:36],
    ]];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, container]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    return stack;
}

- (void)toggleKeyVisibility:(UIButton *)sender {
    self.keyField.secureTextEntry = !self.keyField.secureTextEntry;
    [sender setImage:[ABTheme symbol:self.keyField.secureTextEntry ? @"eye" : @"eye.slash"
                           pointSize:16 weight:UIImageSymbolWeightMedium]
            forState:UIControlStateNormal];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.serverField) {
        [self.keyField becomeFirstResponder];
    } else {
        [self connectTapped];
    }
    return NO;
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)localTapped {
    ABStore.shared.demoMode = NO;
    ABStore.shared.localMode = YES;
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onConnected) self.onConnected();
    }];
}

- (void)demoTapped {
    ABStore.shared.demoMode = YES;
    [NSNotificationCenter.defaultCenter
        postNotificationName:ABConnectionDidChangeNotification object:nil];
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onConnected) self.onConnected();
    }];
}

- (void)connectTapped {
    NSString *normalized = [ABStore normalizeServerInput:self.serverField.text ?: @""];
    NSString *key = [self.keyField.text stringByTrimmingCharactersInSet:
                     NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!normalized) {
        [self showError:@"服务器地址看起来不对，示例：http://192.168.1.10:8080"];
        return;
    }
    if (key.length == 0) {
        [self showError:@"请填写管理密钥"];
        return;
    }
    [self setLoading:YES];
    __weak typeof(self) weakSelf = self;
    [ABAPIClient.shared testConnectionToServer:normalized adminKey:key
        completion:^(ABConfig *config, NSError *error) {
            [weakSelf setLoading:NO];
            if (error) {
                [weakSelf showError:error.localizedDescription];
                [ABTheme errorHaptic];
                return;
            }
            ABStore.shared.serverURLString = normalized;
            ABStore.shared.adminKey = key;
            ABStore.shared.demoMode = NO;
            ABStore.shared.localMode = NO;
            [ABTheme successHaptic];
            [NSNotificationCenter.defaultCenter
                postNotificationName:ABConnectionDidChangeNotification object:nil];
            [weakSelf dismissViewControllerAnimated:YES completion:^{
                if (weakSelf.onConnected) weakSelf.onConnected();
            }];
        }];
}

- (void)setLoading:(BOOL)loading {
    self.connectButton.enabled = !loading;
    self.connectButton.configuration.title = loading ? @"" : @"连接";
    if (loading) [self.spinner startAnimating];
    else [self.spinner stopAnimating];
}

- (void)showError:(NSString *)message {
    self.errorLabel.text = message;
    self.errorLabel.hidden = NO;
}

@end
