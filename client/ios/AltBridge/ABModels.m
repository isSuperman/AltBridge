#import "ABModels.h"
#import "ABTheme.h"

static NSString *ABString(id value) {
    if ([value isKindOfClass:NSString.class]) return value;
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value stringValue];
    return nil;
}
static long long ABLongLong(id value) {
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value longLongValue];
    if ([value isKindOfClass:NSString.class]) return [(NSString *)value longLongValue];
    return 0;
}
static BOOL ABBool(id value) {
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value boolValue];
    if ([value isKindOfClass:NSString.class]) return [(NSString *)value boolValue];
    return NO;
}
static NSArray<NSString *> *ABStringArray(id value) {
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray *result = [NSMutableArray array];
    for (id item in (NSArray *)value) {
        NSString *string = ABString(item);
        if (string.length > 0) [result addObject:string];
    }
    return result;
}

@implementation ABAppVersion
+ (instancetype)versionWithDictionary:(NSDictionary *)dict {
    ABAppVersion *version = [ABAppVersion new];
    version.version = ABString(dict[@"version"]) ?: @"";
    version.buildVersion = ABString(dict[@"buildVersion"]) ?: @"";
    version.date = [ABTheme parseISODate:ABString(dict[@"date"])];
    version.downloadURL = ABString(dict[@"downloadURL"]);
    version.size = ABLongLong(dict[@"size"]);
    version.sha256 = ABString(dict[@"sha256"]);
    version.minOSVersion = ABString(dict[@"minOSVersion"]);
    version.localizedDescription = ABString(dict[@"localizedDescription"]);
    return version;
}
- (NSString *)displayVersion {
    if (self.buildVersion.length > 0 && ![self.buildVersion isEqualToString:self.version]) {
        return [NSString stringWithFormat:@"%@ (%@)", self.version, self.buildVersion];
    }
    return self.version.length > 0 ? self.version : @"—";
}
@end

@implementation ABSourceApp
+ (instancetype)appWithDictionary:(NSDictionary *)dict {
    ABSourceApp *app = [ABSourceApp new];
    app.name = ABString(dict[@"name"]) ?: @"未命名应用";
    app.bundleIdentifier = ABString(dict[@"bundleIdentifier"]) ?: @"";
    app.developerName = ABString(dict[@"developerName"]);
    app.subtitle = ABString(dict[@"subtitle"]);
    app.localizedDescription = ABString(dict[@"localizedDescription"]);
    app.iconURL = ABString(dict[@"iconURL"]);
    app.tintColor = ABString(dict[@"tintColor"]);
    app.category = ABString(dict[@"category"]);
    app.sourceURL = ABString(dict[@"sourceURL"]);
    NSMutableArray *versions = [NSMutableArray array];
    if ([dict[@"versions"] isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)dict[@"versions"]) {
            if ([item isKindOfClass:NSDictionary.class]) {
                [versions addObject:[ABAppVersion versionWithDictionary:item]];
            }
        }
    }
    // 老格式源没有 versions[]，顶层字段就是最新版
    if (versions.count == 0 && ABString(dict[@"version"])) {
        ABAppVersion *version = [ABAppVersion new];
        version.version = ABString(dict[@"version"]) ?: @"";
        version.buildVersion = ABString(dict[@"buildVersion"]) ?: @"";
        version.date = [ABTheme parseISODate:ABString(dict[@"versionDate"])];
        version.downloadURL = ABString(dict[@"downloadURL"]);
        version.size = ABLongLong(dict[@"size"]);
        version.minOSVersion = ABString(dict[@"minOSVersion"]);
        [versions addObject:version];
    }
    app.versions = versions;
    NSMutableArray *screenshots = [NSMutableArray array];
    id shots = dict[@"screenshotURLs"];
    if ([shots isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)shots) {
            NSString *url = ABString(item);
            if (!url && [item isKindOfClass:NSDictionary.class]) url = ABString(item[@"imageURL"]);
            if (url.length > 0) [screenshots addObject:url];
        }
    }
    app.screenshotURLs = screenshots;
    return app;
}
- (ABAppVersion *)latestVersion {
    return self.versions.firstObject;
}
@end

@implementation ABSource
+ (instancetype)sourceWithDictionary:(NSDictionary *)dict {
    ABSource *source = [ABSource new];
    source.name = ABString(dict[@"name"]) ?: @"My Apps";
    source.subtitle = ABString(dict[@"subtitle"]);
    source.sourceDescription = ABString(dict[@"description"]);
    source.iconURL = ABString(dict[@"iconURL"]);
    source.tintColor = ABString(dict[@"tintColor"]);
    source.generatedAt = [ABTheme parseISODate:ABString(dict[@"generatedAt"])];
    NSMutableArray *apps = [NSMutableArray array];
    if ([dict[@"apps"] isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)dict[@"apps"]) {
            if ([item isKindOfClass:NSDictionary.class]) {
                [apps addObject:[ABSourceApp appWithDictionary:item]];
            }
        }
    }
    source.apps = apps;
    return source;
}
@end

