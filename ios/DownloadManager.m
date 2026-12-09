#import "MDLocale.h"
#import "DownloadManager.h"
#import "APIClient.h"
#import "LibraryStore.h"
#import "MDUI.h"
#import <SystemConfiguration/SystemConfiguration.h>
#import <netinet/in.h>

static BOOL MDOnWiFi(void) {
    struct sockaddr_in address;
    bzero(&address, sizeof(address));
    address.sin_len = sizeof(address);
    address.sin_family = AF_INET;
    SCNetworkReachabilityRef reachability = SCNetworkReachabilityCreateWithAddress(NULL, (struct sockaddr *)&address);
    if (!reachability) return NO;
    SCNetworkReachabilityFlags flags = 0;
    BOOL ok = SCNetworkReachabilityGetFlags(reachability, &flags);
    CFRelease(reachability);
    BOOL reachable = ok && (flags & kSCNetworkReachabilityFlagsReachable);
    BOOL cellular = (flags & kSCNetworkReachabilityFlagsIsWWAN) != 0;
    return reachable && !cellular;
}

NSString * const MDDownloadProgressNotification = @"MDDownloadProgressNotification";

@interface DownloadManager ()
@property (strong, nonatomic) NSURLSession *session;
@property (strong, nonatomic) NSURLSessionDataTask *task;
@property (nonatomic) NSInteger generation;
@property (nonatomic) BOOL busy;
@property (strong, nonatomic) NSDictionary *progress;
@end

@implementation DownloadManager

+ (instancetype)sharedManager {
    static DownloadManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        manager = [[DownloadManager alloc] init];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration defaultSessionConfiguration];
        configuration.timeoutIntervalForRequest = 60;
        configuration.HTTPMaximumConnectionsPerHost = 1;
        configuration.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        configuration.URLCache = [[NSURLCache alloc] initWithMemoryCapacity:0 diskCapacity:0 diskPath:nil];
        _session = [NSURLSession sessionWithConfiguration:configuration];
    }
    return self;
}

- (void)publish:(NSDictionary *)progress {
    self.progress = progress;
    [[NSNotificationCenter defaultCenter] postNotificationName:MDDownloadProgressNotification object:progress];
}

- (void)enqueueChapters:(NSArray *)chapters mangaID:(NSString *)mangaID mangaTitle:(NSString *)mangaTitle {
    LibraryStore *store = [LibraryStore sharedStore];
    NSString *profileID = [store currentProfileID];
    NSMutableArray *queue = [[store downloadQueue] mutableCopy];
    for (id raw in chapters) {
        if (![raw isKindOfClass:[NSDictionary class]] || !MDBool(raw[@"readable"])) continue;
        NSString *chapterID = MDString(raw[@"id"]);
        if (!chapterID.length) continue;
        BOOL exists = NO;
        for (NSDictionary *job in queue) {
            if ([MDString(job[@"chapterId"]) isEqualToString:chapterID] && [MDString(job[@"profileId"]) isEqualToString:profileID]) exists = YES;
        }
        if (exists) continue;
        if ([store isChapterComplete:chapterID]) continue;
        [queue addObject:@{
            @"profileId": profileID ?: @"",
            @"mangaId": mangaID ?: @"",
            @"mangaTitle": mangaTitle ?: @"",
            @"chapterId": chapterID,
            @"title": MDString(raw[@"chapter"]).length ? [NSString stringWithFormat:MDText(@"history.chapter"), MDString(raw[@"chapter"])] : MDText(@"reader.chapter"),
            @"paths": @[],
            @"nextIndex": @0
        }];
    }
    [store setDownloadQueue:queue];
    [self pump];
}

- (void)resumePending {
    [self pump];
}

- (void)enqueueSavedIfNeeded {
    if (!MDOnWiFi()) return;
    LibraryStore *store = [LibraryStore sharedStore];
    NSInteger limit = [store autoDownloadCount];
    if (limit <= 0) return;
    NSInteger queued = 0;
    for (NSDictionary *manga in [store library]) {
        if (queued >= limit) break;
        NSString *mangaID = MDString(manga[@"id"]);
        if (![[store shelfForManga:mangaID] isEqualToString:@"reading"]) continue;
        NSMutableArray *pending = [NSMutableArray array];
        NSString *cursor = @"";
        while (queued < limit) {
            NSDictionary *next = [store nextChapterAfter:cursor manga:mangaID];
            if (!next) break;
            cursor = MDString(next[@"id"]);
            if ([store isChapterRead:cursor] || [store isChapterComplete:cursor]) continue;
            [pending addObject:next];
            queued++;
        }
        if (pending.count) [self enqueueChapters:pending mangaID:mangaID mangaTitle:MDString(manga[@"title"])];
    }
}

- (void)cancelActive {
    self.generation += 1;
    [self.task cancel];
    self.task = nil;
    self.busy = NO;
    NSMutableArray *queue = [[[LibraryStore sharedStore] downloadQueue] mutableCopy];
    if (queue.count) [queue removeObjectAtIndex:0];
    [[LibraryStore sharedStore] setDownloadQueue:queue];
    self.progress = nil;
    [self publish:nil];
    [self pump];
}

