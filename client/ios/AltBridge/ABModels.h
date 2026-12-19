#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 源里一个 App 的某个版本（versions[] 元素）
@interface ABAppVersion : NSObject
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *buildVersion;
@property (nonatomic, strong, nullable) NSDate *date;
@property (nonatomic, copy, nullable) NSString *downloadURL;
@property (nonatomic, assign) long long size;
@property (nonatomic, copy, nullable) NSString *sha256;
@property (nonatomic, copy, nullable) NSString *minOSVersion;
@property (nonatomic, copy, nullable) NSString *localizedDescription;
+ (instancetype)versionWithDictionary:(NSDictionary *)dict;
@property (nonatomic, readonly) NSString *displayVersion;
@end

/// 应用来源：自建源（服务端源 + 本地收录仓库）/ 三方源（订阅的 AltStore 源）
typedef NS_ENUM(NSInteger, ABAppOrigin) {
    ABAppOriginUnknown = 0,
    ABAppOriginSelfBuilt,
    ABAppOriginThirdParty,
};

/// 源里的一个 App（apps[] 元素，AltStore 源格式）
@interface ABSourceApp : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy, nullable) NSString *developerName;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *localizedDescription;
@property (nonatomic, copy, nullable) NSString *iconURL;
@property (nonatomic, copy, nullable) NSString *tintColor;
@property (nonatomic, copy, nullable) NSString *category;
@property (nonatomic, copy, nullable) NSString *sourceURL;
@property (nonatomic, strong) NSArray<ABAppVersion *> *versions;
@property (nonatomic, strong) NSArray<NSString *> *screenshotURLs;
@property (nonatomic, assign) ABAppOrigin origin;
+ (instancetype)appWithDictionary:(NSDictionary *)dict;
@property (nonatomic, readonly, nullable) ABAppVersion *latestVersion;
@end

/// 整个应用源（GET / 的返回）
@interface ABSource : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *sourceDescription;
@property (nonatomic, copy, nullable) NSString *iconURL;
@property (nonatomic, copy, nullable) NSString *tintColor;
@property (nonatomic, strong, nullable) NSDate *generatedAt;
@property (nonatomic, strong) NSArray<ABSourceApp *> *apps;
+ (instancetype)sourceWithDictionary:(NSDictionary *)dict;
@end

/// 服务端配置（GET /config 的返回）
@interface ABConfig : NSObject
@property (nonatomic, strong) NSMutableArray<NSString *> *watch;
@property (nonatomic, strong) NSMutableArray<NSString *> *exclude;
@property (nonatomic, strong) NSMutableArray<NSString *> *feeds;
@property (nonatomic, copy) NSString *proxy;
@property (nonatomic, assign) NSInteger ttl;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *icon;   // 源图标地址，空 = 服务端默认图标 /icon.png
@property (nonatomic, assign) BOOL iconUploaded; // 是否有本地上传的源图标
@property (nonatomic, assign) BOOL prerelease;
@property (nonatomic, copy) NSString *sort;
@property (nonatomic, copy, nullable) NSString *serverVersion;
@property (nonatomic, copy, nullable) NSString *buildTime; // name=按名称升序 / added=按添加时间
@property (nonatomic, assign) BOOL backup;
@property (nonatomic, assign) BOOL backupAvailable;
@property (nonatomic, copy, nullable) NSString *backupRoot;
@property (nonatomic, assign) BOOL autoProxy;
@property (nonatomic, assign) BOOL proxyInSource;
@property (nonatomic, assign) BOOL localize;
@property (nonatomic, assign) BOOL tokenSet;
@property (nonatomic, copy, nullable) NSString *tokenSource;   // admin / env / none
@property (nonatomic, copy, nullable) NSString *tokenHint;
@property (nonatomic, copy, nullable) NSString *llmBaseURL;
@property (nonatomic, copy, nullable) NSString *llmModel;
@property (nonatomic, assign) BOOL llmAPIKeySet;
@property (nonatomic, copy, nullable) NSString *llmAPIKeyHint;
@property (nonatomic, copy, nullable) NSString *cacheState;    // fresh / expired / missing
@property (nonatomic, strong, nullable) NSDate *cacheGeneratedAt;
+ (instancetype)configWithDictionary:(NSDictionary *)dict;
@end

/// 一个已备份 App 的某个版本文件
@interface ABBackupFile : NSObject
@property (nonatomic, copy) NSString *file;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *buildVersion;
@property (nonatomic, assign) long long size;
@property (nonatomic, strong, nullable) NSDate *savedAt;
@property (nonatomic, copy, nullable) NSString *sha256;
+ (instancetype)fileWithDictionary:(NSDictionary *)dict;
@end

/// 已备份的 App（GET /backups 的 items[] 元素）
@interface ABBackupApp : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy, nullable) NSString *sourceURL;
@property (nonatomic, assign) long long size;
@property (nonatomic, strong, nullable) NSDate *updatedAt;
@property (nonatomic, strong) NSArray<ABBackupFile *> *versions;
+ (instancetype)appWithDictionary:(NSDictionary *)dict;
@end

/// GitHub 镜像（GET /mirrors 的 mirrors[] 元素）
@interface ABMirror : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *base;
@property (nonatomic, copy, nullable) NSString *network;
@property (nonatomic, copy, nullable) NSString *status;
@property (nonatomic, assign) BOOL retired;
@property (nonatomic, assign) BOOL healthOK;
@property (nonatomic, assign) BOOL hasHealth;
@property (nonatomic, assign) NSInteger healthMs;
@property (nonatomic, strong, nullable) NSDate *healthCheckedAt;
+ (instancetype)mirrorWithDictionary:(NSDictionary *)dict;
@property (nonatomic, readonly) NSString *host;
@end

NS_ASSUME_NONNULL_END
