#import "MDUI.h"

// Origem de um item da biblioteca. "mangadex" é o leitor atual.
// Um arquivo próprio, no futuro, entra com outro valor e não passa por esta ficha.
static inline BOOL MDSourceIsMangaDex(NSDictionary *item) {
    NSString *source = MDString(item[@"source"]);
    return source.length == 0 || [source isEqualToString:@"mangadex"];
}
