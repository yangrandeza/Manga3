#import "MDLocale.h"
#import "APIClient.h"
#import "LibraryStore.h"
#import "MDUI.h"

static NSString *const kServerURL = @"MDServerURL";
static NSString *const kPassword = @"MDAppPassword";
static NSString *const kLanguage = @"MDLanguage";
static NSString *const kTags = @"MDSelectedTags";
static NSString *const kExcludedTags = @"MDExcludedTags";

NSString * const MDNeedsCredentialsNotification = @"MDNeedsCredentialsNotification";

@interface APIClient ()
@property (strong, nonatomic) NSURLSession *session;
@end

@implementation APIClient

+ (instancetype)sharedClient {
    static APIClient *client;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        client = [[APIClient alloc] init];
    });
    return client;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration defaultSessionConfiguration];
        configuration.timeoutIntervalForRequest = 40;
        configuration.HTTPMaximumConnectionsPerHost = 4;
        configuration.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        _session = [NSURLSession sessionWithConfiguration:configuration];
    }
    return self;
}

+ (NSString *)normalizeServerInput:(NSString *)raw error:(NSString **)error {
    NSString *text = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([text hasSuffix:@"/"]) {
        text = [text substringToIndex:text.length - 1];
    }
    if (text.length == 0) {
        if (error) *error = MDText(@"error.emptyURL");
        return nil;
    }
    if (![text hasPrefix:@"http://"] && ![text hasPrefix:@"https://"]) {
        text = [@"http://" stringByAppendingString:text];
    }
    NSURL *url = [NSURL URLWithString:text];
    BOOL http = [url.scheme isEqualToString:@"http"] || [url.scheme isEqualToString:@"https"];
    if (!url.host.length || !http) {
        if (error) *error = MDText(@"error.badURLExample");
        return nil;
    }
    return text;
}

- (NSString *)serverURLString {
    return [[NSUserDefaults standardUserDefaults] stringForKey:kServerURL] ?: @"";
}

- (void)setServerURLString:(NSString *)url {
    if (url.length) {
        [[NSUserDefaults standardUserDefaults] setObject:url forKey:kServerURL];
    } else {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:kServerURL];
    }
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (NSString *)password {
    NSString *value = [[NSUserDefaults standardUserDefaults] stringForKey:kPassword];
    if (value.length) return value;
    return [[NSUserDefaults standardUserDefaults] stringForKey:@"MDProxyToken"] ?: @"";
}

