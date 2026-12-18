#import "ABAPIClient.h"
#import "ABStore.h"

static NSString *const ABAPIErrorDomain = @"ABAPIError";

@interface ABAPIClient () <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSMutableDictionary *> *downloads;
@end

@implementation ABAPIClient

+ (instancetype)shared {
    static ABAPIClient *client;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ client = [ABAPIClient new]; });
    return client;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.defaultSessionConfiguration;
        config.timeoutIntervalForRequest = 30;
        config.timeoutIntervalForResource = 180;
        config.HTTPAdditionalHeaders = @{@"User-Agent": @"AltBridge-iOS/1.0"};
        _session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];
        _downloads = [NSMutableDictionary dictionary];
    }
    return self;
}

#pragma mark - 请求基础

- (NSError *)errorWithMessage:(NSString *)message code:(NSInteger)code {
    return [NSError errorWithDomain:ABAPIErrorDomain code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

- (NSURL *)URLForPath:(NSString *)path
                query:(NSDictionary<NSString *, NSString *> *)query
               server:(NSString *)serverURLString {
    NSString *base = [serverURLString hasSuffix:@"/"]
        ? [serverURLString substringToIndex:serverURLString.length - 1]
        : serverURLString;
    NSURLComponents *components = [NSURLComponents componentsWithString:
        [base stringByAppendingString:path]];
    if (query.count > 0) {
        NSMutableArray *items = [NSMutableArray array];
        [query enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *value, BOOL *stop) {
            [items addObject:[NSURLQueryItem queryItemWithName:key value:value]];
        }];
        components.queryItems = items;
    }
    return components.URL;
}

- (void)requestMethod:(NSString *)method
                 path:(NSString *)path
                query:(NSDictionary<NSString *, NSString *> *)query
                 body:(NSDictionary *)body
               server:(NSString *)serverURLString
             adminKey:(NSString *)adminKey
              timeout:(NSTimeInterval)timeout
           completion:(ABJSONCompletion)completion {
    if (serverURLString.length == 0) {
        completion(nil, [self errorWithMessage:@"还没有连接服务器" code:-1]);
        return;
    }
    NSURL *url = [self URLForPath:path query:query server:serverURLString];
    if (!url) {
        completion(nil, [self errorWithMessage:@"服务器地址不正确" code:-2]);
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = method;
    request.timeoutInterval = timeout;
    if (adminKey.length > 0) {
        [request setValue:adminKey forHTTPHeaderField:@"X-Admin-Key"];
    }
    if (body) {
        request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    }
    [[[NSURLSession sharedSession] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error) {
                    completion(nil, [self friendlyError:error]);
                    return;
                }
                NSInteger status = [(NSHTTPURLResponse *)response statusCode];
                NSDictionary *json = nil;
                if (data.length > 0) {
                    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                    if ([parsed isKindOfClass:NSDictionary.class]) json = parsed;
                }
                if (status == 403) {
                    completion(nil, [self errorWithMessage:@"管理密钥不正确，请检查后重试" code:403]);
                    return;
                }
                if (status < 200 || status >= 300) {
                    NSString *message = [json[@"error"] isKindOfClass:NSString.class]
                        ? json[@"error"]
                        : [NSString stringWithFormat:@"服务器返回了 %ld", (long)status];
                    completion(nil, [self errorWithMessage:message code:status]);
                    return;
                }
                if (!json) {
                    completion(nil, [self errorWithMessage:@"服务器返回的内容无法识别，确认这是 AltBridge 服务吗？"
                                                      code:-3]);
                    return;
                }
                if ([json[@"error"] isKindOfClass:NSString.class] &&
                    [(NSString *)json[@"error"] length] > 0 && json.count <= 2) {
                    completion(nil, [self errorWithMessage:json[@"error"] code:-4]);
                    return;
                }
                completion(json, nil);
            });
        }] resume];
}

- (NSError *)friendlyError:(NSError *)error {
    NSString *message;
    switch (error.code) {
        case NSURLErrorTimedOut:
            message = @"连接超时。服务器可能正在重建源（拉 GitHub 需要一会儿），稍后再试";
            break;
        case NSURLErrorCannotConnectToHost:
        case NSURLErrorCannotFindHost:
            message = @"连不上服务器。检查地址、端口，以及手机和服务器是否在同一网络";
            break;
        case NSURLErrorNotConnectedToInternet:
            message = @"没有网络连接";
            break;
        case NSURLErrorSecureConnectionFailed:
        case NSURLErrorServerCertificateUntrusted:
            message = @"HTTPS 证书校验失败。局域网自托管通常用 http:// 地址";
            break;
        default:
            message = error.localizedDescription;
            break;
    }
    return [self errorWithMessage:message code:error.code];
}

- (void)requestMethod:(NSString *)method
                 path:(NSString *)path
                query:(NSDictionary<NSString *, NSString *> *)query
                 body:(NSDictionary *)body
           completion:(ABJSONCompletion)completion {
    [self requestMethod:method path:path query:query body:body
                 server:ABStore.shared.serverURLString
               adminKey:ABStore.shared.adminKey
                timeout:30
             completion:completion];
}

