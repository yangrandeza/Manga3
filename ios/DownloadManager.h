#import <Foundation/Foundation.h>

extern NSString * const MDDownloadProgressNotification;

@interface DownloadManager : NSObject

+ (instancetype)sharedManager;
- (void)resumePending;
- (void)enqueueChapters:(NSArray *)chapters mangaID:(NSString *)mangaID mangaTitle:(NSString *)mangaTitle;
- (void)cancelActive;
- (void)enqueueSavedIfNeeded;
- (NSDictionary *)progress;

@end