- (void)setPassword:(NSString *)password {
    NSString *value = [password stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (value.length) {
        [[NSUserDefaults standardUserDefaults] setObject:value forKey:kPassword];
    } else {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:kPassword];
    }
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"MDProxyToken"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (NSString *)language {
    NSString *value = [[NSUserDefaults standardUserDefaults] stringForKey:kLanguage];
    if ([value isEqualToString:@"en"] || [value isEqualToString:@"es"] || [value isEqualToString:@"pt-br"]) {
        return value;
    }
    return @"pt-br";
}

- (void)setLanguage:(NSString *)language {
    NSString *value = language.length ? language : @"pt-br";
    [[NSUserDefaults standardUserDefaults] setObject:value forKey:kLanguage];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (NSArray *)selectedTagIDs {
    NSArray *tags = [[NSUserDefaults standardUserDefaults] arrayForKey:kTags];
    return [tags isKindOfClass:[NSArray class]] ? tags : @[];
}

- (NSArray *)excludedTagIDs {
    NSArray *tags = [[NSUserDefaults standardUserDefaults] arrayForKey:kExcludedTags];
    return [tags isKindOfClass:[NSArray class]] ? tags : @[];
}

- (void)setExcludedTagIDs:(NSArray *)tagIDs {
    [[NSUserDefaults standardUserDefaults] setObject:tagIDs ?: @[] forKey:kExcludedTags];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)setSelectedTagIDs:(NSArray *)tagIDs {
    NSMutableArray *clean = [NSMutableArray array];
    for (id tag in tagIDs) {
        if ([tag isKindOfClass:[NSString class]] && [tag length]) [clean addObject:tag];
    }
    [[NSUserDefaults standardUserDefaults] setObject:clean forKey:kTags];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (BOOL)hasServer {
    return self.serverURLString.length > 0;
}

- (BOOL)isRemoteImagePath:(NSString *)path {
    if ([path hasPrefix:@"http://"] || [path hasPrefix:@"https://"]) return YES;
    if ([path hasPrefix:@"/v1/"] || [path hasPrefix:@"v1/"]) return YES;
    return NO;
}

- (NSURL *)URLWithPath:(NSString *)path {
    if ([path hasPrefix:@"http://"] || [path hasPrefix:@"https://"]) {
        return [NSURL URLWithString:path];
    }
    NSString *base = self.serverURLString;
    if (!base.length || !path.length) return nil;
    if (![path hasPrefix:@"/"]) path = [@"/" stringByAppendingString:path];
    NSURL *baseURL = [NSURL URLWithString:base];
    if (!baseURL) return nil;
    NSURL *relative = [NSURL URLWithString:path relativeToURL:baseURL];
    return relative.absoluteURL ?: [NSURL URLWithString:[base stringByAppendingString:path]];
}

- (NSMutableURLRequest *)authenticatedRequestWithURL:(NSURL *)url {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.timeoutInterval = 60;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [request setValue:@"image/jpeg,image/*,*/*;q=0.8" forHTTPHeaderField:@"Accept"];
    [self applyPasswordToRequest:request];
    return request;
}

- (NSString *)encode:(NSString *)value {
    NSMutableCharacterSet *set = [[NSCharacterSet alphanumericCharacterSet] mutableCopy];
    [set addCharactersInString:@"-._~"];
    return [value stringByAddingPercentEncodingWithAllowedCharacters:set] ?: @"";
}

- (NSString *)localizedServerError:(NSString *)message status:(NSInteger)status {
    NSDictionary *exact = @{
        @"invalid_password": @"error.unauthorized",
        @"invalid_language": @"error.badLanguage",
        @"invalid_tag": @"error.badTag",
        @"too_many_tags": @"error.tooManyTags",
        @"invalid_sort": @"error.badSort",
        @"invalid_manga": @"error.badManga",
        @"invalid_order": @"error.badOrder",
        @"too_many_titles": @"error.tooManyTitles",
        @"invalid_chapter": @"error.badChapter",
        @"invalid_cover": @"error.badCover",
        @"invalid_page": @"error.badPage",
        @"page_not_found": @"error.pageMissing",
        @"profile_not_found": @"error.profileMissing",
        @"invalid_parameters": @"error.badParams",
        @"error": @"common.error",
        @"mangadex_error": @"error.upstream",
        @"mangadex_contact": @"error.upstreamContact",
        @"mangadex_limited": @"error.upstreamLimited",
        @"mangadex_missing": @"error.upstreamMissing",
        @"mangadex_bad": @"error.upstreamBad",
        @"page_server": @"error.pageServer",
        @"page_server_bad": @"error.pageServerBad",
        @"image_refused": @"error.imageRefused",
        @"image_download": @"error.imageDownload",
        @"image_large": @"error.imageLarge",
        @"image_empty": @"error.imageEmpty",
        @"image_process": @"error.imageProcess",
        @"bad_profile_list": @"error.badProfileList",
        @"bad_profile": @"error.badProfile",
        @"bad_state": @"error.badState",
        @"state_large": @"error.stateLarge",
        @"bad_item": @"error.badItem",
        @"item_large": @"error.itemLarge",
        @"bad_updated": @"error.badUpdated",
        @"bad_list": @"error.badList",
        @"bad_id": @"error.badId",
    };
    if ([message hasPrefix:@"mangadex_status:"]) {
        return [NSString stringWithFormat:MDText(@"error.mangadexStatus"), [message substringFromIndex:@"mangadex_status:".length]];
    }
    NSString *key = message.length ? exact[message] : nil;
    if (key) return MDText(key);
    if (!message.length) {
        if (status == 401) return MDText(@"error.unauthorized");
        if (status == 404) return MDText(@"error.notFound");
        return [NSString stringWithFormat:MDText(@"error.server"), (long)status];
    }
    return message;
}

- (NSError *)error:(NSString *)message status:(NSInteger)status {
    return [NSError errorWithDomain:@"Manga3"
                               code:status
                           userInfo:@{NSLocalizedDescriptionKey: message ?: MDText(@"common.error")}];
}

- (void)finish:(void (^)(id object, NSError *error))completion object:(id)object error:(NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (error.code == 401) {
            [[NSNotificationCenter defaultCenter] postNotificationName:MDNeedsCredentialsNotification object:nil];
        }
        if (completion) completion(object, error);
    });
}

- (void)applyPasswordToRequest:(NSMutableURLRequest *)request {
    NSString *secret = self.password;
    if (!secret.length) return;
    [request setValue:secret forHTTPHeaderField:@"X-App-Password"];
    NSString *raw = [@"leitor:" stringByAppendingString:secret];
    NSString *basic = [[raw dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
    if (basic.length) {
        [request setValue:[@"Basic " stringByAppendingString:basic] forHTTPHeaderField:@"Authorization"];
    }
}

- (void)sendMethod:(NSString *)method path:(NSString *)path body:(NSDictionary *)body completion:(void (^)(id object, NSError *error))completion {
    if (![self hasServer]) {
        [self finish:completion object:nil error:[self error:MDText(@"error.noServer") status:1]];
        return;
    }
    NSURL *url = [self URLWithPath:path];
    if (!url) {
        [self finish:completion object:nil error:[self error:MDText(@"error.badURL") status:1]];
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = method;
    request.timeoutInterval = 40;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [self applyPasswordToRequest:request];
    if (body) {
        NSError *jsonError = nil;
        NSData *data = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonError];
        if (!data) {
            [self finish:completion object:nil error:[self error:MDText(@"error.build") status:1]];
            return;
        }
        request.HTTPBody = data;
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    }
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error) {
            if (error.code == NSURLErrorCancelled) return;
            NSString *message = error.code == NSURLErrorTimedOut ? MDText(@"error.timeout") : MDText(@"error.offline");
            [self finish:completion object:nil error:[self error:message status:error.code]];
            return;
        }
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        id object = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (status >= 200 && status < 300) {
            [self finish:completion object:object error:nil];
            return;
        }
        NSString *message = [object isKindOfClass:[NSDictionary class]] ? MDString(((NSDictionary *)object)[@"error"]) : @"";
        message = [self localizedServerError:message status:status];
        [self finish:completion object:nil error:[self error:message status:status]];
    }];
    [task resume];
}

