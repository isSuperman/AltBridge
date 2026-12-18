#import "ABSceneDelegate.h"
#import "ABBrowseViewController.h"
#import "ABReposViewController.h"
#import "ABBackupsViewController.h"
#import "ABSettingsViewController.h"
#import "ABConnectViewController.h"
#import "ABStore.h"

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
    tabs.viewControllers = @[
        [self navWithRoot:[ABBrowseViewController new]
                    title:@"源应用" symbol:@"rectangle.stack" selectedSymbol:@"rectangle.stack.fill"],
        [self navWithRoot:[ABReposViewController new]
                    title:@"收录" symbol:@"chevron.left.forwardslash.chevron.right"
           selectedSymbol:@"chevron.left.forwardslash.chevron.right"],
        [self navWithRoot:[ABBackupsViewController new]
                    title:@"备份" symbol:@"externaldrive" selectedSymbol:@"externaldrive.fill"],
        [self navWithRoot:[ABSettingsViewController new]
                    title:@"服务端" symbol:@"server.rack" selectedSymbol:@"server.rack"],
    ];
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

    // 首次打开且没连接过：直接把连接页推到面前（可关掉先逛）
    if (!ABStore.shared.isConnected && !ABStore.shared.demoMode && !ABStore.shared.localMode) {
        dispatch_async(dispatch_get_main_queue(), ^{
            ABConnectViewController *connect = [ABConnectViewController new];
            UINavigationController *nav = [[UINavigationController alloc]
                initWithRootViewController:connect];
            [tabs presentViewController:nav animated:YES completion:nil];
        });
    }
}

@end
