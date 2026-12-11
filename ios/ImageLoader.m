#import "ImageLoader.h"
#import "APIClient.h"
#import <CommonCrypto/CommonDigest.h>
#import <ImageIO/ImageIO.h>

static const NSInteger MDCoverPixelCap = 320;
static const NSInteger MDPagePixelCap = 1600;
static const NSUInteger MDCoverCacheCount = 60;
static const NSUInteger MDCoverCacheBytes = 14 * 1024 * 1024;

static dispatch_queue_t MDDecodeQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.yangrandeza.manga3.imagedecode", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

static NSUInteger MDImageByteCost(UIImage *image) {
    CGImageRef cg = image.CGImage;
    if (!cg) return 1;
    size_t width = CGImageGetWidth(cg);
    size_t height = CGImageGetHeight(cg);
    if (width < 1 || height < 1) return 1;
    unsigned long long bytes = (unsigned long long)width * (unsigned long long)height * 4ull;
    if (bytes < 1) return 1;
    if (bytes > (unsigned long long)NSUIntegerMax) return NSUIntegerMax;
    return (NSUInteger)bytes;
}

// Downsample with ImageIO so the full-size bitmap is never allocated.
// iOS 9: thumbnail options have been available since iOS 4 / 7.
static UIImage *MDDecodedImage(NSData *data, size_t maxPixel) {
    if (data.length < 8 || maxPixel < 1) return nil;
    @autoreleasepool {
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
        if (!source) return nil;
        NSDictionary *options = @{
            (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
            (id)kCGImageSourceThumbnailMaxPixelSize: @(maxPixel),
            (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
            (id)kCGImageSourceShouldCache: @NO,
            (id)kCGImageSourceShouldCacheImmediately: @NO
        };
        CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
        CFRelease(source);
        if (!thumb) return nil;
        size_t width = CGImageGetWidth(thumb);
        size_t height = CGImageGetHeight(thumb);
        UIImage *result = nil;
        if (width >= 1 && height >= 1) {
            CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
            CGBitmapInfo info = kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little;
            CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space, info);
            CGColorSpaceRelease(space);
            if (context) {
                CGContextSetInterpolationQuality(context, kCGInterpolationMedium);
                CGContextDrawImage(context, CGRectMake(0, 0, width, height), thumb);
                CGImageRef decoded = CGBitmapContextCreateImage(context);
                CGContextRelease(context);
                if (decoded) {
                    result = [UIImage imageWithCGImage:decoded scale:1.0 orientation:UIImageOrientationUp];
                    CGImageRelease(decoded);
                }
            }
        }
        CGImageRelease(thumb);
        return result;
    }
}

@interface MDImageTicket ()
- (BOOL)isCancelled;
- (void)setTask:(NSURLSessionTask *)task;
- (NSURLSessionTask *)task;
@end

@implementation MDImageTicket {
    BOOL _cancelled;
    NSURLSessionTask *_task;
}

- (void)cancel {
    @synchronized(self) {
        _cancelled = YES;
        [_task cancel];
        _task = nil;
    }
}

- (BOOL)isCancelled {
    @synchronized(self) {
        return _cancelled;
    }
}

- (void)setTask:(NSURLSessionTask *)task {
    BOOL cancelled = NO;
    @synchronized(self) {
        _task = task;
        cancelled = _cancelled;
    }
    if (cancelled) [task cancel];
}

- (NSURLSessionTask *)task {
    @synchronized(self) {
        return _task;
    }
}

@end

@interface ImageLoader ()
@property (strong, nonatomic) NSURLSession *session;
@property (strong, nonatomic) NSCache *coverCache;
@property (strong, nonatomic) NSCache *pageCache;
@end

@implementation ImageLoader

+ (instancetype)sharedLoader {
    static ImageLoader *loader;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        loader = [[ImageLoader alloc] init];
    });
    return loader;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration defaultSessionConfiguration];
        configuration.timeoutIntervalForRequest = 60;
        configuration.HTTPMaximumConnectionsPerHost = 3;
        configuration.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        configuration.URLCache = [[NSURLCache alloc] initWithMemoryCapacity:0 diskCapacity:0 diskPath:nil];
        _session = [NSURLSession sessionWithConfiguration:configuration];

        _coverCache = [[NSCache alloc] init];
        _coverCache.countLimit = MDCoverCacheCount;
        _coverCache.totalCostLimit = MDCoverCacheBytes;

        _pageCache = [[NSCache alloc] init];
        _pageCache.countLimit = 3;
        _pageCache.totalCostLimit = 24 * 1024 * 1024;

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(purge)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)purge {
    [self.coverCache removeAllObjects];
    [self.pageCache removeAllObjects];
    [[NSURLCache sharedURLCache] removeAllCachedResponses];
}