- (void)getJSON:(NSString *)path completion:(void (^)(id object, NSError *error))completion {
    [self getJSONPath:path completion:completion];
}

- (void)putJSON:(NSDictionary *)body path:(NSString *)path completion:(void (^)(id object, NSError *error))completion {
    [self sendMethod:@"PUT" path:path body:body completion:completion];
}

- (void)deletePath:(NSString *)path completion:(void (^)(id object, NSError *error))completion {
    [self sendMethod:@"DELETE" path:path body:nil completion:completion];
}

- (void)getJSONPath:(NSString *)path completion:(void (^)(id object, NSError *error))completion {
    if (![self hasServer]) {
        [self finish:completion object:nil error:[self error:MDText(@"error.noServer") status:1]];
        return;
    }
    NSURL *url = [self URLWithPath:path];
    if (!url) {
        [self finish:completion object:nil error:[self error:MDText(@"error.badURL") status:1]];
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"GET";
    request.timeoutInterval = 40;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [self applyPasswordToRequest:request];
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error) {
            if (error.code == NSURLErrorCancelled) return;
            NSString *message = MDText(@"error.offline");
            if (error.code == NSURLErrorTimedOut) message = MDText(@"error.timeout");
            [self finish:completion object:nil error:[self error:message status:error.code]];
            return;
        }
        NSInteger status = 0;
        if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
            status = [(NSHTTPURLResponse *)response statusCode];
        }
        id object = nil;
        if (data.length) {
            object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        }
        if (status >= 200 && status < 300) {
            [self finish:completion object:object error:nil];
            return;
        }
        NSString *message = nil;
        if ([object isKindOfClass:[NSDictionary class]]) message = MDString(((NSDictionary *)object)[@"error"]);
        message = [self localizedServerError:message status:status];
        [self finish:completion object:nil error:[self error:message status:status]];
    }];
    [task resume];
}

