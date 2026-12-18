#import <UIKit/UIKit.h>
#import "ABModels.h"
#import "ABTheme.h"

NS_ASSUME_NONNULL_BEGIN

/// 应用列表行：图标 + 名称 + 副标题 + 版本/大小/日期
@interface ABAppCell : UITableViewCell
- (void)configureWithApp:(ABSourceApp *)app;
@end

/// 仓库行：owner 头像 + owner/repo + 状态徽标
@interface ABRepoCell : UITableViewCell
- (void)configureWithRepo:(NSString *)repo hidden:(BOOL)hidden;
@end

/// 带 SF Symbol 彩色底的设置行内容配置
@interface ABCells : NSObject
+ (UIListContentConfiguration *)contentWithTitle:(NSString *)title
                                       subtitle:(nullable NSString *)subtitle
                                         symbol:(NSString *)symbol
                                          color:(UIColor *)color;
+ (UITableViewCell *)valueCellWithTitle:(NSString *)title
                                  value:(nullable NSString *)value
                                 symbol:(NSString *)symbol
                                  color:(UIColor *)color
                             disclosure:(BOOL)disclosure;
@end

/// LCSign 一键导入（loadcontroller://import）
@interface ABLCSign : NSObject
/// url: IPA 直链；name: 保存文件名；sha256: 64 位 hex（可空，空则不带校验参数）
/// 返回 NO 表示没检测到 LCSign（调用方提示用户）
+ (BOOL)importURL:(NSString *)url name:(nullable NSString *)name sha256:(nullable NSString *)sha256;
@end

NS_ASSUME_NONNULL_END