@implementation ABConfig
+ (instancetype)configWithDictionary:(NSDictionary *)dict {
    ABConfig *config = [ABConfig new];
    config.watch = [ABStringArray(dict[@"watch"]) mutableCopy];
    config.exclude = [ABStringArray(dict[@"exclude"]) mutableCopy];
    config.feeds = [ABStringArray(dict[@"feeds"]) mutableCopy];
    config.proxy = ABString(dict[@"proxy"]) ?: @"";
    config.ttl = (NSInteger)ABLongLong(dict[@"ttl"]);
    config.name = ABString(dict[@"name"]) ?: @"My Apps";
    config.icon = ABString(dict[@"icon"]) ?: @"";
    config.iconUploaded = [dict[@"iconUploaded"] boolValue];
    config.prerelease = ABBool(dict[@"prerelease"]);
    config.sort = [ABString(dict[@"sort"]) isEqualToString:@"added"] ? @"added" : @"name";
    config.serverVersion = ABString(dict[@"serverVersion"]);
    config.buildTime = ABString(dict[@"buildTime"]);
    config.backup = ABBool(dict[@"backup"]);
    config.backupAvailable = ABBool(dict[@"backupAvailable"]);
    config.backupRoot = ABString(dict[@"backupRoot"]);
    config.autoProxy = ABBool(dict[@"autoProxy"]);
    config.proxyInSource = ABBool(dict[@"proxyInSource"]);
    config.localize = ABBool(dict[@"localize"]);
    NSDictionary *token = [dict[@"token"] isKindOfClass:NSDictionary.class] ? dict[@"token"] : @{};
    config.tokenSet = ABBool(token[@"set"]);
    config.tokenSource = ABString(token[@"source"]);
    config.tokenHint = ABString(token[@"hint"]);
    NSDictionary *llm = [dict[@"llm"] isKindOfClass:NSDictionary.class] ? dict[@"llm"] : @{};
    config.llmBaseURL = ABString(llm[@"baseURL"]);
    config.llmModel = ABString(llm[@"model"]);
    config.llmAPIKeySet = ABBool(llm[@"apiKeySet"]);
    config.llmAPIKeyHint = ABString(llm[@"apiKeyHint"]);
    config.cacheState = ABString(dict[@"state"]);
    config.cacheGeneratedAt = [ABTheme parseISODate:ABString(dict[@"generatedAt"])];
    return config;
}
@end

@implementation ABBackupFile
+ (instancetype)fileWithDictionary:(NSDictionary *)dict {
    ABBackupFile *file = [ABBackupFile new];
    file.file = ABString(dict[@"file"]) ?: @"";
    file.version = ABString(dict[@"version"]) ?: @"";
    file.buildVersion = ABString(dict[@"buildVersion"]) ?: @"";
    file.size = ABLongLong(dict[@"size"]);
    file.savedAt = [ABTheme parseISODate:ABString(dict[@"savedAt"])];
    file.sha256 = ABString(dict[@"sha256"]);
    return file;
}
@end

@implementation ABBackupApp
+ (instancetype)appWithDictionary:(NSDictionary *)dict {
    ABBackupApp *app = [ABBackupApp new];
    app.bundleIdentifier = ABString(dict[@"bundleIdentifier"]) ?: @"";
    app.name = ABString(dict[@"name"]) ?: app.bundleIdentifier;
    app.sourceURL = ABString(dict[@"sourceURL"]);
    app.size = ABLongLong(dict[@"size"]);
    app.updatedAt = [ABTheme parseISODate:ABString(dict[@"updatedAt"])];
    NSMutableArray *versions = [NSMutableArray array];
    if ([dict[@"versions"] isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)dict[@"versions"]) {
            if ([item isKindOfClass:NSDictionary.class]) {
                [versions addObject:[ABBackupFile fileWithDictionary:item]];
            }
        }
    }
    app.versions = versions;
    return app;
}
@end

@implementation ABMirror
+ (instancetype)mirrorWithDictionary:(NSDictionary *)dict {
    ABMirror *mirror = [ABMirror new];
    mirror.key = ABString(dict[@"key"]) ?: @"";
    mirror.base = ABString(dict[@"base"]) ?: @"";
    mirror.network = ABString(dict[@"network"]);
    mirror.status = ABString(dict[@"status"]);
    mirror.retired = ABBool(dict[@"retired"]);
    NSDictionary *health = [dict[@"health"] isKindOfClass:NSDictionary.class] ? dict[@"health"] : nil;
    mirror.hasHealth = health != nil;
    if (health) {
        mirror.healthOK = ABBool(health[@"ok"]);
        mirror.healthMs = (NSInteger)ABLongLong(health[@"ms"]);
        id checkedAt = health[@"checkedAt"];
        if ([checkedAt isKindOfClass:NSNumber.class]) {
            NSTimeInterval value = [(NSNumber *)checkedAt doubleValue];
            if (value > 1e12) value /= 1000.0; // 毫秒时间戳
            mirror.healthCheckedAt = [NSDate dateWithTimeIntervalSince1970:value];
        } else {
            mirror.healthCheckedAt = [ABTheme parseISODate:ABString(checkedAt)];
        }
    }
    return mirror;
}
- (NSString *)host {
    NSURL *url = [NSURL URLWithString:self.base];
    return url.host ?: (self.key.length > 0 ? self.key : self.base);
}
@end