- (void)checkHealth:(void (^)(BOOL ok, NSString *message))completion {
    [self getJSONPath:@"/health" completion:^(id object, NSError *error) {
        if (error) {
            if (completion) completion(NO, error.localizedDescription);
            return;
        }
        id flag = [object isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)object)[@"ok"] : nil;
        BOOL ok = [flag isKindOfClass:[NSNumber class]] && [flag boolValue];
        if (completion) completion(ok, ok ? MDText(@"server.up") : MDText(@"server.notConfirmed"));
    }];
}

- (void)fetchTags:(void (^)(NSArray *tags, NSError *error))completion {
    NSString *path = [NSString stringWithFormat:@"/v1/tags?lang=%@", [self encode:self.language]];
    [self getJSONPath:path completion:^(id object, NSError *error) {
        if (error) {
            if (completion) completion(nil, error);
            return;
        }
        NSArray *tags = [object isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)object)[@"tags"] : nil;
        if (![tags isKindOfClass:[NSArray class]]) {
            if (completion) completion(nil, [self error:MDText(@"error.badResponse") status:1]);
            return;
        }
        if (completion) completion(tags, nil);
    }];
}

- (NSString *)profileFilterQuery {
    LibraryStore *store = [LibraryStore sharedStore];
    NSDictionary *profile = [store currentProfile];
    BOOL synced = MDBool(profile[@"syncEnabled"]) && !MDBool(profile[@"localOnly"]);
    NSString *profileID = synced ? MDString(profile[@"id"]) : @"";
    NSMutableArray *ratings = [NSMutableArray array];
    for (id code in [store contentRatings]) {
        if (![code isKindOfClass:[NSString class]]) continue;
        if (self.searchRatings && ![self.searchRatings containsObject:code]) continue;
        [ratings addObject:code];
    }
    if (!ratings.count) {
        for (id code in [store contentRatings]) if ([code isKindOfClass:[NSString class]]) [ratings addObject:code];
    }
    if (!ratings.count) [ratings addObject:@"safe"];
    NSString *ratingQuery = [ratings componentsJoinedByString:@","];
    NSMutableArray *blocked = [NSMutableArray array];
    for (id tag in [store excludedContentTags]) {
        if ([tag isKindOfClass:[NSString class]] && [tag length] && ![blocked containsObject:tag]) [blocked addObject:tag];
    }
    for (id tag in self.excludedTagIDs) {
        if ([tag isKindOfClass:[NSString class]] && [tag length] && ![blocked containsObject:tag]) [blocked addObject:tag];
    }
    return [NSString stringWithFormat:@"profile=%@&ratings=%@&excluded=%@",
            [self encode:profileID], [self encode:ratingQuery], [self encode:[blocked componentsJoinedByString:@","]]];
}

- (void)searchQuery:(NSString *)query
             offset:(NSInteger)offset
              limit:(NSInteger)limit
         completion:(void (^)(NSDictionary *result, NSError *error))completion {
    [self searchQuery:query offset:offset limit:limit order:nil completion:completion];
}