- (void)purgePages {
    [self.pageCache removeAllObjects];
}

- (void)purgeCovers {
    [self.coverCache removeAllObjects];
}

- (NSURLSessionTask *)loadPath:(NSString *)path
                          page:(BOOL)page
                    completion:(void (^)(UIImage *image))completion {
    MDImageTicket *ticket = [[MDImageTicket alloc] init];
    NSInteger maxPixel = page ? MDPagePixelCap : MDCoverPixelCap;
    [self beginLoad:path page:page maxPixel:maxPixel ticket:ticket completion:completion];
    return [ticket task];
}

- (MDImageTicket *)loadCoverPath:(NSString *)path
                        maxPixel:(NSInteger)maxPixel
                      completion:(void (^)(UIImage *image))completion {
    if (maxPixel < 1 || maxPixel > MDCoverPixelCap) maxPixel = MDCoverPixelCap;
    MDImageTicket *ticket = [[MDImageTicket alloc] init];
    [self beginLoad:path page:NO maxPixel:maxPixel ticket:ticket completion:completion];
    return ticket;
}

- (void)deliver:(UIImage *)image ticket:(MDImageTicket *)ticket completion:(void (^)(UIImage *image))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([ticket isCancelled]) return;
        if (completion) completion(image);
    });
}

- (void)storeDecoded:(UIImage *)image path:(NSString *)path page:(BOOL)page {
    if (!image || path.length == 0) return;
    NSCache *cache = page ? self.pageCache : self.coverCache;
    [cache setObject:image forKey:path cost:MDImageByteCost(image)];
}

- (void)beginLoad:(NSString *)path
             page:(BOOL)page
         maxPixel:(NSInteger)maxPixel
           ticket:(MDImageTicket *)ticket
       completion:(void (^)(UIImage *image))completion {
    if (path.length == 0) {
        [self deliver:nil ticket:ticket completion:completion];
        return;
    }
    NSCache *cache = page ? self.pageCache : self.coverCache;
    UIImage *cached = [cache objectForKey:path];
    if (cached) {
        [self deliver:cached ticket:ticket completion:completion];
        return;
    }
    if (![ [APIClient sharedClient] isRemoteImagePath:path ]) {
        dispatch_async(MDDecodeQueue(), ^{
            if ([ticket isCancelled]) return;
            NSString *file = path;
            if ([file hasPrefix:@"file:"]) file = [[NSURL URLWithString:file] path];
            NSData *data = [[NSFileManager defaultManager] fileExistsAtPath:file] ? [NSData dataWithContentsOfFile:file] : nil;
            UIImage *image = data.length ? MDDecodedImage(data, (size_t)maxPixel) : nil;
            if ([ticket isCancelled]) return;
            [self storeDecoded:image path:path page:page];
            [self deliver:image ticket:ticket completion:completion];
        });
        return;
    }
    if (!page) {
        NSString *file = [self coverFileForPath:path];
        dispatch_async(MDDecodeQueue(), ^{
            if ([ticket isCancelled]) return;
            NSData *data = [[NSFileManager defaultManager] fileExistsAtPath:file] ? [NSData dataWithContentsOfFile:file] : nil;
            if (data.length) {
                UIImage *image = MDDecodedImage(data, (size_t)maxPixel);
                if ([ticket isCancelled]) return;
                if (image) {
                    [self storeDecoded:image path:path page:NO];
                    [self deliver:image ticket:ticket completion:completion];
                    return;
                }
            }
            if ([ticket isCancelled]) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                if ([ticket isCancelled]) return;
                [self loadRemotePath:path page:NO maxPixel:maxPixel allowRetry:YES ticket:ticket completion:completion];
            });
        });
        return;
    }
    [self loadRemotePath:path page:YES maxPixel:maxPixel allowRetry:YES ticket:ticket completion:completion];
}

