#import "ABImageLoader.h"
#import <CommonCrypto/CommonDigest.h>

// 图标缓存策略：内存 NSCache + 磁盘 Caches/ABImageCache（SHA256 文件名）
// - 命中磁盘缓存立刻显示，不闪占位图；7 天内不重复请求
// - 超过 1 天后台静默刷新（stale-while-revalidate），新图回来再回调
// - 同 URL 并发请求合并；图片降采样到 240px，省内存
static const NSTimeInterval kABFreshInterval = 24 * 3600;
static const NSTimeInterval kABMaxAge = 7 * 24 * 3600;

@implementation ABImageLoader

+ (NSCache<NSURL *, UIImage *> *)cache {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.countLimit = 300;
        cache.totalCostLimit = 32 * 1024 * 1024;
    });
    return cache;
}

+ (NSURLSession *)session {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config =
            [NSURLSessionConfiguration defaultSessionConfiguration];
        config.URLCache = [[NSURLCache alloc]
            initWithMemoryCapacity:8 * 1024 * 1024
                      diskCapacity:64 * 1024 * 1024
                          diskPath:@"ABURLCache"];
        config.requestCachePolicy = NSURLRequestUseProtocolCachePolicy;
        session = [NSURLSession sessionWithConfiguration:config];
    });
    return session;
}

+ (NSString *)diskPathForURL:(NSURL *)url {
    static NSString *dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *caches = NSSearchPathForDirectoriesInDomains(
            NSCachesDirectory, NSUserDomainMask, YES).firstObject;
        dir = [caches stringByAppendingPathComponent:@"ABImageCache"];
        [NSFileManager.defaultManager createDirectoryAtPath:dir
                                withIntermediateDirectories:YES
                                                 attributes:nil error:nil];
    });
    NSData *data = [url.absoluteString dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *name = [NSMutableString stringWithCapacity:64];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [name appendFormat:@"%02x", digest[i]];
    }
    return [dir stringByAppendingPathComponent:name];
}

+ (UIImage *)downsampledImageFromData:(NSData *)data {
    UIImage *image = [UIImage imageWithData:data];
    if (!image) return nil;
    CGFloat maxSide = 240;
    CGSize size = image.size;
    if (MAX(size.width, size.height) <= maxSide) return image;
    CGFloat scale = maxSide / MAX(size.width, size.height);
    CGSize target = CGSizeMake(size.width * scale, size.height * scale);
    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:target];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
    }];
}

+ (UIImage *)cachedImageAtURL:(NSURL *)url {
    if (!url) return nil;
    UIImage *mem = [[self cache] objectForKey:url];
    if (mem) return mem;
    NSString *path = [self diskPathForURL:url];
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (data.length == 0) return nil;
    UIImage *image = [self downsampledImageFromData:data];
    if (image) {
        [[self cache] setObject:image forKey:url
                            cost:(NSUInteger)(image.size.width * image.size.height * 4)];
    }
    return image;
}

+ (NSMutableDictionary<NSURL *, NSMutableArray *> *)inflight {
    static NSMutableDictionary *dict;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ dict = [NSMutableDictionary dictionary]; });
    return dict;
}

+ (void)loadImageAtURL:(NSURL *)url completion:(void (^)(UIImage *))completion {
    if (!url) { completion(nil); return; }
    UIImage *cached = [self cachedImageAtURL:url];
    NSString *path = [self diskPathForURL:url];
    NSDictionary *attrs = [NSFileManager.defaultManager
        attributesOfItemAtPath:path error:nil];
    NSTimeInterval age = attrs
        ? -[attrs.fileModificationDate timeIntervalSinceNow] : DBL_MAX;
    if (cached && age < kABFreshInterval) {
        completion(cached);
        return;
    }
    if (cached && age < kABMaxAge) {
        completion(cached); // 先显示旧图，下面后台刷新
    }
    @synchronized (self) {
        NSMutableArray *waiters = [self inflight][url];
        if (waiters) {
            [waiters addObject:[completion copy]];
            return;
        }
        [self inflight][url] = [NSMutableArray arrayWithObject:[completion copy]];
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.timeoutInterval = 20;
    request.cachePolicy = NSURLRequestReloadRevalidatingCacheData;
    [request setValue:@"AltBridge-iOS/1.0" forHTTPHeaderField:@"User-Agent"];
    [[[self session] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            UIImage *image = nil;
            if (data.length > 0) image = [self downsampledImageFromData:data];
            if (image) {
                [[self cache] setObject:image forKey:url
                                    cost:(NSUInteger)(image.size.width * image.size.height * 4)];
                [data writeToFile:path atomically:YES];
            } else if (cached) {
                // 刷新失败保留旧图，只更新时间避免频繁重试
                [NSFileManager.defaultManager setAttributes:
                    @{NSFileModificationDate: NSDate.date}
                    ofItemAtPath:path error:nil];
            }
            NSArray *waiters;
            @synchronized (self) {
                waiters = [self inflight][url];
                [[self inflight] removeObjectForKey:url];
            }
            UIImage *result = image ?: cached;
            dispatch_async(dispatch_get_main_queue(), ^{
                for (void (^cb)(UIImage *) in waiters) cb(result);
            });
        }] resume];
}

+ (UIImage *)placeholderImageForName:(NSString *)name tint:(UIColor *)tint {
    static NSCache<NSString *, UIImage *> *placeholders;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ placeholders = [NSCache new]; });

    NSString *letter = @"?";
    NSString *trimmed = [name stringByTrimmingCharactersInSet:
                         NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length > 0) {
        NSRange range = [trimmed rangeOfComposedCharacterSequenceAtIndex:0];
        letter = [[trimmed substringWithRange:range] uppercaseString];
    }
    NSString *key = [NSString stringWithFormat:@"%@-%@", letter, tint];
    UIImage *cached = [placeholders objectForKey:key];
    if (cached) return cached;

    CGSize size = CGSizeMake(120, 120);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef ctx = context.CGContext;
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        UIColor *lighter = [tint colorWithAlphaComponent:0.75];
        NSArray *colors = @[(__bridge id)lighter.CGColor, (__bridge id)tint.CGColor];
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(ctx, gradient, CGPointZero,
                                    CGPointMake(size.width, size.height), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);

        NSDictionary *attrs = @{
            NSFontAttributeName: [UIFont systemFontOfSize:54 weight:UIFontWeightSemibold],
            NSForegroundColorAttributeName: UIColor.whiteColor,
        };
        CGSize textSize = [letter sizeWithAttributes:attrs];
        [letter drawAtPoint:CGPointMake((size.width - textSize.width) / 2,
                                        (size.height - textSize.height) / 2)
             withAttributes:attrs];
    }];
    [placeholders setObject:image forKey:key];
    return image;
}

@end
