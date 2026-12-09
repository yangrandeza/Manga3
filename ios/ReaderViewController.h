#import <UIKit/UIKit.h>

@interface ReaderViewController : UIViewController
- (instancetype)initWithChapterID:(NSString *)chapterID
                            title:(NSString *)title
                          mangaID:(NSString *)mangaID
                       mangaTitle:(NSString *)mangaTitle
                        startPage:(NSInteger)startPage;
@end
