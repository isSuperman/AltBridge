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

NS_ASSUME_NONNULL_END
