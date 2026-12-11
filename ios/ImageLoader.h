#import <UIKit/UIKit.h>

// A cover fetch the cell can cancel from prepareForReuse.
// Cancelling ignores the result and aborts the network task.
@interface MDImageTicket : NSObject
- (void)cancel;
@end

@interface ImageLoader : NSObject

+ (instancetype)sharedLoader;

- (NSURLSessionTask *)loadPath:(NSString *)path
                          page:(BOOL)page
                    completion:(void (^)(UIImage *image))completion;

// Cover thumbnails only. maxPixel is the longest side of the decoded bitmap,
// clamped to 320 (the @2x cap for a grid cell). Decode happens off the main queue.
- (MDImageTicket *)loadCoverPath:(NSString *)path
                        maxPixel:(NSInteger)maxPixel
                      completion:(void (^)(UIImage *image))completion;

- (void)purge;
- (void)purgePages;
- (void)purgeCovers;

@end
