#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 全局视觉规范：语义色 + 品牌色 + 统一格式化。
/// 所有颜色都走 dynamic provider，深色模式自动适配。
@interface ABTheme : NSObject
+ (UIColor *)accentColor;
+ (UIColor *)accentDeepColor;
+ (CAGradientLayer *)brandGradientLayer;
+ (UIColor *)colorFromHex:(NSString *)hex fallback:(UIColor *)fallback;
+ (NSString *)formatBytes:(long long)bytes;
+ (NSString *)formatDate:(nullable NSDate *)date;
+ (NSString *)formatRelativeDate:(nullable NSDate *)date;
+ (nullable NSDate *)parseISODate:(nullable NSString *)string;
+ (UIImage *)symbol:(NSString *)name pointSize:(CGFloat)size weight:(UIImageSymbolWeight)weight;
+ (void)successHaptic;
+ (void)errorHaptic;
+ (void)selectionHaptic;
/// 原生液态玻璃按钮（iOS 26+），老系统回退 filled/tinted
+ (UIButtonConfiguration *)prominentButtonConfiguration;
+ (UIButtonConfiguration *)glassButtonConfiguration;
@end

/// 品牌渐变背景视图（自动铺满，不用手动设 layer frame）
@interface ABGradientView : UIView
@end

/// 轻提示（底部胶囊），成功/失败都用它，不打断操作。
@interface ABToast : NSObject
+ (void)show:(NSString *)message inView:(UIView *)view;
+ (void)showError:(NSError *)error inView:(UIView *)view;
@end

/// 空状态视图（图标 + 标题 + 说明 + 可选按钮），替代 iOS 17 的 UIContentUnavailableConfiguration。
@interface ABEmptyView : UIView
@property (nonatomic, copy, nullable) void (^actionHandler)(void);
- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                       message:(NSString *)message
                   actionTitle:(nullable NSString *)actionTitle;
@end

/// 圆角图标视图：远程图没到之前显示首字母占位。
@interface ABIconView : UIImageView
- (void)setIconURL:(nullable NSURL *)url name:(NSString *)name tintHex:(nullable NSString *)tintHex;
@end

/// 原生微动画（尊重「减弱动态效果」）
@interface ABMotion : NSObject
+ (BOOL)enabled;
/// 列表行入场：轻微上浮+淡入，按行号错开
+ (void)animateCell:(UITableViewCell *)cell atIndexPath:(NSIndexPath *)indexPath;
/// SF Symbol 原生弹跳动效（iOS 17+）
+ (void)bounceSymbolInImageView:(UIImageView *)imageView;
/// SF Symbol 原生呼吸动效（iOS 17+，空状态用）
+ (void)pulseSymbolInImageView:(UIImageView *)imageView;
@end

@interface UIViewController (ABHelpers)
- (void)ab_showError:(NSError *)error title:(NSString *)title;
- (void)ab_confirmTitle:(NSString *)title
                message:(nullable NSString *)message
            actionTitle:(NSString *)actionTitle
            destructive:(BOOL)destructive
                handler:(void (^)(void))handler;
- (void)ab_copyText:(NSString *)text toast:(NSString *)toast;
@end

NS_ASSUME_NONNULL_END
