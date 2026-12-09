#import "MDLocale.h"

static NSString *MDLanguageSetting = @"auto";

void MDSetAppLanguageSetting(NSString *setting) {
    if ([setting isEqualToString:@"pt-BR"] || [setting isEqualToString:@"en"] || [setting isEqualToString:@"auto"]) {
        MDLanguageSetting = [setting copy];
    } else {
        MDLanguageSetting = @"auto";
    }
}

static NSString *MDBundleCode(void) {
    if ([MDLanguageSetting isEqualToString:@"pt-BR"] || [MDLanguageSetting isEqualToString:@"en"]) return MDLanguageSetting;
    NSString *preferred = [NSLocale preferredLanguages].firstObject ?: @"en";
    return [preferred hasPrefix:@"pt"] ? @"pt-BR" : @"en";
}

NSString *MDText(NSString *key) {
    if (!key.length) return @"";
    NSString *code = MDBundleCode();
    NSString *path = [[NSBundle mainBundle] pathForResource:code ofType:@"lproj"];
    NSBundle *bundle = path.length ? [NSBundle bundleWithPath:path] : nil;
    NSString *value = [bundle localizedStringForKey:key value:nil table:nil];
    if (!value.length || [value isEqualToString:key]) {
        NSString *fallback = [[NSBundle mainBundle] pathForResource:@"en" ofType:@"lproj"];
        NSBundle *english = fallback.length ? [NSBundle bundleWithPath:fallback] : nil;
        value = [english localizedStringForKey:key value:key table:nil];
    }
    return value ?: key;
}