- (void)searchQuery:(NSString *)query
             offset:(NSInteger)offset
              limit:(NSInteger)limit
              order:(NSString *)order
         completion:(void (^)(NSDictionary *result, NSError *error))completion {
    NSArray *languages = [[LibraryStore sharedStore] languageList];
    NSString *langs = languages.count ? [languages componentsJoinedByString:@","] : @"pt-br";
    NSString *sort = order.length ? order : (self.searchOrder ?: @"");
    if (offset < 0) offset = 0;
    if (offset >= 10000) {
        if (completion) completion(@{@"total": @0, @"limit": @0, @"offset": @(offset), @"items": @[]}, nil);
        return;
    }
    if (limit < 1) limit = 24;
    if (limit > 40) limit = 40;
    if (offset + limit > 10000) limit = 10000 - offset;
    NSMutableString *path = [NSMutableString stringWithFormat:@"/v1/manga?limit=%ld&offset=%ld&lang=%@&langs=%@&order=%@&%@",
                             (long)limit, (long)offset, [self encode:self.language], [self encode:langs], [self encode:sort], [self profileFilterQuery]];
    if (query.length) {
        [path appendFormat:@"&title=%@", [self encode:query]];
    }
    NSArray *tags = self.selectedTagIDs;
    if (tags.count) {
        [path appendFormat:@"&tags=%@", [self encode:[tags componentsJoinedByString:@","]]];
    }
    if (self.searchStatus.length) [path appendFormat:@"&status=%@", [self encode:self.searchStatus]];
    if (self.searchDemographic.length) [path appendFormat:@"&demographic=%@", [self encode:self.searchDemographic]];
    [self getJSONPath:path completion:^(id object, NSError *error) {
        if (completion) completion([object isKindOfClass:[NSDictionary class]] ? object : nil, error);
    }];
}

- (void)fetchManga:(NSString *)mangaID completion:(void (^)(NSDictionary *manga, NSError *error))completion {
    NSString *path = [NSString stringWithFormat:@"/v1/manga/%@?lang=%@", [self encode:mangaID], [self encode:self.language]];
    [self getJSONPath:path completion:^(id object, NSError *error) {
        if (completion) completion([object isKindOfClass:[NSDictionary class]] ? object : nil, error);
    }];
}

- (void)fetchChaptersForManga:(NSString *)mangaID
                       offset:(NSInteger)offset
                        order:(NSString *)order
                   completion:(void (^)(NSDictionary *result, NSError *error))completion {
    NSString *safeOrder = [order isEqualToString:@"desc"] ? @"desc" : @"asc";
    NSArray *languages = [[LibraryStore sharedStore] languageList];
    NSString *langs = languages.count ? [languages componentsJoinedByString:@","] : self.language;
    if (offset < 0) offset = 0;
    NSInteger limit = 40;
    if (offset >= 10000) {
        if (completion) completion(@{@"total": @0, @"limit": @0, @"offset": @(offset), @"order": safeOrder, @"chapters": @[]}, nil);
        return;
    }
    if (offset + limit > 10000) limit = 10000 - offset;
    NSString *path = [NSString stringWithFormat:@"/v1/manga/%@/chapters?lang=%@&langs=%@&limit=%ld&offset=%ld&order=%@&%@",
                      [self encode:mangaID], [self encode:self.language], [self encode:langs], (long)limit, (long)offset, safeOrder, [self profileFilterQuery]];
    [self getJSONPath:path completion:^(id object, NSError *error) {
        if (completion) completion([object isKindOfClass:[NSDictionary class]] ? object : nil, error);
    }];
}

- (void)fetchPagesForChapter:(NSString *)chapterID completion:(void (^)(NSDictionary *result, NSError *error))completion {
    NSString *quality = [[LibraryStore sharedStore] imageQuality];
    if (!quality.length) quality = @"saver";
    NSString *path = [NSString stringWithFormat:@"/v1/chapter/%@/pages?quality=%@", [self encode:chapterID], [self encode:quality]];
    [self getJSONPath:path completion:^(id object, NSError *error) {
        if (completion) completion([object isKindOfClass:[NSDictionary class]] ? object : nil, error);
    }];
}

@end
