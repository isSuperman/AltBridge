#import "ABImageLoader.h"

@implementation ABImageLoader

+ (NSCache<NSURL *, UIImage *> *)cache {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.countLimit = 300;
    });
    return cache;
}

+ (void)loadImageAtURL:(NSURL *)url completion:(void (^)(UIImage *))completion {
    UIImage *cached = [[self cache] objectForKey:url];
    if (cached) {
        completion(cached);
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.timeoutInterval = 20;
    [request setValue:@"AltBridge-iOS/1.0" forHTTPHeaderField:@"User-Agent"];
    [[[NSURLSession sharedSession] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            UIImage *image = nil;
            if (data.length > 0) image = [UIImage imageWithData:data];
            if (image) [[self cache] setObject:image forKey:url];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(image); });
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
