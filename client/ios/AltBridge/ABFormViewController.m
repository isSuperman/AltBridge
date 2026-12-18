#import "ABFormViewController.h"
#import "ABTheme.h"

@implementation ABFormField
+ (instancetype)fieldWithKey:(NSString *)key title:(NSString *)title {
    ABFormField *field = [ABFormField new];
    field.key = key;
    field.title = title;
    field.keyboardType = UIKeyboardTypeDefault;
    return field;
}
@end

@interface ABFormViewController ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, UITextField *> *textFields;
@end

@implementation ABFormViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.formTitle;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.textFields = [NSMutableDictionary dictionary];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                      target:self action:@selector(cancelTapped)];
    UIBarButtonItem *save = [[UIBarButtonItem alloc]
        initWithTitle:self.saveTitle ?: @"保存" style:UIBarButtonItemStyleDone
               target:self action:@selector(saveTapped)];
    self.navigationItem.rightBarButtonItem = save;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // 第一个空字段自动聚焦，少点一次
    for (ABFormField *field in self.fields) {
        UITextField *textField = self.textFields[field.key];
        if (textField.text.length == 0) {
            [textField becomeFirstResponder];
            break;
        }
    }
}

- (void)cancelTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)saveTapped {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (ABFormField *field in self.fields) {
        values[field.key] = self.textFields[field.key].text ?: @"";
    }
    if (self.onSave && self.onSave(values)) {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.presets.count > 0 ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.presets.count > 0 && section == 0) return 1;
    return self.fields.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (self.presets.count > 0 && section == 0) return nil;
    // 单字段表单把字段说明放页脚；多字段各自在行下说明太挤，统一放页脚
    NSMutableArray *parts = [NSMutableArray array];
    for (ABFormField *field in self.fields) {
        if (field.footer.length > 0) {
            [parts addObject:self.fields.count > 1
                ? [NSString stringWithFormat:@"%@：%@", field.title, field.footer]
                : field.footer];
        }
    }
    if (self.formFooter.length > 0) [parts addObject:self.formFooter];
    return parts.count > 0 ? [parts componentsJoinedByString:@"\n"] : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.presets.count > 0 && indexPath.section == 0) {
        UITableViewCell *cell = [UITableViewCell new];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UIStackView *stack = [UIStackView new];
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.spacing = 10;
        stack.distribution = UIStackViewDistributionFillEqually;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        for (NSDictionary *preset in self.presets) {
            UIButtonConfiguration *config = [UIButtonConfiguration tintedButtonConfiguration];
            config.title = preset[@"title"];
            config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
            UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
            button.tag = [self.presets indexOfObject:preset];
            [button addTarget:self action:@selector(presetTapped:)
             forControlEvents:UIControlEventTouchUpInside];
            [stack addArrangedSubview:button];
        }
        [cell.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],
            [stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10],
            [stack.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
            [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
        ]];
        return cell;
    }

    ABFormField *field = self.fields[indexPath.row];
    UITableViewCell *cell = [UITableViewCell new];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    UILabel *titleLabel = [UILabel new];
    titleLabel.text = field.title;
    titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [titleLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UITextField *textField = [UITextField new];
    textField.placeholder = field.placeholder;
    textField.text = field.value;
    textField.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    textField.adjustsFontForContentSizeCategory = YES;
    textField.textAlignment = NSTextAlignmentRight;
    textField.secureTextEntry = field.secure;
    textField.keyboardType = field.keyboardType;
    textField.autocorrectionType = UITextAutocorrectionTypeNo;
    textField.autocapitalizationType = field.autocapitalization
        ? UITextAutocapitalizationTypeSentences : UITextAutocapitalizationTypeNone;
    textField.returnKeyType = indexPath.row == (NSInteger)self.fields.count - 1
        ? UIReturnKeyDone : UIReturnKeyNext;
    textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    textField.delegate = (id<UITextFieldDelegate>)self;
    textField.tag = indexPath.row;
    textField.translatesAutoresizingMaskIntoConstraints = NO;
    self.textFields[field.key] = textField;

    [cell.contentView addSubview:titleLabel];
    [cell.contentView addSubview:textField];
    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
        [titleLabel.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
        [textField.leadingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor constant:12],
        [textField.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16],
        [textField.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12],
        [textField.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-12],
    ]];
    return cell;
}

- (void)presetTapped:(UIButton *)sender {
    NSDictionary *preset = self.presets[sender.tag];
    NSDictionary *values = preset[@"values"];
    [values enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *value, BOOL *stop) {
        self.textFields[key].text = value;
    }];
    [ABTheme selectionHaptic];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    NSInteger next = textField.tag + 1;
    if (next < (NSInteger)self.fields.count) {
        [self.textFields[self.fields[next].key] becomeFirstResponder];
    } else {
        [self saveTapped];
    }
    return NO;
}

@end