#pragma mark - 接口

- (void)testConnectionToServer:(NSString *)serverURLString
                      adminKey:(NSString *)adminKey
                    completion:(void (^)(ABConfig *, NSError *))completion {
    [self requestMethod:@"GET" path:@"/config" query:nil body:nil
                 server:serverURLString adminKey:adminKey timeout:20
             completion:^(NSDictionary *json, NSError *error) {
        if (error) { completion(nil, error); return; }
        completion([ABConfig configWithDictionary:json], nil);
    }];
}

- (void)fetchSourceForceRefresh:(BOOL)force
                     completion:(void (^)(ABSource *, NSError *))completion {
    // 冷启动重建可能要 10~60 秒，给足超时
    [self requestMethod:@"GET" path:force ? @"/refresh" : @"/" query:nil body:nil
                 server:ABStore.shared.serverURLString
               adminKey:ABStore.shared.adminKey
                timeout:120
             completion:^(NSDictionary *json, NSError *error) {
        if (error) { completion(nil, error); return; }
        completion([ABSource sourceWithDictionary:json], nil);
    }];
}

- (void)refreshSourceWithCompletion:(void (^)(ABSource *, NSError *))completion {
    [self fetchSourceForceRefresh:YES completion:completion];
}

- (void)fetchConfigWithCompletion:(void (^)(ABConfig *, NSError *))completion {
    [self requestMethod:@"GET" path:@"/config" query:nil body:nil
             completion:^(NSDictionary *json, NSError *error) {
        if (error) { completion(nil, error); return; }
        completion([ABConfig configWithDictionary:json], nil);
    }];
}

- (void)saveConfig:(NSDictionary *)body
        completion:(void (^)(ABConfig *, NSError *))completion {
    [self requestMethod:@"POST" path:@"/config" query:nil body:body
             completion:^(NSDictionary *json, NSError *error) {
        if (error) { completion(nil, error); return; }
        completion([ABConfig configWithDictionary:json], nil);
    }];
}

- (void)fetchBackupsWithCompletion:(void (^)(NSArray<ABBackupApp *> *, BOOL, NSString *, NSError *))completion {
    [self requestMethod:@"GET" path:@"/backups" query:nil body:nil
             completion:^(NSDictionary *json, NSError *error) {
        if (error) { completion(nil, NO, nil, error); return; }
        NSMutableArray *items = [NSMutableArray array];
        if ([json[@"items"] isKindOfClass:NSArray.class]) {
            for (id item in (NSArray *)json[@"items"]) {
                if ([item isKindOfClass:NSDictionary.class]) {
                    [items addObject:[ABBackupApp appWithDictionary:item]];
                }
            }
        }
        BOOL enabled = [json[@"enabled"] respondsToSelector:@selector(boolValue)]
            ? [json[@"enabled"] boolValue] : NO;
        NSString *root = [json[@"root"] isKindOfClass:NSString.class] ? json[@"root"] : nil;
        completion(items, enabled, root, nil);
    }];
}

- (void)deleteBackupFileForBundle:(NSString *)bundle
                             file:(NSString *)file
                       completion:(void (^)(NSError *))completion {
    [self requestMethod:@"POST" path:@"/backups/delete-file" query:nil
                   body:@{@"bundle": bundle ?: @"", @"file": file ?: @""}
             completion:^(NSDictionary *json, NSError *error) { completion(error); }];
}

- (void)deleteBackupsForBundles:(NSArray<NSString *> *)bundles
                     completion:(void (^)(NSError *))completion {
    [self requestMethod:@"POST" path:@"/backups/delete" query:nil
                   body:@{@"bundles": bundles ?: @[]}
             completion:^(NSDictionary *json, NSError *error) { completion(error); }];
}

- (void)fetchMirrorsForceRefresh:(BOOL)force
                      completion:(void (^)(NSArray<ABMirror *> *, NSString *, BOOL, NSError *))completion {
    [self requestMethod:@"GET" path:@"/mirrors"
                  query:force ? @{@"refresh": @"1"} : nil body:nil
             completion:^(NSDictionary *json, NSError *error) {
        if (error) { completion(nil, nil, NO, error); return; }
        NSMutableArray *mirrors = [NSMutableArray array];
        if ([json[@"mirrors"] isKindOfClass:NSArray.class]) {
            for (id item in (NSArray *)json[@"mirrors"]) {
                if ([item isKindOfClass:NSDictionary.class]) {
                    [mirrors addObject:[ABMirror mirrorWithDictionary:item]];
                }
            }
        }
        NSString *current = [json[@"current"] isKindOfClass:NSString.class] ? json[@"current"] : @"";
        BOOL autoProxy = [json[@"autoProxy"] respondsToSelector:@selector(boolValue)]
            ? [json[@"autoProxy"] boolValue] : NO;
        completion(mirrors, current, autoProxy, nil);
    }];
}

