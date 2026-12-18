#import "ABStore.h"
#import <Security/Security.h>

NSNotificationName const ABConnectionDidChangeNotification = @"ABConnectionDidChange";

static NSString *const kServerURLKey = @"ab.serverURL";
static NSString *const kKeychainService = @"app.altbridge.client";
static NSString *const kKeychainAccount = @"admin-key";
static NSString *const kTokenAccount = @"github-token";

@implementation ABStore

+ (instancetype)shared {
    static ABStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ store = [ABStore new]; });
    return store;
}

- (NSString *)serverURLString {
    return [NSUserDefaults.standardUserDefaults stringForKey:kServerURLKey];
}

- (void)setServerURLString:(NSString *)serverURLString {
    if (serverURLString.length > 0) {
        [NSUserDefaults.standardUserDefaults setObject:serverURLString forKey:kServerURLKey];
    } else {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:kServerURLKey];
    }
}

- (NSURL *)serverURL {
    NSString *string = self.serverURLString;
    return string.length > 0 ? [NSURL URLWithString:string] : nil;
}

- (BOOL)isConnected {
    return self.serverURL != nil && self.adminKey.length > 0;
}

- (NSString *)adminKey {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKeychainService,
        (__bridge id)kSecAttrAccount: kKeychainAccount,
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne,
    };
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status != errSecSuccess || !result) return nil;
    NSData *data = (__bridge_transfer NSData *)result;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

- (void)setAdminKey:(NSString *)adminKey {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKeychainService,
        (__bridge id)kSecAttrAccount: kKeychainAccount,
    };
    SecItemDelete((__bridge CFDictionaryRef)query);
    if (adminKey.length == 0) return;
    NSMutableDictionary *item = [query mutableCopy];
    item[(__bridge id)kSecValueData] = [adminKey dataUsingEncoding:NSUTF8StringEncoding];
    item[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    SecItemAdd((__bridge CFDictionaryRef)item, NULL);
}

- (BOOL)localMode {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:@"ab.localMode"] == nil) {
        // 默认本地模式；已连接过服务端的老用户保持服务端模式
        return !self.isConnected;
    }
    return [defaults boolForKey:@"ab.localMode"];
}
- (void)setLocalMode:(BOOL)localMode {
    [NSUserDefaults.standardUserDefaults setBool:localMode forKey:@"ab.localMode"];
    [NSNotificationCenter.defaultCenter postNotificationName:ABConnectionDidChangeNotification object:nil];
}
- (NSArray<NSString *> *)localRepos {
    return [NSUserDefaults.standardUserDefaults arrayForKey:@"ab.localRepos"] ?: @[];
}
- (void)setLocalRepos:(NSArray<NSString *> *)localRepos {
    [NSUserDefaults.standardUserDefaults setObject:localRepos ?: @[] forKey:@"ab.localRepos"];
}
- (NSArray<NSString *> *)localFeeds {
    return [NSUserDefaults.standardUserDefaults arrayForKey:@"ab.localFeeds"] ?: @[];
}
- (void)setLocalFeeds:(NSArray<NSString *> *)localFeeds {
    [NSUserDefaults.standardUserDefaults setObject:localFeeds ?: @[] forKey:@"ab.localFeeds"];
}
- (NSString *)githubToken {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKeychainService,
        (__bridge id)kSecAttrAccount: kTokenAccount,
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne,
    };
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &result) != errSecSuccess || !result) return nil;
    return [[NSString alloc] initWithData:(__bridge_transfer NSData *)result encoding:NSUTF8StringEncoding];
}
- (void)setGithubToken:(NSString *)githubToken {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKeychainService,
        (__bridge id)kSecAttrAccount: kTokenAccount,
    };
    SecItemDelete((__bridge CFDictionaryRef)query);
    if (githubToken.length == 0) return;
    NSMutableDictionary *item = [query mutableCopy];
    item[(__bridge id)kSecValueData] = [githubToken dataUsingEncoding:NSUTF8StringEncoding];
    item[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    SecItemAdd((__bridge CFDictionaryRef)item, NULL);
}

- (void)disconnect {
    self.serverURLString = nil;
    self.adminKey = nil;
    self.demoMode = NO;
    [NSNotificationCenter.defaultCenter postNotificationName:ABConnectionDidChangeNotification object:nil];
}

+ (NSString *)normalizeServerInput:(NSString *)input {
    NSString *value = [input stringByTrimmingCharactersInSet:
                       NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (value.length == 0) return nil;

    if (![value containsString:@"://"]) {
        // 没写协议时猜一个：局域网地址 / 带端口 / .local 用 http，公网域名用 https
        NSString *hostPart = [value componentsSeparatedByString:@"/"].firstObject ?: value;
        BOOL looksLocal = [hostPart containsString:@":"] ||
                          [hostPart hasSuffix:@".local"] ||
                          [hostPart isEqualToString:@"localhost"] ||
                          [self isIPAddress:hostPart];
        value = [(looksLocal ? @"http://" : @"https://") stringByAppendingString:value];
    }
    NSURLComponents *components = [NSURLComponents componentsWithString:value];
    if (!components.host) return nil;
    // 用户可能直接粘了管理页地址，帮他把 /admin 去掉
    NSString *path = components.path ?: @"";
    if ([path hasSuffix:@"/admin"]) path = [path substringToIndex:path.length - 6];
    while ([path hasSuffix:@"/"] && path.length > 1) {
        path = [path substringToIndex:path.length - 1];
    }
    if ([path isEqualToString:@"/"]) path = @"";
    components.path = path;
    components.query = nil;
    components.fragment = nil;
    return components.URL.absoluteString;
}

+ (BOOL)isIPAddress:(NSString *)host {
    NSArray<NSString *> *parts = [host componentsSeparatedByString:@"."];
    if (parts.count != 4) return NO;
    for (NSString *part in parts) {
        if (part.length == 0 || part.length > 3) return NO;
        if ([part rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound) {
            return NO;
        }
    }
    return YES;
}

@end
