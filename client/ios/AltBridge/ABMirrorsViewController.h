#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// GitHub 镜像列表：服务端轮换测速的结果，点一个就切换
@interface ABMirrorsViewController : UITableViewController
/// 当前镜像前缀（空 = 直连），切换后回调新值
@property (nonatomic, copy) NSString *currentProxy;
@property (nonatomic, copy, nullable) void (^onSelectProxy)(NSString *proxy);
@end

NS_ASSUME_NONNULL_END
