#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, MDIcon) {
    MDIconSearch = 0,
    MDIconLibrary,
    MDIconSettings,
    MDIconDownload,
    MDIconBook,
    MDIconUpdates,
    MDIconHistory
};

@interface MDIconImage : NSObject
+ (UIImage *)icon:(MDIcon)icon pointSize:(CGFloat)pointSize;
@end
