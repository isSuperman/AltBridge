#import "ABLocalSource.h"
#import "ABStore.h"

static NSString *const kCacheKey = @"ab.localCache3";
static NSString *const kCacheTimeKey = @"ab.localCacheTime";

@implementation ABFeedGroup
@end

@implementation ABLocalSource

+ (void)invalidateCache {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:kCacheKey];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:kCacheTimeKey];
}

+ (void)getJSON:(NSString *)urlString github:(BOOL)github
     completion:(void (^)(id _Nullable json, NSError *_Nullable error))completion {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]];
    [req setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    [req setValue:@"AltBridge-iOS" forHTTPHeaderField:@"User-Agent"];
    if (github && ABStore.shared.githubToken.length > 0) {
        [req setValue:[@"Bearer " stringByAppendingString:ABStore.shared.githubToken]
            forHTTPHeaderField:@"Authorization"];
    }
    [NSURLSession.sharedSession dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSInteger code = [(NSHTTPURLResponse *)response statusCode];
            if (error || code >= 400 || !data) {
                NSString *msg = code == 403 ? @"GitHub 接口限额已用完，稍后再试或在「我的」页填 GitHub Token"
                    : (error.localizedDescription ?: [NSString stringWithFormat:@"请求失败（%ld）", (long)code]);
                completion(nil, [NSError errorWithDomain:@"ABLocalSource" code:code
                    userInfo:@{NSLocalizedDescriptionKey: msg}]);
                return;
            }
            id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            completion(json, json ? nil : [NSError errorWithDomain:@"ABLocalSource" code:-1
                userInfo:@{NSLocalizedDescriptionKey: @"返回数据无法解析"}]);
        }].resume;
}

/// 仓库文件树里找应用图标（appiconset / Icon-1024 等），找不到返回 nil
+ (void)iconForRepo:(NSString *)repo branch:(NSString *)branch
         completion:(void (^)(NSString *_Nullable iconURL))completion {
    NSString *url = [NSString stringWithFormat:
        @"https://api.github.com/repos/%@/git/trees/%@?recursive=1", repo,
        [branch stringByAddingPercentEncodingWithAllowedCharacters:
            NSCharacterSet.URLPathAllowedCharacterSet]];
    [self getJSON:url github:YES completion:^(id json, NSError *error) {
        NSString *best = nil; NSInteger bestScore = -1;
        for (NSDictionary *item in [json[@"tree"] isKindOfClass:NSArray.class] ? json[@"tree"] : @[]) {
            NSString *path = item[@"path"];
            if (![path.lowercaseString hasSuffix:@".png"]) continue;
            NSString *lower = path.lowercaseString;
            NSInteger score = -1;
            if ([lower containsString:@".appiconset/"]) score = 50;
            if ([lower hasSuffix:@"icon-1024.png"] || [lower hasSuffix:@"appicon.png"]) score = 80;
            if ([lower containsString:@"icon-light"]) score += 30;
            if ([lower containsString:@"dark"] || [lower containsString:@"tinted"]) score -= 40;
            if (score > bestScore) { bestScore = score; best = path; }
        }
        if (best && bestScore > 0) {
            completion([NSString stringWithFormat:
                @"https://raw.githubusercontent.com/%@/%@/%@", repo, branch,
                [best stringByAddingPercentEncodingWithAllowedCharacters:
                    NSCharacterSet.URLPathAllowedCharacterSet]]);
        } else completion(nil);
    }];
}