- (void)testProxy:(NSString *)prefix completion:(ABJSONCompletion)completion {
    // 测速要真实拉一截 IPA，给 30 秒
    [self requestMethod:@"GET" path:@"/proxy-test" query:@{@"url": prefix ?: @""} body:nil
                 server:ABStore.shared.serverURLString
               adminKey:ABStore.shared.adminKey
                timeout:40
             completion:completion];
}

#pragma mark - 下载备份 IPA

- (void)downloadBackupFileForBundle:(NSString *)bundle
                               file:(NSString *)file
                           progress:(void (^)(double))progress
                         completion:(void (^)(NSURL *, NSError *))completion {
    NSURL *url = [self URLForPath:@"/backup-file"
                            query:@{@"bundle": bundle ?: @"", @"file": file ?: @""}
                           server:ABStore.shared.serverURLString];
    if (!url) {
        completion(nil, [self errorWithMessage:@"服务器地址不正确" code:-2]);
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.timeoutInterval = 60;
    if (ABStore.shared.adminKey.length > 0) {
        [request setValue:ABStore.shared.adminKey forHTTPHeaderField:@"X-Admin-Key"];
    }
    NSURLSessionDownloadTask *task = [self.session downloadTaskWithRequest:request];
    @synchronized (self.downloads) {
        self.downloads[@(task.taskIdentifier)] = [@{
            @"file": file ?: @"backup.ipa",
            @"progress": progress ?: ^(double fraction) {},
            @"completion": completion,
        } mutableCopy];
    }
    [task resume];
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    NSDictionary *info;
    @synchronized (self.downloads) { info = self.downloads[@(downloadTask.taskIdentifier)]; }
    void (^progress)(double) = info[@"progress"];
    if (progress && totalBytesExpectedToWrite > 0) {
        double fraction = (double)totalBytesWritten / (double)totalBytesExpectedToWrite;
        dispatch_async(dispatch_get_main_queue(), ^{ progress(fraction); });
    }
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    NSDictionary *info;
    @synchronized (self.downloads) {
        info = self.downloads[@(downloadTask.taskIdentifier)];
        [self.downloads removeObjectForKey:@(downloadTask.taskIdentifier)];
    }
    void (^completion)(NSURL *, NSError *) = info[@"completion"];
    if (!completion) return;
    NSInteger status = [(NSHTTPURLResponse *)downloadTask.response statusCode];
    if (status < 200 || status >= 300) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil, [self errorWithMessage:
                status == 403 ? @"管理密钥不正确" : @"备份文件下载失败，请稍后再试"
                                              code:status]);
        });
        return;
    }
    NSString *fileName = info[@"file"] ?: @"backup.ipa";
    NSURL *destination = [NSURL fileURLWithPath:
        [NSTemporaryDirectory() stringByAppendingPathComponent:fileName]];
    [NSFileManager.defaultManager removeItemAtURL:destination error:nil];
    NSError *moveError = nil;
    BOOL ok = [NSFileManager.defaultManager moveItemAtURL:location toURL:destination error:&moveError];
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(ok ? destination : nil, ok ? nil : moveError);
    });
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error {
    if (!error) return;
    NSDictionary *info;
    @synchronized (self.downloads) {
        info = self.downloads[@(task.taskIdentifier)];
        [self.downloads removeObjectForKey:@(task.taskIdentifier)];
    }
    void (^completion)(NSURL *, NSError *) = info[@"completion"];
    if (completion) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil, [self friendlyError:error]);
        });
    }
}

- (void)uploadSourceIconData:(NSData *)data
                  completion:(void (^)(NSError *_Nullable))completion {
    NSURL *url = [self URLForPath:@"icon-upload" query:nil server:ABStore.shared.serverURLString];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 30;
    request.HTTPBody = data;
    [request setValue:@"image/png" forHTTPHeaderField:@"Content-Type"];
    if (ABStore.shared.adminKey.length > 0) {
        [request setValue:ABStore.shared.adminKey forHTTPHeaderField:@"X-Admin-Key"];
    }
    [[[NSURLSession sharedSession] dataTaskWithRequest:request
        completionHandler:^(NSData *respData, NSURLResponse *response, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error) { completion([self friendlyError:error]); return; }
                NSInteger status = [(NSHTTPURLResponse *)response statusCode];
                if (status < 200 || status >= 300) {
                    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:respData ?: NSData.data options:0 error:nil];
                    NSString *msg = [json[@"error"] isKindOfClass:NSString.class] ? json[@"error"]
                        : [NSString stringWithFormat:@"上传失败（%ld）", (long)status];
                    completion([self errorWithMessage:msg code:status]);
                    return;
                }
                completion(nil);
            });
        }] resume];
}

- (void)deleteUploadedSourceIconWithCompletion:(void (^)(NSError *_Nullable))completion {
    [self requestMethod:@"DELETE" path:@"icon-upload" query:nil body:nil
                 server:ABStore.shared.serverURLString
               adminKey:ABStore.shared.adminKey timeout:20
             completion:^(NSDictionary *json, NSError *error) { completion(error); }];
}

@end
