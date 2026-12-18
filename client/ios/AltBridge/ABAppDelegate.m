#import "ABAppDelegate.h"
#import "ABTheme.h"

@implementation ABAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    // 全局外观：品牌色 tint，导航栏/标签栏用系统材质（毛玻璃 + 分隔线）
    UIWindow.appearance.tintColor = ABTheme.accentColor;

    // iOS 26+：不覆盖系统外观，导航栏/标签栏自动使用液态玻璃（Liquid Glass）
    if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26) {
        return YES;
    }
    UINavigationBarAppearance *navAppearance = [UINavigationBarAppearance new];
    [navAppearance configureWithDefaultBackground];
    UINavigationBar.appearance.standardAppearance = navAppearance;
    UINavigationBarAppearance *scrollEdge = [UINavigationBarAppearance new];
    [scrollEdge configureWithTransparentBackground];
    UINavigationBar.appearance.scrollEdgeAppearance = scrollEdge;

    UITabBarAppearance *tabAppearance = [UITabBarAppearance new];
    [tabAppearance configureWithDefaultBackground];
    UITabBar.appearance.standardAppearance = tabAppearance;
    UITabBar.appearance.scrollEdgeAppearance = tabAppearance;
    return YES;
}

- (UISceneConfiguration *)application:(UIApplication *)application
    configurationForConnectingSceneSession:(UISceneSession *)connectingSceneSession
                                   options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *config = [[UISceneConfiguration alloc]
        initWithName:@"Default Configuration" sessionRole:connectingSceneSession.role];
    config.delegateClass = NSClassFromString(@"ABSceneDelegate");
    return config;
}

@end
