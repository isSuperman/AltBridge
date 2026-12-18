#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 一个表单字段
@interface ABFormField : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *placeholder;
@property (nonatomic, copy, nullable) NSString *value;
@property (nonatomic, copy, nullable) NSString *footer;
@property (nonatomic, assign) BOOL secure;
@property (nonatomic, assign) UIKeyboardType keyboardType;
@property (nonatomic, assign) BOOL autocapitalization;
+ (instancetype)fieldWithKey:(NSString *)key title:(NSString *)title;
@end

/// 通用表单页（inset grouped），保存时把字段值交回调用方，由调用方决定怎么提交。
@interface ABFormViewController : UITableViewController
@property (nonatomic, copy) NSString *formTitle;
@property (nonatomic, copy, nullable) NSString *formFooter;
@property (nonatomic, strong) NSArray<ABFormField *> *fields;
/// 预设按钮：@{@"title": @"DeepSeek", @"values": @{key: value, ...}}
@property (nonatomic, strong, nullable) NSArray<NSDictionary *> *presets;
@property (nonatomic, copy, nullable) NSString *saveTitle;
/// 返回 YES 表示已处理并关闭页面；NO 表示留在页面（比如校验失败已弹提示）
@property (nonatomic, copy) BOOL (^onSave)(NSDictionary<NSString *, NSString *> *values);
@end

NS_ASSUME_NONNULL_END
