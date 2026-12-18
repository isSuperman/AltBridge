#import <Foundation/Foundation.h>
#import "ABModels.h"
NS_ASSUME_NONNULL_BEGIN
/// 本地模式：直连 GitHub Release + 订阅 AltStore 源，本地拼出应用列表（带 1 小时缓存）
@interface ABLocalSource : NSObject
+ (void)fetchForceRefresh:(BOOL)force
               completion:(void (^)(ABSource *_Nullable source, NSError *_Nullable error))completion;
+ (void)invalidateCache;
@end
NS_ASSUME_NONNULL_END
