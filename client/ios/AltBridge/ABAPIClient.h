#import <Foundation/Foundation.h>
#import "ABModels.h"

NS_ASSUME_NONNULL_BEGIN

typedef void (^ABJSONCompletion)(NSDictionary *_Nullable json, NSError *_Nullable error);

/// AltBridge 服务端接口封装。管理密钥走 X-Admin-Key 头，不进 URL。
@interface ABAPIClient : NSObject
+ (instancetype)shared;

/// 用给定地址+密钥试连（连接页用，不依赖已保存的设置）
- (void)testConnectionToServer:(NSString *)serverURLString
                      adminKey:(NSString *)adminKey
                    completion:(void (^)(ABConfig *_Nullable config, NSError *_Nullable error))completion;

- (void)fetchSourceForceRefresh:(BOOL)force
                     completion:(void (^)(ABSource *_Nullable source, NSError *_Nullable error))completion;
- (void)fetchConfigWithCompletion:(void (^)(ABConfig *_Nullable config, NSError *_Nullable error))completion;
/// POST /config 整体或部分更新，body 只放要改的字段
- (void)saveConfig:(NSDictionary *)body
        completion:(void (^)(ABConfig *_Nullable config, NSError *_Nullable error))completion;
- (void)refreshSourceWithCompletion:(void (^)(ABSource *_Nullable source, NSError *_Nullable error))completion;

- (void)fetchBackupsWithCompletion:(void (^)(NSArray<ABBackupApp *> *_Nullable items,
                                             BOOL enabled,
                                             NSString *_Nullable root,
                                             NSError *_Nullable error))completion;
- (void)deleteBackupFileForBundle:(NSString *)bundle
                             file:(NSString *)file
                       completion:(void (^)(NSError *_Nullable error))completion;
- (void)deleteBackupsForBundles:(NSArray<NSString *> *)bundles
                     completion:(void (^)(NSError *_Nullable error))completion;
/// 下载备份 IPA 到临时目录，完成后给本地文件路径（用于分享/存到「文件」）
- (void)downloadBackupFileForBundle:(NSString *)bundle
                               file:(NSString *)file
                           progress:(void (^)(double fraction))progress
                         completion:(void (^)(NSURL *_Nullable fileURL, NSError *_Nullable error))completion;

- (void)fetchMirrorsForceRefresh:(BOOL)force
                      completion:(void (^)(NSArray<ABMirror *> *_Nullable mirrors,
                                           NSString *_Nullable currentProxy,
                                           BOOL autoProxy,
                                           NSError *_Nullable error))completion;
- (void)testProxy:(NSString *)prefix completion:(ABJSONCompletion)completion;
/// 上传本地图片作为源图标（PNG/JPEG 数据，服务端保存）
- (void)uploadSourceIconData:(NSData *)data
                  completion:(void (^)(NSError *_Nullable error))completion;
- (void)deleteUploadedSourceIconWithCompletion:(void (^)(NSError *_Nullable error))completion;
@end

NS_ASSUME_NONNULL_END
