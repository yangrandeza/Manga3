#import "MDLanguages.h"

static NSString *const kCodes[] = {
    @"pt-br", @"en", @"es", @"es-la", @"pt", @"ja", @"ko", @"zh", @"zh-hk", @"zh-ro",
    @"fr", @"de", @"it", @"ru", @"pl", @"id", @"th", @"vi", @"tr", @"ar",
    @"uk", @"he", @"hi", @"hu", @"ro", @"cs", @"da", @"fi", @"nl", @"sv",
    @"no", @"bg", @"ca", @"el", @"fa", @"ms", @"ja-ro", @"tl", @"mn", @"lt",
    @"my", @"ne", @"bn", @"la", @"eo", @"af", @"sq", @"ta", @"te", @"fil"
};
static NSString *const kNames[] = {
    @"Português (Brasil)", @"English", @"Español", @"Español (Latinoamérica)", @"Português",
    @"日本語", @"한국어", @"中文（简体）", @"中文（繁體）", @"中文（拼音）",
    @"Français", @"Deutsch", @"Italiano", @"Русский", @"Polski",
    @"Bahasa Indonesia", @"ไทย", @"Tiếng Việt", @"Türkçe", @"العربية",
    @"Українська", @"עברית", @"हिन्दी", @"Magyar", @"Română",
    @"Čeština", @"Dansk", @"Suomi", @"Nederlands", @"Svenska",
    @"Norsk", @"Български", @"Català", @"Ελληνικά", @"فارسی",
    @"Bahasa Melayu", @"日本語（ローマ字）", @"Filipino", @"Монгол", @"Lietuvių",
    @"မြန်မာ", @"नेपाली", @"বাংলা", @"Latina", @"Esperanto",
    @"Afrikaans", @"Shqip", @"தமிழ்", @"తెలుగు", @"Filipino"
};

@implementation MDLanguages

+ (NSArray *)codes {
    NSMutableArray *codes = [NSMutableArray array];
    NSUInteger count = sizeof(kCodes) / sizeof(kCodes[0]);
    for (NSUInteger index = 0; index < count; index++) [codes addObject:kCodes[index]];
    return codes;
}

+ (NSString *)nativeNameForCode:(NSString *)code {
    NSUInteger count = sizeof(kCodes) / sizeof(kCodes[0]);
    for (NSUInteger index = 0; index < count; index++) {
        if ([kCodes[index] isEqualToString:code]) return kNames[index];
    }
    return code.length ? code : @"";
}

+ (NSString *)summaryForCodes:(NSArray *)codes {
    if (!codes.count) return @"Português (Brasil)";
    NSMutableArray *parts = [NSMutableArray array];
    for (id code in codes) {
        NSString *text = [code isKindOfClass:[NSString class]] ? code : @"";
        if (!text.length) continue;
        [parts addObject:[NSString stringWithFormat:@"%@ %@", text, [self nativeNameForCode:text]]];
    }
    return parts.count ? [parts componentsJoinedByString:@", "] : @"Português (Brasil)";
}

@end