- (void)pump {
    if (self.busy) return;
    NSArray *queue = [[LibraryStore sharedStore] downloadQueue];
    if (queue.count == 0) {
        self.progress = nil;
        [self publish:nil];
        return;
    }
    self.busy = YES;
    NSInteger generation = self.generation;
    [self prepareJob:queue[0] generation:generation];
}

- (void)replaceActiveJob:(NSDictionary *)job {
    NSMutableArray *queue = [[[LibraryStore sharedStore] downloadQueue] mutableCopy];
    if (queue.count == 0) return;
    queue[0] = job;
    [[LibraryStore sharedStore] setDownloadQueue:queue];
}

- (void)pauseQueue:(NSInteger)generation {
    if (generation != self.generation) return;
    self.busy = NO;
    self.task = nil;
    self.progress = nil;
    [self publish:nil];
}

- (void)finishActiveAndContinue:(NSInteger)generation {
    if (generation != self.generation) return;
    NSMutableArray *queue = [[[LibraryStore sharedStore] downloadQueue] mutableCopy];
    if (queue.count) [queue removeObjectAtIndex:0];
    [[LibraryStore sharedStore] setDownloadQueue:queue];
    self.busy = NO;
    self.task = nil;
    [self pump];
}

- (void)prepareJob:(NSDictionary *)job generation:(NSInteger)generation {
    NSArray *paths = [job[@"paths"] isKindOfClass:[NSArray class]] ? job[@"paths"] : @[];
    if (paths.count == 0) {
        [[APIClient sharedClient] fetchPagesForChapter:MDString(job[@"chapterId"]) completion:^(NSDictionary *result, NSError *error) {
            if (generation != self.generation) return;
            NSMutableArray *urls = [NSMutableArray array];
            for (id page in [result[@"pages"] isKindOfClass:[NSArray class]] ? result[@"pages"] : nil) {
                if ([page isKindOfClass:[NSDictionary class]] && MDString(page[@"url"]).length) [urls addObject:MDString(page[@"url"])];
            }
            if (error) {
                [self pauseQueue:generation];
                return;
            }
            if (urls.count == 0) {
                [self finishActiveAndContinue:generation];
                return;
            }
            NSMutableDictionary *updated = [job mutableCopy];
            updated[@"paths"] = urls;
            updated[@"nextIndex"] = @0;
            [self replaceActiveJob:updated];
            [self downloadJob:updated index:0 generation:generation];
        }];
        return;
    }
    [self downloadJob:job index:MDInt(job[@"nextIndex"]) generation:generation];
}

- (void)downloadJob:(NSDictionary *)job index:(NSInteger)index generation:(NSInteger)generation {
    if (generation != self.generation) return;
    NSArray *paths = job[@"paths"];
    NSString *chapterID = MDString(job[@"chapterId"]);
    if (index >= (NSInteger)paths.count) {
        [[LibraryStore sharedStore] finishChapter:chapterID forProfile:MDString(job[@"profileId"])];
        [self finishActiveAndContinue:generation];
        return;
    }
    NSString *destination = [[LibraryStore sharedStore] fileForChapter:chapterID page:index];
    [self publish:@{
        @"title": MDString(job[@"title"]),
        @"done": @(index),
        @"total": @(paths.count),
        @"chapterId": chapterID
    }];
    if ([[NSFileManager defaultManager] fileExistsAtPath:destination]) {
        [self downloadJob:job index:index + 1 generation:generation];
        return;
    }
    NSURL *url = [[APIClient sharedClient] URLWithPath:paths[index]];
    if (!url) {
        [self finishActiveAndContinue:generation];
        return;
    }
    NSMutableURLRequest *request = [[APIClient sharedClient] authenticatedRequestWithURL:url];
    __weak DownloadManager *weakSelf = self;
    self.task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            DownloadManager *manager = weakSelf;
            if (!manager || generation != manager.generation) return;
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
            if (error || status != 200 || data.length < 3 || ![[data subdataWithRange:NSMakeRange(0, 2)] isEqualToData:[NSData dataWithBytes:"\xff\xd8" length:2]]) {
                [manager pauseQueue:generation];
                return;
            }
            [[NSFileManager defaultManager] createDirectoryAtPath:[destination stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
            [data writeToFile:destination atomically:YES];
            [[LibraryStore sharedStore] notePageFileForChapter:chapterID
                                                       mangaID:MDString(job[@"mangaId"])
                                                         title:MDString(job[@"title"])
                                                     pageCount:(NSInteger)paths.count
                                                       profile:MDString(job[@"profileId"])];
            NSMutableDictionary *updated = [job mutableCopy];
            updated[@"nextIndex"] = @(index + 1);
            [manager replaceActiveJob:updated];
            [manager downloadJob:updated index:index + 1 generation:generation];
        });
    }];
    [self.task resume];
}

@end
