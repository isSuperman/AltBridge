#import <UIKit/UIKit.h>
#import "ABModels.h"
#import "ABTheme.h"

NS_ASSUME_NONNULL_BEGIN

/// 应用列表行：图标 + 名称 + 副标题 + 版本/大小/日期
@interface ABAppCell : UITableViewCell
@property (nonatomic, copy, nullable) void (^onGet)(void);
- (void)configureWithApp:(ABSourceApp *)app;
/// showOrigin: 全部视图里在 meta 行末尾标「自建 / 三方」
- (void)configureWithApp:(ABSourceApp *)app showOrigin:(BOOL)showOrigin;
@end

/// 仓库行：owner 头像 + owner/repo + 状态徽标
@interface ABRepoCell : UITableViewCell
- (void)configureWithRepo:(NSString *)repo hidden:(BOOL)hidden;
- (void)configureWithRepo:(NSString *)repo hidden:(BOOL)hidden app:(nullable ABSourceApp *)app;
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
/// 归一化镜像前缀（补 https:// 和结尾斜杠），与服务端 normalizePrefix 一致
+ (NSString *)normalizeMirrorPrefix:(nullable NSString *)prefix;
/// 给 GitHub 地址套镜像前缀；非 GitHub 域名或已套过则原样返回（与服务端 proxify 一致）
+ (NSString *)mirrorURL:(NSString *)url prefix:(nullable NSString *)prefix;
/// 弹选择框：直连 / 使用镜像。mirrorURL 为空时镜像项点击提示 mirrorHint
+ (void)presentImportFrom:(UIViewController *)vc
              directTitle:(NSString *)directTitle directURL:(NSString *)directURL
              mirrorTitle:(NSString *)mirrorTitle mirrorURL:(nullable NSString *)mirrorURL
               mirrorHint:(nullable NSString *)mirrorHint
                     name:(nullable NSString *)name sha256:(nullable NSString *)sha256;
@end

/// 下载 IPA 后弹系统分享（可交给 Gnoix 等自签工具打开）
@interface ABIPAShare : NSObject
+ (void)shareFrom:(UIViewController *)vc url:(NSString *)url name:(nullable NSString *)name;
@end

/// 内置推荐源选择（本地模式空状态 / 收录页入口）
@interface ABRecommendedSourcesViewController : UITableViewController
@property (nonatomic, copy, nullable) void (^onSubscribed)(void);
@end

NS_ASSUME_NONNULL_END
