#import <Foundation/Foundation.h>

@interface MDLanguages : NSObject
+ (NSArray *)codes;
+ (NSString *)nativeNameForCode:(NSString *)code;
+ (NSString *)summaryForCodes:(NSArray *)codes;
@end