+ (void)appForRepo:(NSString *)repo
        completion:(void (^)(NSDictionary *_Nullable app, NSError *_Nullable error))completion {
    NSString *base = [@"https://api.github.com/repos/" stringByAppendingString:repo];
    [self getJSON:base github:YES completion:^(id info, NSError *error) {
        if (![info isKindOfClass:NSDictionary.class]) { completion(nil, error); return; }
        [self getJSON:[base stringByAppendingString:@"/releases?per_page=20"] github:YES
           completion:^(id releases, NSError *err2) {
            if (![releases isKindOfClass:NSArray.class]) { completion(nil, err2); return; }
            NSMutableArray *versions = [NSMutableArray array];
            for (NSDictionary *rel in releases) {
                if ([rel[@"draft"] boolValue]) continue;
                for (NSDictionary *asset in rel[@"assets"] ?: @[]) {
                    if (![asset[@"name"] hasSuffix:@".ipa"]) continue;
                    NSString *tag = rel[@"tag_name"] ?: @"";
                    NSString *ver = [tag hasPrefix:@"v"] ? [tag substringFromIndex:1] : tag;
                    NSMutableDictionary *v = [@{
                        @"version": ver.length ? ver : asset[@"name"],
                        @"date": rel[@"published_at"] ?: @"",
                        @"downloadURL": asset[@"browser_download_url"] ?: @"",
                        @"size": asset[@"size"] ?: @0,
                        @"localizedDescription": rel[@"body"] ?: @"",
                    } mutableCopy];
                    NSString *digest = asset[@"digest"];
                    if ([digest hasPrefix:@"sha256:"]) v[@"sha256"] = [digest substringFromIndex:7];
                    [versions addObject:v];
                    break; // 每个 Release 取第一个 IPA
                }
                if (versions.count >= 10) break;
            }
            if (versions.count == 0) {
                completion(nil, [NSError errorWithDomain:@"ABLocalSource" code:-2
                    userInfo:@{NSLocalizedDescriptionKey:
                        [NSString stringWithFormat:@"%@ 的 Release 里没有 IPA", repo]}]);
                return;
            }
            NSString *branch = info[@"default_branch"] ?: @"main";
            [self iconForRepo:repo branch:branch completion:^(NSString *iconURL) {
                completion(@{
                    @"name": info[@"name"] ?: repo,
                    @"bundleIdentifier": [NSString stringWithFormat:@"local.%@", repo],
                    @"developerName": [repo componentsSeparatedByString:@"/"].firstObject ?: @"",
                    @"subtitle": info[@"description"] ?: @"",
                    @"localizedDescription": info[@"description"] ?: @"",
                    @"iconURL": iconURL ?: [NSString stringWithFormat:@"https://github.com/%@.png?size=256",
                        [repo componentsSeparatedByString:@"/"].firstObject],
                    @"sourceURL": [@"https://github.com/" stringByAppendingString:repo],
                    @"versions": versions,
                }, nil);
            }];
        }];
    }];
}

+ (NSString *)feedNameForJSON:(id)json feedURL:(NSString *)feed {
    NSString *name = [json isKindOfClass:NSDictionary.class] ? json[@"name"] : nil;
    if ([name isKindOfClass:NSString.class] && name.length > 0) return name;
    return [NSURL URLWithString:feed].host ?: feed;
}

+ (NSArray<ABFeedGroup *> *)groupsFromDicts:(NSArray *)dicts {
    NSMutableArray *groups = [NSMutableArray array];
    for (NSDictionary *dict in [dicts isKindOfClass:NSArray.class] ? dicts : @[]) {
        if (![dict isKindOfClass:NSDictionary.class]) continue;
        ABFeedGroup *group = [ABFeedGroup new];
        group.url = dict[@"url"] ?: @"";
        group.name = dict[@"name"] ?: [self feedNameForJSON:nil feedURL:group.url];
        group.apps = [self appsFromDicts:dict[@"apps"] origin:ABAppOriginThirdParty];
        [groups addObject:group];
    }
    return groups;
}

