#import <UIKit/UIKit.h>

@class FilterSheetViewController;
@protocol FilterSheetDelegate <NSObject>
- (void)filterSheetDidChange:(FilterSheetViewController *)sheet;
@end

@interface FilterSheetViewController : UITableViewController
@property (weak, nonatomic) id<FilterSheetDelegate> delegate;
@end
