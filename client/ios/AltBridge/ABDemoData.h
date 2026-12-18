#import <Foundation/Foundation.h>
#import "ABModels.h"

NS_ASSUME_NONNULL_BEGIN

/// 还没连接服务器时先逛逛的演示数据，界面和真实数据走同一套渲染。
@interface ABDemoData : NSObject
+ (ABSource *)source;
+ (ABConfig *)config;
+ (NSArray<ABBackupApp *> *)backups;
@end

NS_ASSUME_NONNULL_END
