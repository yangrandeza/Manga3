#import <UIKit/UIKit.h>

@interface ChapterPickerViewController : UITableViewController
- (instancetype)initWithMangaID:(NSString *)mangaID
                     mangaTitle:(NSString *)mangaTitle
                      chapterID:(NSString *)chapterID;
@property (copy, nonatomic) void (^onSelectChapter)(NSDictionary *chapter);
@property (copy, nonatomic) void (^onOpenDetails)(void);
@end
