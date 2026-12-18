#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface ABImageLoader : NSObject
+ (void)loadImageAtURL:(NSURL *)url completion:(void (^)(UIImage *_Nullable image))completion;
+ (UIImage *)placeholderImageForName:(NSString *)name tint:(UIColor *)tint;
@end

NS_ASSUME_NONNULL_END
