#import <UIKit/UIKit.h>

@class TagFilterViewController;

@protocol TagFilterDelegate <NSObject>
- (void)tagFilter:(TagFilterViewController *)controller didSelectTagIDs:(NSArray *)tagIDs;
@end

@interface TagFilterViewController : UITableViewController
@property (weak, nonatomic) id<TagFilterDelegate> delegate;
@property (nonatomic) BOOL excluding;
- (instancetype)initWithSelectedIDs:(NSArray *)ids;
@end
