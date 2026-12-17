#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface ABConnectViewController : UIViewController
/// 连接成功或进入演示模式后回调
@property (nonatomic, copy, nullable) void (^onConnected)(void);
@end

NS_ASSUME_NONNULL_END
