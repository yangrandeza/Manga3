#import "ImageLoader.h"
#import "APIClient.h"
#import <CommonCrypto/CommonDigest.h>
#import <ImageIO/ImageIO.h>

static UIImage *MDDecodedImage(NSData *data, size_t maxSide) {
    if (data.length < 8) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return nil;
    NSDictionary *options = @{
        (id)kCGImageSourceShouldCache: @NO
    };
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!image) return nil;

    size_t width = CGImageGetWidth(image);
    size_t height = CGImageGetHeight(image);
    if (width < 1 || height < 1) {
        CGImageRelease(image);
        return nil;
    }
    size_t targetWidth = width;
    size_t targetHeight = height;
    if (width > maxSide || height > maxSide) {
        double scale = (double)maxSide / (double)MAX(width, height);
        targetWidth = MAX((size_t)(width * scale), 1);
        targetHeight = MAX((size_t)(height * scale), 1);
    }

    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGBitmapInfo info = kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little;
    CGContextRef context = CGBitmapContextCreate(NULL, targetWidth, targetHeight, 8, targetWidth * 4, space, info);
    CGColorSpaceRelease(space);
    UIImage *result = nil;
    if (context) {
        CGContextSetInterpolationQuality(context, kCGInterpolationMedium);
        CGContextDrawImage(context, CGRectMake(0, 0, targetWidth, targetHeight), image);
        CGImageRef decoded = CGBitmapContextCreateImage(context);
        CGContextRelease(context);
        if (decoded) {
            result = [UIImage imageWithCGImage:decoded scale:1.0 orientation:UIImageOrientationUp];
            CGImageRelease(decoded);
        }
    } else {
        result = [UIImage imageWithCGImage:image scale:1.0 orientation:UIImageOrientationUp];
    }
    CGImageRelease(image);
    return result;
}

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
        _coverCache.countLimit = 80;
        _coverCache.totalCostLimit = 12 * 1024 * 1024;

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
}

- (void)purgePages {
    [self.pageCache removeAllObjects];
}

- (NSURLSessionTask *)loadPath:(NSString *)path
                          page:(BOOL)page
                    completion:(void (^)(UIImage *image))completion {
    if (path.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(nil);
        });
        return nil;
    }
    if (![ [APIClient sharedClient] isRemoteImagePath:path ]) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSString *file = path;
            if ([file hasPrefix:@"file:"]) file = [[NSURL URLWithString:file] path];
            NSData *data = [[NSFileManager defaultManager] fileExistsAtPath:file] ? [NSData dataWithContentsOfFile:file] : nil;
            UIImage *image = nil;
            if (data.length) {
                @autoreleasepool {
                    image = MDDecodedImage(data, 1600);
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(image);
            });
        });
        return nil;
    }
    NSCache *cache = page ? self.pageCache : self.coverCache;
    UIImage *cached = [cache objectForKey:path];
    if (cached) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(cached);
        });
        return nil;
    }
    if (!page) {
        NSString *file = [self coverFileForPath:path];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSData *data = [[NSFileManager defaultManager] fileExistsAtPath:file] ? [NSData dataWithContentsOfFile:file] : nil;
            UIImage *image = nil;
            if (data.length) {
                @autoreleasepool {
                    image = MDDecodedImage(data, 512);
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (image) {
                    [cache setObject:image forKey:path cost:MAX((NSUInteger)(image.size.width * image.size.height * 4), 1)];
                    if (completion) completion(image);
                } else {
                    [self loadRemotePath:path page:NO allowRetry:YES completion:completion];
                }
            });
        });
        return nil;
    }
    return [self loadRemotePath:path page:page allowRetry:YES completion:completion];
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

- (NSURLSessionTask *)loadRemotePath:(NSString *)path
                                page:(BOOL)page
                          allowRetry:(BOOL)allowRetry
                          completion:(void (^)(UIImage *image))completion {
    NSCache *cache = page ? self.pageCache : self.coverCache;
    NSURL *url = [[APIClient sharedClient] URLWithPath:path];
    if (!url) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(nil);
        });
        return nil;
    }
    NSMutableURLRequest *request = [[APIClient sharedClient] authenticatedRequestWithURL:url];
    __weak ImageLoader *weakSelf = self;
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error.code == NSURLErrorCancelled) return;
        ImageLoader *loader = weakSelf;
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        if (status != 200) {
            [[NSURLCache sharedURLCache] removeCachedResponseForRequest:request];
            if (status == 401 && allowRetry && loader) {
                [loader loadRemotePath:path page:page allowRetry:NO completion:completion];
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil);
            });
            return;
        }
        UIImage *image = nil;
        if (!error && data.length) {
            @autoreleasepool {
                image = MDDecodedImage(data, page ? 1600 : 512);
            }
        }
        if (image && !page) [loader storeCoverData:data path:path];
        if (image) {
            NSUInteger cost = (NSUInteger)(image.size.width * image.size.height * 4.0);
            if (cost < 1) cost = 1;
            [cache setObject:image forKey:path cost:cost];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(image);
        });
    }];
    [task resume];
    return task;
}

@end