- (NSString *)coverDirectory {
    NSString *root = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    NSString *folder = [root stringByAppendingPathComponent:@"Manga3Covers"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
    return folder;
}

- (NSString *)coverFileForPath:(NSString *)path {
    NSData *bytes = [path dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(bytes.bytes, (CC_LONG)bytes.length, digest);
    NSMutableString *name = [NSMutableString string];
    for (NSInteger index = 0; index < CC_SHA256_DIGEST_LENGTH; index++) [name appendFormat:@"%02x", digest[index]];
    return [[self coverDirectory] stringByAppendingPathComponent:[name stringByAppendingString:@".jpg"]];
}

- (void)storeCoverData:(NSData *)data path:(NSString *)path {
    if (data.length < 32 || data.length > 500000 || path.length == 0) return;
    NSString *file = [self coverFileForPath:path];
    [data writeToFile:file atomically:YES];
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[self coverDirectory] error:nil];
    if (files.count <= 80) return;
    NSMutableArray *dated = [NSMutableArray array];
    for (NSString *name in files) {
        NSString *full = [[self coverDirectory] stringByAppendingPathComponent:name];
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:full error:nil];
        [dated addObject:@{@"path": full, @"date": attrs[NSFileModificationDate] ?: [NSDate distantPast]}];
    }
    [dated sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"date"] compare:b[@"date"]];
    }];
    NSUInteger extra = dated.count > 60 ? dated.count - 60 : 0;
    for (NSUInteger index = 0; index < extra; index++) {
        [[NSFileManager defaultManager] removeItemAtPath:dated[index][@"path"] error:nil];
    }
}

- (void)loadRemotePath:(NSString *)path
                  page:(BOOL)page
              maxPixel:(NSInteger)maxPixel
            allowRetry:(BOOL)allowRetry
                ticket:(MDImageTicket *)ticket
            completion:(void (^)(UIImage *image))completion {
    if ([ticket isCancelled]) return;
    NSURL *url = [[APIClient sharedClient] URLWithPath:path];
    if (!url) {
        [self deliver:nil ticket:ticket completion:completion];
        return;
    }
    NSMutableURLRequest *request = [[APIClient sharedClient] authenticatedRequestWithURL:url];
    __weak ImageLoader *weakSelf = self;
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error.code == NSURLErrorCancelled || [ticket isCancelled]) return;
        ImageLoader *loader = weakSelf;
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        if (status != 200) {
            [[NSURLCache sharedURLCache] removeCachedResponseForRequest:request];
            if (status == 401 && allowRetry && loader && ![ticket isCancelled]) {
                [loader loadRemotePath:path page:page maxPixel:maxPixel allowRetry:NO ticket:ticket completion:completion];
                return;
            }
            [loader deliver:nil ticket:ticket completion:completion];
            return;
        }
        dispatch_async(MDDecodeQueue(), ^{
            if ([ticket isCancelled]) return;
            UIImage *image = nil;
            if (!error && data.length) image = MDDecodedImage(data, (size_t)maxPixel);
            if ([ticket isCancelled]) return;
            if (image && !page) [loader storeCoverData:data path:path];
            [loader storeDecoded:image path:path page:page];
            [loader deliver:image ticket:ticket completion:completion];
        });
    }];
    [ticket setTask:task];
    if (![ticket isCancelled]) [task resume];
}

@end
