#import <Foundation/Foundation.h>
#import "ABModels.h"
NS_ASSUME_NONNULL_BEGIN
/// 一个订阅的三方源：名称（源 JSON 的 name，取不到用 host）+ 该源的应用
@interface ABFeedGroup : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, strong) NSArray<ABSourceApp *> *apps;
@end

/// 本地模式：直连 GitHub Release + 订阅 AltStore 源，本地拼出应用列表（带 1 小时缓存）
@interface ABLocalSource : NSObject
+ (void)fetchForceRefresh:(BOOL)force
               completion:(void (^)(ABSource *_Nullable source, NSError *_Nullable error))completion;
/// 分开返回本地仓库应用（自建）与订阅源应用（三方），origin 已标记
+ (void)fetchSplitForceRefresh:(BOOL)force
                    completion:(void (^)(NSArray<ABSourceApp *> *repoApps,
                                         NSArray<ABSourceApp *> *feedApps,
                                         NSError *_Nullable error))completion;
/// 按 feed 分组返回：本地仓库应用（自建）+ 每个订阅源一组（顺序同订阅顺序，origin 已标记）
+ (void)fetchGroupedForceRefresh:(BOOL)force
                      completion:(void (^)(NSArray<ABSourceApp *> *repoApps,
                                           NSArray<ABFeedGroup *> *feedGroups,
                                           NSError *_Nullable error))completion;
+ (void)invalidateCache;
@end
NS_ASSUME_NONNULL_END
