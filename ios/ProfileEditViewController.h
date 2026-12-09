#import <UIKit/UIKit.h>

@interface ProfileEditViewController : UITableViewController
@property (copy, nonatomic) NSString *profileID;
+ (void)askPIN:(NSString *)profileID presenter:(UIViewController *)presenter accepted:(void (^)(void))accepted;
+ (void)requestDeleteOfProfile:(NSString *)profileID presenter:(UIViewController *)presenter sourceView:(UIView *)sourceView;
@end
