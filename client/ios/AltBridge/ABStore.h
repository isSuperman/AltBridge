#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 连接信息：服务器地址存 UserDefaults，管理密钥只存钥匙串。
@interface ABStore : NSObject
+ (instancetype)shared;
@property (nonatomic, copy, nullable) NSString *serverURLString;
@property (nonatomic, copy, nullable) NSString *adminKey;
@property (nonatomic, assign) BOOL demoMode;
/// 本地模式：不连服务端，本地收录仓库 + 订阅源，直连 GitHub
@property (nonatomic, assign) BOOL localMode;
@property (nonatomic, copy) NSArray<NSString *> *localRepos;
@property (nonatomic, copy) NSArray<NSString *> *localFeeds;
@property (nonatomic, copy, nullable) NSString *githubToken;
@property (nonatomic, readonly) BOOL isConnected;
- (nullable NSURL *)serverURL;
- (void)disconnect;
/// 把用户随手粘贴的地址归一化：补协议、去掉 /admin 和尾部斜杠。无法识别时返回 nil。
+ (nullable NSString *)normalizeServerInput:(NSString *)input;
@end

/// 连接变化通知（连接 / 断开 / 演示模式切换时发出）
extern NSNotificationName const ABConnectionDidChangeNotification;

NS_ASSUME_NONNULL_END
