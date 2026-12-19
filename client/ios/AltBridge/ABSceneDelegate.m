#import "ABSceneDelegate.h"
#import "ABBrowseViewController.h"
#import "ABReposViewController.h"
#import "ABBackupsViewController.h"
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

/// 本地模式：商店 / 收录 / 设置；配置了服务端后才出现备份与服务端管理
- (void)rebuildTabs {
    BOOL local = ABStore.shared.localMode;
    // 首次构建时 selectedIndex 是 NSNotFound，直接用会选到最后一个标签
    NSUInteger selected = self.tabs.viewControllers.count > 0
        ? self.tabs.selectedIndex : 0;
    NSMutableArray *controllers = [NSMutableArray array];
    [controllers addObject:[self navWithRoot:[ABBrowseViewController new]
        title:local ? @"商店" : @"源应用"
        symbol:local ? @"bag" : @"rectangle.stack"
        selectedSymbol:local ? @"bag.fill" : @"rectangle.stack.fill"]];
    [controllers addObject:[self navWithRoot:[ABReposViewController new]
        title:@"收录" symbol:@"chevron.left.forwardslash.chevron.right"
        selectedSymbol:@"chevron.left.forwardslash.chevron.right"]];
    if (!local) {
        [controllers addObject:[self navWithRoot:[ABBackupsViewController new]
            title:@"备份" symbol:@"externaldrive" selectedSymbol:@"externaldrive.fill"]];
    }
    [controllers addObject:[self navWithRoot:[ABSettingsViewController new]
        title:local ? @"设置" : @"服务端"
        symbol:local ? @"gearshape" : @"server.rack"
        selectedSymbol:local ? @"gearshape.fill" : @"server.rack"]];
    self.tabs.viewControllers = controllers;
    self.tabs.selectedIndex = MIN(selected, controllers.count - 1);
}

@end
