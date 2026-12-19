#import "ABSceneDelegate.h"
#import "ABBrowseViewController.h"
#import "ABReposViewController.h"
#import "ABSettingsViewController.h"
#import "ABConnectViewController.h"
#import "ABStore.h"

@interface ABSceneDelegate ()
@property (nonatomic, strong) UITabBarController *tabs;
@end

@implementation ABSceneDelegate

- (UINavigationController *)navWithRoot:(UIViewController *)root
                                  title:(NSString *)title
                                 symbol:(NSString *)symbol
                         selectedSymbol:(NSString *)selectedSymbol {
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:root];
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title
        image:[UIImage systemImageNamed:symbol]
        selectedImage:[UIImage systemImageNamed:selectedSymbol]];
    return nav;
}

- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)connectionOptions {
    UIWindowScene *windowScene = (UIWindowScene *)scene;
    self.window = [[UIWindow alloc] initWithWindowScene:windowScene];

    UITabBarController *tabs = [UITabBarController new];
    self.tabs = tabs;
    [self rebuildTabs];
    [NSNotificationCenter.defaultCenter addObserver:self
        selector:@selector(rebuildTabs)
            name:ABConnectionDidChangeNotification object:nil];
    // iOS 26 液态玻璃：滚动时标签栏自动收缩（老 SDK 编译，用 selector 守卫调用）
    if ([tabs respondsToSelector:NSSelectorFromString(@"setTabBarMinimizeBehavior:")]) {
        NSMethodSignature *sig = [tabs methodSignatureForSelector:
            NSSelectorFromString(@"setTabBarMinimizeBehavior:")];
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        inv.target = tabs;
        inv.selector = NSSelectorFromString(@"setTabBarMinimizeBehavior:");
        NSInteger behavior = 2; // UITabBarMinimizeBehaviorOnScrollDown
        [inv setArgument:&behavior atIndex:2];
        [inv invoke];
    }
    self.window.rootViewController = tabs;
    [self.window makeKeyAndVisible];

}

/// 固定三个标签页：商店 / 源 / 我的。服务端是可选来源，不再切换模式。
- (void)rebuildTabs {
    if (self.tabs.viewControllers.count > 0) return; // 结构固定，连接变化只刷新数据
    self.tabs.viewControllers = @[
        [self navWithRoot:[ABBrowseViewController new]
            title:@"商店" symbol:@"bag" selectedSymbol:@"bag.fill"],
        [self navWithRoot:[ABReposViewController new]
            title:@"源" symbol:@"rectangle.stack"
            selectedSymbol:@"rectangle.stack.fill"],
        [self navWithRoot:[ABSettingsViewController new]
            title:@"我的" symbol:@"person.crop.circle"
            selectedSymbol:@"person.crop.circle.fill"],
    ];
    self.tabs.selectedIndex = 0; // 冷启动默认商店
}

@end