+ (void)fetchGroupedForceRefresh:(BOOL)force
                      completion:(void (^)(NSArray<ABSourceApp *> *,
                                           NSArray<ABFeedGroup *> *,
                                           NSError *))completion {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSData *cached = [defaults dataForKey:kCacheKey];
    NSDate *cachedAt = [defaults objectForKey:kCacheTimeKey];
    if (!force && cached && cachedAt &&
        [NSDate.date timeIntervalSinceDate:cachedAt] < 3600) {
        NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:cached options:0 error:nil];
        if ([dict isKindOfClass:NSDictionary.class]) {
            completion([self appsFromDicts:dict[@"repoApps"] origin:ABAppOriginSelfBuilt],
                       [self groupsFromDicts:dict[@"feeds"]], nil);
            return;
        }
    }
    NSArray<NSString *> *repos = ABStore.shared.localRepos;
    NSArray<NSString *> *feeds = ABStore.shared.localFeeds;
    if (repos.count == 0 && feeds.count == 0) {
        completion(@[], @[], nil);
        return;
    }
    NSMutableArray *repoApps = [NSMutableArray array];
    // 按订阅顺序占位，单个 feed 拉取失败也保留一组（空应用），标签不消失
    NSMutableArray *feedDicts = [NSMutableArray array];
    for (NSString *feed in feeds) {
        [feedDicts addObject:[@{@"url": feed,
                                @"name": [self feedNameForJSON:nil feedURL:feed],
                                @"apps": @[]} mutableCopy]];
    }
    NSMutableArray *errors = [NSMutableArray array];
    dispatch_group_t group = dispatch_group_create();
    for (NSString *repo in repos) {
        dispatch_group_enter(group);
        [self appForRepo:repo completion:^(NSDictionary *app, NSError *error) {
            @synchronized (repoApps) {
                if (app) [repoApps addObject:app];
                else if (error) [errors addObject:error.localizedDescription];
            }
            dispatch_group_leave(group);
        }];
    }
    [feeds enumerateObjectsUsingBlock:^(NSString *feed, NSUInteger idx, BOOL *stop) {
        dispatch_group_enter(group);
        [self getJSON:feed github:NO completion:^(id json, NSError *error) {
            @synchronized (feedDicts) {
                if ([json isKindOfClass:NSDictionary.class]) {
                    NSMutableArray *apps = [NSMutableArray array];
                    for (NSDictionary *app in json[@"apps"] ?: @[]) {
                        if ([app isKindOfClass:NSDictionary.class]) [apps addObject:app];
                    }
                    feedDicts[idx][@"apps"] = apps;
                    feedDicts[idx][@"name"] = [self feedNameForJSON:json feedURL:feed];
                } else if (error) [errors addObject:error.localizedDescription];
            }
            dispatch_group_leave(group);
        }];
    }];
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSUInteger feedAppCount = 0;
        for (NSDictionary *dict in feedDicts) feedAppCount += [dict[@"apps"] count];
        if (repoApps.count == 0 && feedAppCount == 0 && errors.count > 0) {
            completion(@[], @[], [NSError errorWithDomain:@"ABLocalSource" code:-3
                userInfo:@{NSLocalizedDescriptionKey: errors.firstObject}]);
            return;
        }
        NSDictionary *dict = @{@"repoApps": repoApps, @"feeds": feedDicts};
        NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:0 error:nil];
        if (data) {
            [defaults setObject:data forKey:kCacheKey];
            [defaults setObject:NSDate.date forKey:kCacheTimeKey];
        }
        completion([self appsFromDicts:repoApps origin:ABAppOriginSelfBuilt],
                   [self groupsFromDicts:feedDicts], nil);
    });
}

+ (void)fetchSplitForceRefresh:(BOOL)force
                    completion:(void (^)(NSArray<ABSourceApp *> *,
                                         NSArray<ABSourceApp *> *,
                                         NSError *))completion {
    [self fetchGroupedForceRefresh:force
        completion:^(NSArray<ABSourceApp *> *repoApps,
                     NSArray<ABFeedGroup *> *feedGroups, NSError *error) {
        NSMutableArray *feedApps = [NSMutableArray array];
        for (ABFeedGroup *group in feedGroups) [feedApps addObjectsFromArray:group.apps];
        completion(repoApps, feedApps, error);
    }];
}

+ (NSArray<ABSourceApp *> *)appsFromDicts:(NSArray *)dicts origin:(ABAppOrigin)origin {
    NSMutableArray *apps = [NSMutableArray array];
    for (NSDictionary *dict in [dicts isKindOfClass:NSArray.class] ? dicts : @[]) {
        if (![dict isKindOfClass:NSDictionary.class]) continue;
        ABSourceApp *app = [ABSourceApp appWithDictionary:dict];
        app.origin = origin;
        [apps addObject:app];
    }
    return apps;
}

+ (void)fetchForceRefresh:(BOOL)force
               completion:(void (^)(ABSource *, NSError *))completion {
    [self fetchSplitForceRefresh:force
        completion:^(NSArray<ABSourceApp *> *repoApps,
                     NSArray<ABSourceApp *> *feedApps, NSError *error) {
        if (error) { completion(nil, error); return; }
        ABSource *source = [ABSource new];
        source.name = @"本地商店";
        source.subtitle = @"GitHub Release · 本地收录";
        source.apps = [repoApps arrayByAddingObjectsFromArray:feedApps];
        source.generatedAt = NSDate.date;
        completion(source, nil);
    }];
}

@end
