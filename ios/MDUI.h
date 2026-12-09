#import <UIKit/UIKit.h>
#import "MDLocale.h"

static inline NSString *MDString(id value) {
    if ([value isKindOfClass:[NSString class]]) return value;
    if ([value isKindOfClass:[NSNumber class]]) return [(NSNumber *)value stringValue];
    return @"";
}

static inline NSInteger MDInt(id value) {
    if ([value isKindOfClass:[NSNumber class]]) return [(NSNumber *)value integerValue];
    return 0;
}

static inline long long MDLong(id value) {
    if ([value isKindOfClass:[NSNumber class]]) return [(NSNumber *)value longLongValue];
    return 0;
}

static inline BOOL MDBool(id value) {
    return [value isKindOfClass:[NSNumber class]] && [(NSNumber *)value boolValue];
}

static inline long long MDNow(void) {
    return (long long)([[NSDate date] timeIntervalSince1970] * 1000.0);
}

extern NSString * const MDNeedsCredentialsNotification;

static inline UIColor *MDBackgroundColor(void) {
    return [UIColor whiteColor];
}

static inline UIColor *MDCardColor(void) {
    return [UIColor colorWithWhite:0.96 alpha:1.0];
}

static inline UIColor *MDFieldColor(void) {
    return [UIColor colorWithWhite:0.94 alpha:1.0];
}

static inline UIColor *MDTextColor(void) {
    return [UIColor blackColor];
}

static inline UIColor *MDSecondaryColor(void) {
    return [UIColor colorWithWhite:0.38 alpha:1.0];
}

static inline UIColor *MDAccentColor(void) {
    return [UIColor blackColor];
}

static inline UIColor *MDProfileColor(NSInteger index) {
    static const CGFloat components[][3] = {
        {0.91f, 0.36f, 0.40f},
        {0.29f, 0.63f, 0.72f},
        {0.86f, 0.66f, 0.32f},
        {0.58f, 0.45f, 0.86f},
        {0.36f, 0.70f, 0.48f},
        {0.36f, 0.52f, 0.88f},
        {0.88f, 0.45f, 0.62f},
        {0.73f, 0.48f, 0.32f}
    };
    NSInteger slot = index % 8;
    if (slot < 0) slot = 0;
    return [UIColor colorWithRed:components[slot][0] green:components[slot][1] blue:components[slot][2] alpha:1.0];
}

static inline NSString *MDByteString(unsigned long long bytes) {
    if (bytes < 1024) return [NSString stringWithFormat:@"%llu B", bytes];
    double value = (double)bytes;
    NSArray *units = @[@"KB", @"MB", @"GB"];
    NSString *unit = @"KB";
    value /= 1024.0;
    for (NSUInteger i = 0; i < units.count; i++) {
        unit = units[i];
        if (value < 1024.0 || i == units.count - 1) break;
        value /= 1024.0;
    }
    return [NSString stringWithFormat:@"%.1f %@", value, unit];
}

static inline void MDStyleNavigationBar(UINavigationBar *bar) {
    bar.barStyle = UIBarStyleDefault;
    bar.translucent = NO;
    bar.barTintColor = [UIColor whiteColor];
    bar.tintColor = [UIColor blackColor];
    bar.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor blackColor]};
}

static inline void MDStyleCell(UITableViewCell *cell) {
    cell.backgroundColor = MDCardColor();
    cell.textLabel.textColor = MDTextColor();
    cell.detailTextLabel.textColor = MDSecondaryColor();
    UIView *selected = [[UIView alloc] init];
    selected.backgroundColor = [UIColor colorWithWhite:0.88 alpha:1.0];
    cell.selectedBackgroundView = selected;
}

static inline void MDPresentError(UIViewController *controller, NSString *message) {
    if (!controller) return;
    NSString *text = message.length ? message : MDText(@"error.generic");
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"common.error")
                                                                   message:text
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.ok") style:UIAlertActionStyleDefault handler:nil]];
    [controller presentViewController:alert animated:YES completion:nil];
}

static inline NSString *MDReadingModeTitle(NSString *mode) {
    if ([mode isEqualToString:@"ltr"]) return MDText(@"mode.ltr");
    if ([mode isEqualToString:@"vertical"]) return MDText(@"mode.vertical");
    return MDText(@"mode.rtl");
}
