#import "ABDemoData.h"

@implementation ABDemoData

+ (NSDictionary *)app:(NSString *)name
               bundle:(NSString *)bundle
            developer:(NSString *)developer
             subtitle:(NSString *)subtitle
                 icon:(NSString *)icon
              version:(NSString *)version
                 size:(long long)size
                 days:(NSInteger)days
          description:(NSString *)description {
    NSDate *date = [NSDate dateWithTimeIntervalSinceNow:-days * 86400];
    NSString *iso = [[NSISO8601DateFormatter new] stringFromDate:date];
    return @{
        @"name": name,
        @"bundleIdentifier": bundle,
        @"developerName": developer,
        @"subtitle": subtitle,
        @"localizedDescription": description,
        @"iconURL": icon,
        @"tintColor": @"1F6FEB",
        @"category": @"Developer",
        @"versions": @[
            @{
                @"version": version,
                @"buildVersion": @"1",
                @"date": iso,
                @"downloadURL": @"https://github.com/isSuperman/AltBridge",
                @"size": @(size),
                @"minOSVersion": @"16.0",
                @"localizedDescription": description,
            },
        ],
    };
}

+ (ABSource *)source {
    NSDictionary *dict = @{
        @"name": @"My Apps",
        @"subtitle": @"GitHub Release → SideStore 应用源",
        @"description": @"演示数据。连接你的 AltBridge 服务器后，这里会显示你自己的应用源。",
        @"iconURL": @"https://avatars.githubusercontent.com/gh",
        @"tintColor": @"1F6FEB",
        @"generatedAt": [[NSISO8601DateFormatter new] stringFromDate:NSDate.date],
        @"apps": @[
            [self app:@"SideStore" bundle:@"com.SideStore.SideStore" developer:@"SideStore"
               subtitle:@"不用电脑，在手机上自签安装应用"
                   icon:@"https://avatars.githubusercontent.com/SideStore"
                version:@"0.6.2" size:28 * 1024 * 1024 days:2
            description:@"SideStore 是 AltStore 的分支，可以完全在 iOS 设备上签名和续签应用，不需要电脑常开。\n\n来源：https://github.com/SideStore/SideStore"],
            [self app:@"AltStore" bundle:@"com.rileytestut.AltStore" developer:@"altstoreio"
               subtitle:@"用 Apple ID 安装任意 IPA"
                   icon:@"https://avatars.githubusercontent.com/altstoreio"
                version:@"2.2.1" size:24 * 1024 * 1024 days:6
            description:@"AltStore 让你用自己的 Apple ID 签名并安装 IPA，免费账号每 7 天需要续签一次。\n\n来源：https://github.com/altstoreio/AltStore"],
            [self app:@"LiveContainer" bundle:@"com.kdt.livecontainer" developer:@"LiveContainer"
               subtitle:@"在容器里运行多个应用，不占签名名额"
                   icon:@"https://avatars.githubusercontent.com/LiveContainer"
                version:@"3.7.0" size:18 * 1024 * 1024 days:1
            description:@"LiveContainer 把其他应用装进自己的沙盒里运行，绕开免费 Apple ID 的 3 个应用上限。\n\n来源：https://github.com/LiveContainer/LiveContainer"],
            [self app:@"StikDebug" bundle:@"com.stik.stikdebug" developer:@"Stephen"
               subtitle:@"在设备上给应用启用 JIT"
                   icon:@"https://avatars.githubusercontent.com/StephenDev0"
                version:@"2.1.0" size:9 * 1024 * 1024 days:4
            description:@"StikDebug 利用 iOS 的调试接口在设备上启用 JIT，让模拟器类应用跑满速度。\n\n来源：https://github.com/StephenDev0/StikDebug"],
        ],
    };
    return [ABSource sourceWithDictionary:dict];
}

+ (ABConfig *)config {
    return [ABConfig configWithDictionary:@{
        @"watch": @[@"SideStore/SideStore", @"altstoreio/AltStore", @"LiveContainer/LiveContainer"],
        @"exclude": @[],
        @"feeds": @[],
        @"proxy": @"",
        @"ttl": @600,
        @"name": @"My Apps",
        @"prerelease": @NO,
        @"backup": @NO,
        @"backupAvailable": @YES,
        @"autoProxy": @NO,
        @"proxyInSource": @NO,
        @"localize": @NO,
        @"token": @{@"set": @NO, @"source": @"none", @"hint": @""},
        @"llm": @{@"baseURL": @"", @"model": @"", @"apiKeySet": @NO, @"apiKeyHint": @""},
        @"state": @"fresh",
    }];
}

+ (NSArray<ABBackupApp *> *)backups {
    return @[];
}

@end
