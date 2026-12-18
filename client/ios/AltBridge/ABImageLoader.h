#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface ABImageLoader : NSObject
/// 同步取缓存（内存→磁盘），有就立刻返回，避免图标闪占位图；没有返回 nil
+ (nullable UIImage *)cachedImageAtURL:(NSURL *)url;
/// 加载图标：先回缓存（若有），过期则后台刷新并再次回调新图
+ (void)loadImageAtURL:(NSURL *)url completion:(void (^)(UIImage *_Nullable image))completion;
+ (UIImage *)placeholderImageForName:(NSString *)name tint:(UIColor *)tint;
@end

NS_ASSUME_NONNULL_END
