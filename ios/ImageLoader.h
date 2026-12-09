#import <UIKit/UIKit.h>

@interface ImageLoader : NSObject

+ (instancetype)sharedLoader;

- (NSURLSessionTask *)loadPath:(NSString *)path
                          page:(BOOL)page
                    completion:(void (^)(UIImage *image))completion;
- (void)purge;
- (void)purgePages;

@end
