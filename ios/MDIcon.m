#import "MDIcon.h"

@implementation MDIconImage

+ (UIImage *)icon:(MDIcon)icon pointSize:(CGFloat)pointSize {
    CGFloat scale = [UIScreen mainScreen].scale;
    CGSize size = CGSizeMake(pointSize, pointSize);
    UIGraphicsBeginImageContextWithOptions(size, NO, scale);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, [UIColor blackColor].CGColor);
    CGContextSetFillColorWithColor(context, [UIColor blackColor].CGColor);
    CGContextSetLineWidth(context, 1.6);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGRect box = CGRectInset(CGRectMake(0, 0, pointSize, pointSize), 2, 2);
    if (icon == MDIconSearch) {
        CGRect circle = CGRectMake(box.origin.x, box.origin.y, box.size.width * 0.62, box.size.height * 0.62);
        CGContextStrokeEllipseInRect(context, circle);
        CGContextMoveToPoint(context, CGRectGetMaxX(circle) - 1, CGRectGetMaxY(circle) - 1);
        CGContextAddLineToPoint(context, CGRectGetMaxX(box), CGRectGetMaxY(box));
        CGContextStrokePath(context);
    } else if (icon == MDIconLibrary) {
        CGContextStrokeRect(context, CGRectInset(box, 1, 3));
        CGContextMoveToPoint(context, CGRectGetMidX(box), box.origin.y + 3);
        CGContextAddLineToPoint(context, CGRectGetMidX(box), CGRectGetMaxY(box) - 3);
        CGContextStrokePath(context);
    } else if (icon == MDIconSettings) {
        CGPoint center = CGPointMake(CGRectGetMidX(box), CGRectGetMidY(box));
        CGContextStrokeEllipseInRect(context, CGRectInset(box, 5, 5));
        for (NSInteger i = 0; i < 8; i++) {
            CGFloat angle = (CGFloat)i / 8.0 * M_PI * 2.0;
            CGContextMoveToPoint(context, center.x + cos(angle) * (box.size.width * 0.32), center.y + sin(angle) * (box.size.height * 0.32));
            CGContextAddLineToPoint(context, center.x + cos(angle) * (box.size.width * 0.48), center.y + sin(angle) * (box.size.height * 0.48));
        }
        CGContextStrokePath(context);
    } else if (icon == MDIconDownload) {
        CGContextMoveToPoint(context, CGRectGetMidX(box), box.origin.y);
        CGContextAddLineToPoint(context, CGRectGetMidX(box), CGRectGetMaxY(box) - 4);
        CGContextMoveToPoint(context, box.origin.x + 3, CGRectGetMidY(box));
        CGContextAddLineToPoint(context, CGRectGetMidX(box), CGRectGetMaxY(box) - 4);
        CGContextAddLineToPoint(context, CGRectGetMaxX(box) - 3, CGRectGetMidY(box));
        CGContextMoveToPoint(context, box.origin.x, CGRectGetMaxY(box));
        CGContextAddLineToPoint(context, CGRectGetMaxX(box), CGRectGetMaxY(box));
        CGContextStrokePath(context);
    } else if (icon == MDIconBook) {
        CGContextStrokeRect(context, CGRectInset(box, 2, 1));
        CGContextMoveToPoint(context, box.origin.x + 6, box.origin.y + 6);
        CGContextAddLineToPoint(context, CGRectGetMaxX(box) - 6, box.origin.y + 6);
        CGContextMoveToPoint(context, box.origin.x + 6, CGRectGetMidY(box));
        CGContextAddLineToPoint(context, CGRectGetMaxX(box) - 8, CGRectGetMidY(box));
        CGContextStrokePath(context);
    } else if (icon == MDIconUpdates) {
        CGContextStrokeEllipseInRect(context, CGRectInset(box, 1, 3));
        CGContextMoveToPoint(context, CGRectGetMidX(box), CGRectGetMidY(box) + 2);
        CGContextAddLineToPoint(context, CGRectGetMidX(box), box.origin.y + 5);
        CGContextMoveToPoint(context, CGRectGetMidX(box), CGRectGetMidY(box) + 2);
        CGContextAddLineToPoint(context, CGRectGetMaxX(box) - 4, CGRectGetMidY(box) + 2);
        CGContextStrokePath(context);
    } else if (icon == MDIconHistory) {
        CGContextStrokeEllipseInRect(context, CGRectInset(box, 1, 1));
        CGContextMoveToPoint(context, CGRectGetMidX(box), CGRectGetMidY(box));
        CGContextAddLineToPoint(context, CGRectGetMidX(box), box.origin.y + 4);
        CGContextMoveToPoint(context, CGRectGetMidX(box), CGRectGetMidY(box));
        CGContextAddLineToPoint(context, CGRectGetMaxX(box) - 4, CGRectGetMidY(box) + 1);
        CGContextStrokePath(context);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@end
