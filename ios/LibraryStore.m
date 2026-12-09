#import "LibraryStore.h"
#import "MDLocale.h"
#import "APIClient.h"
#import "MDUI.h"
#import <CommonCrypto/CommonDigest.h>

static NSString *MDHashPIN(NSString *profileID, NSString *pin) {
    NSString *raw = [NSString stringWithFormat:@"%@:%@", profileID ?: @"", pin ?: @""];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    NSData *data = [raw dataUsingEncoding:NSUTF8StringEncoding];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSInteger index = 0; index < CC_SHA256_DIGEST_LENGTH; index++) {
        [hex appendFormat:@"%02x", digest[index]];
    }
    return hex;
}

NSString * const MDAppLanguageDidChangeNotification = @"MDAppLanguageDidChangeNotification";
NSString * const MDProfileDidChangeNotification = @"MDProfileDidChangeNotification";
NSString * const MDLibraryDidChangeNotification = @"MDLibraryDidChangeNotification";
NSString * const MDDownloadDidChangeNotification = @"MDDownloadDidChangeNotification";
NSString * const MDImageQualityDidChangeNotification = @"MDImageQualityDidChangeNotification";

@interface LibraryStore ()
@property (strong, nonatomic) NSMutableDictionary *root;
@property (copy, nonatomic) NSString *directory;
@property (copy, nonatomic) NSString *lastSaveError;
@end

@implementation LibraryStore

+ (instancetype)sharedStore {
    static LibraryStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        store = [[LibraryStore alloc] init];
    });
    return store;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSString *base = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        _directory = [base stringByAppendingPathComponent:@"Manga3"];
        [[NSFileManager defaultManager] createDirectoryAtPath:_directory withIntermediateDirectories:YES attributes:nil error:nil];
        [[NSFileManager defaultManager] createDirectoryAtPath:[_directory stringByAppendingPathComponent:@"files"] withIntermediateDirectories:YES attributes:nil error:nil];
        [self load];
        [self seedIfNeeded];
    }
    return self;
}

- (NSString *)storePath {
    return [self.directory stringByAppendingPathComponent:@"store.json"];
}

- (void)load {
    NSData *data = [NSData dataWithContentsOfFile:[self storePath]];
    id object = data.length ? [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:nil] : nil;
    if ([object isKindOfClass:[NSMutableDictionary class]]) self.root = object;
    else if ([object isKindOfClass:[NSDictionary class]]) self.root = [object mutableCopy];
    else self.root = [NSMutableDictionary dictionary];
    if (![self.root[@"profiles"] isKindOfClass:[NSMutableArray class]]) self.root[@"profiles"] = [NSMutableArray array];
    if (![self.root[@"library"] isKindOfClass:[NSMutableDictionary class]]) self.root[@"library"] = [NSMutableDictionary dictionary];
    if (![self.root[@"progress"] isKindOfClass:[NSMutableDictionary class]]) self.root[@"progress"] = [NSMutableDictionary dictionary];
    if (![self.root[@"modes"] isKindOfClass:[NSMutableDictionary class]]) self.root[@"modes"] = [NSMutableDictionary dictionary];
    if (![self.root[@"chapters"] isKindOfClass:[NSMutableDictionary class]]) self.root[@"chapters"] = [NSMutableDictionary dictionary];
    if (![self.root[@"downloads"] isKindOfClass:[NSMutableDictionary class]]) self.root[@"downloads"] = [NSMutableDictionary dictionary];
    if (![self.root[@"settings"] isKindOfClass:[NSMutableDictionary class]]) self.root[@"settings"] = [NSMutableDictionary dictionary];
    if (![self.root[@"queue"] isKindOfClass:[NSMutableArray class]]) self.root[@"queue"] = [NSMutableArray array];
    if (![self.root[@"tombstones"] isKindOfClass:[NSMutableArray class]]) self.root[@"tombstones"] = [NSMutableArray array];
    MDSetAppLanguageSetting([self appLanguageSetting]);
}

- (BOOL)save {
    NSError *jsonError = nil;
    if (![NSJSONSerialization isValidJSONObject:self.root]) {
        NSLog(@"Manga3: profile file is not valid JSON.");
        self.lastSaveError = MDText(@"error.save");
        return NO;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:self.root options:0 error:&jsonError];
    if (!data) {
        NSLog(@"Manga3: profile JSON failed: %@", jsonError);
        self.lastSaveError = jsonError.localizedDescription ?: MDText(@"error.save");
        return NO;
    }
    NSError *writeError = nil;
    BOOL ok = [data writeToFile:[self storePath] options:NSDataWritingAtomic error:&writeError];
    if (!ok) {
        NSLog(@"Manga3: writing %@ failed: %@", [self storePath], writeError);
        self.lastSaveError = writeError.localizedDescription ?: MDText(@"error.save");
        return NO;
    }
    self.lastSaveError = nil;
    return YES;
}

- (void)seedIfNeeded {
    if ([self.root[@"profiles"] count] > 0) {
        if (!MDString(self.root[@"currentId"]).length) self.root[@"currentId"] = self.root[@"profiles"][0][@"id"];
        [self migrateSyncFlags];
        return;
    }
    NSString *identifier = [[NSUUID UUID] UUIDString];
    [self.root[@"profiles"] addObject:[@{
        @"id": identifier,
        @"name": @"Perfil 1",
        @"color": @0,
        @"emoji": @"",
        @"syncEnabled": @YES,
        @"syncChosen": @YES,
        @"localOnly": @NO,
        @"readingMode": @"rtl",
        @"updatedAt": @(MDNow())
    } mutableCopy]];
    self.root[@"currentId"] = identifier;
    [self save];
}

- (NSString *)appLanguageSetting {
    NSString *value = MDString(self.root[@"appLanguage"]);
    if ([value isEqualToString:@"pt-BR"] || [value isEqualToString:@"en"] || [value isEqualToString:@"auto"]) return value;
    return @"auto";
}

- (void)setAppLanguageSetting:(NSString *)setting {
    NSString *value = ([setting isEqualToString:@"pt-BR"] || [setting isEqualToString:@"en"]) ? setting : @"auto";
    NSString *previous = [self appLanguageSetting];
    if ([previous isEqualToString:value]) return;
    self.root[@"appLanguage"] = value;
    if (![self save]) {
        self.root[@"appLanguage"] = previous;
        return;
    }
    MDSetAppLanguageSetting(value);
    [[NSNotificationCenter defaultCenter] postNotificationName:MDAppLanguageDidChangeNotification object:nil];
}

- (NSString *)resolvedAppLanguage {
    NSString *setting = [self appLanguageSetting];
    if ([setting isEqualToString:@"pt-BR"] || [setting isEqualToString:@"en"]) return setting;
    NSString *preferred = [NSLocale preferredLanguages].firstObject ?: @"en";
    return [preferred hasPrefix:@"pt"] ? @"pt-BR" : @"en";
}

- (void)migrateSyncFlags {
    BOOL changed = NO;
    for (id item in self.root[@"profiles"]) {
        if (![item isKindOfClass:[NSMutableDictionary class]]) continue;
        NSMutableDictionary *profile = item;
        if (MDBool(profile[@"localOnly"]) || profile[@"syncChosen"]) continue;
        profile[@"syncEnabled"] = @YES;
        profile[@"syncChosen"] = @YES;
        changed = YES;
    }
    if (changed) [self save];
}

- (NSMutableDictionary *)bucket:(NSString *)key profile:(NSString *)profileID create:(BOOL)create {
    NSMutableDictionary *all = self.root[key];
    if (![all isKindOfClass:[NSMutableDictionary class]]) {
        if (!create) return nil;
        all = [NSMutableDictionary dictionary];
        self.root[key] = all;
    }
    id found = all[profileID];
    if ([found isKindOfClass:[NSMutableDictionary class]]) return found;
    if ([found isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *copy = [found mutableCopy];
        all[profileID] = copy;
        return copy;
    }
    if (!create) return nil;
    NSMutableDictionary *created = [NSMutableDictionary dictionary];
    all[profileID] = created;
    return created;
}

- (NSArray *)profiles {
    return [self.root[@"profiles"] copy];
}

- (NSString *)currentProfileID {
    return MDString(self.root[@"currentId"]);
}

- (NSMutableDictionary *)profileRecord:(NSString *)profileID {
    for (id item in self.root[@"profiles"]) {
        if ([item isKindOfClass:[NSMutableDictionary class]] && [MDString(item[@"id"]) isEqualToString:profileID]) return item;
        if ([item isKindOfClass:[NSDictionary class]] && [MDString(item[@"id"]) isEqualToString:profileID]) {
            NSMutableDictionary *copy = [item mutableCopy];
            NSUInteger index = [self.root[@"profiles"] indexOfObject:item];
            if (index != NSNotFound) self.root[@"profiles"][index] = copy;
            return copy;
        }
    }
    return nil;
}

- (NSDictionary *)currentProfile {
    return [[self profileRecord:[self currentProfileID]] copy];
}

- (void)setCurrentProfileID:(NSString *)profileID {
    if (![self profileRecord:profileID]) return;
    self.root[@"currentId"] = profileID;
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDProfileDidChangeNotification object:nil];
}

- (NSString *)addProfileNamed:(NSString *)name emoji:(NSString *)emoji localOnly:(BOOL)localOnly {
    NSString *identifier = [[NSUUID UUID] UUIDString];
    NSInteger color = [self.root[@"profiles"] count] % 8;
    NSString *clean = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!clean.length) clean = @"Perfil";
    [self.root[@"profiles"] addObject:[@{
        @"id": identifier,
        @"name": clean,
        @"color": @(color),
        @"emoji": emoji ?: @"",
        @"syncEnabled": @(!localOnly),
        @"syncChosen": @YES,
        @"localOnly": @(localOnly),
        @"readingMode": @"rtl",
        @"updatedAt": @(MDNow())
    } mutableCopy]];
    BOOL guest = [[clean lowercaseString] isEqualToString:@"convidado"];
    NSMutableDictionary *settings = [self bucket:@"settings" profile:identifier create:YES];
    settings[@"default"] = [@{
        @"id": @"default",
        @"readingMode": @"rtl",
        @"languages": @[@"pt-br"],
        @"quality": @"saver",
        @"ratings": guest ? @[@"safe", @"suggestive"] : @[@"safe", @"suggestive", @"erotica"],
        @"excludedTags": @[],
        @"autoDownload": @0,
        @"autoDelete": @NO,
        @"spread": @NO,
        @"updatedAt": @(MDNow()),
        @"deleted": @NO
    } mutableCopy];
    [self save];
    return identifier;
}

- (void)updateProfile:(NSString *)profileID name:(NSString *)name emoji:(NSString *)emoji localOnly:(BOOL)localOnly {
    NSMutableDictionary *profile = [self profileRecord:profileID];
    if (!profile) return;
    NSString *clean = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length) profile[@"name"] = clean;
    profile[@"emoji"] = emoji ?: @"";
    profile[@"localOnly"] = @(localOnly);
    profile[@"syncEnabled"] = @(!localOnly);
    profile[@"updatedAt"] = @(MDNow());
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDProfileDidChangeNotification object:nil];
}

- (void)setSyncEnabled:(BOOL)enabled {
    NSMutableDictionary *profile = [self profileRecord:[self currentProfileID]];
    if (!profile || MDBool(profile[@"localOnly"])) return;
    profile[@"syncEnabled"] = @(enabled);
    profile[@"syncChosen"] = @YES;
    profile[@"updatedAt"] = @(MDNow());
    [self save];
}

- (NSMutableArray *)tombstones {
    if (![self.root[@"tombstones"] isKindOfClass:[NSMutableArray class]]) {
        self.root[@"tombstones"] = [NSMutableArray array];
    }
    return self.root[@"tombstones"];
}

- (BOOL)isTombstoned:(NSString *)profileID {
    return [[self tombstones] containsObject:profileID];
}

- (void)addTombstone:(NSString *)profileID {
    if (!profileID.length || [self isTombstoned:profileID]) return;
    [[self tombstones] addObject:profileID];
}

- (void)forgetTombstone:(NSString *)profileID {
    [[self tombstones] removeObject:profileID];
}

- (void)flushProfileDeletions {
    if (![[APIClient sharedClient] hasServer]) return;
    for (NSString *profileID in [[self tombstones] copy]) {
        NSString *path = [NSString stringWithFormat:@"/v1/profiles/%@", profileID];
        [[APIClient sharedClient] deletePath:path completion:^(id object, NSError *error) {
            if (error) return;
            [self forgetTombstone:profileID];
            [self save];
        }];
    }
}

- (void)removeProfileLocally:(NSString *)profileID {
    NSMutableDictionary *profile = [self profileRecord:profileID];
    if (!profile) return;
    [self.root[@"profiles"] removeObject:profile];
    [self.root[@"library"] removeObjectForKey:profileID];
    [self.root[@"progress"] removeObjectForKey:profileID];
    [self.root[@"modes"] removeObjectForKey:profileID];
    [self.root[@"settings"] removeObjectForKey:profileID];
    [self.root[@"chapters"] removeObjectForKey:profileID];
    NSArray *ids = [self.root[@"downloads"] allKeys];
    for (NSString *chapterID in ids) {
        [self removeChapter:chapterID forProfile:profileID];
    }
    NSMutableArray *queue = self.root[@"queue"];
    NSIndexSet *indexes = [queue indexesOfObjectsPassingTest:^BOOL(id obj, NSUInteger idx, BOOL *stop) {
        return [MDString(obj[@"profileId"]) isEqualToString:profileID];
    }];
    [queue removeObjectsAtIndexes:indexes];
    if ([[self currentProfileID] isEqualToString:profileID] && [self.root[@"profiles"] count] > 0) {
        self.root[@"currentId"] = self.root[@"profiles"][0][@"id"];
    }
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDProfileDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDDownloadDidChangeNotification object:nil];
}

- (BOOL)deleteProfile:(NSString *)profileID {
    if ([self.root[@"profiles"] count] <= 1) return NO;
    NSMutableDictionary *profile = [self profileRecord:profileID];
    if (!profile) return NO;
    if (!MDBool(profile[@"localOnly"])) [self addTombstone:profileID];
    [self removeProfileLocally:profileID];
    if ([self isTombstoned:profileID]) [self flushProfileDeletions];
    return YES;
}

- (NSArray *)library {
    NSDictionary *items = [self bucket:@"library" profile:[self currentProfileID] create:NO];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *item in items.allValues) {
        if (!MDBool(item[@"deleted"])) [rows addObject:item];
    }
    [rows sortUsingComparator:^NSComparisonResult(id a, id b) {
        return [MDString(a[@"title"]) localizedCaseInsensitiveCompare:MDString(b[@"title"])];
    }];
    return rows;
}

- (BOOL)isFavourite:(NSString *)mangaID {
    NSDictionary *item = [self bucket:@"library" profile:[self currentProfileID] create:NO][mangaID];
    return [item isKindOfClass:[NSDictionary class]] && !MDBool(item[@"deleted"]);
}

- (void)addManga:(NSDictionary *)manga {
    NSString *mangaID = MDString(manga[@"id"]);
    if (!mangaID.length) return;
    NSMutableDictionary *bucket = [self bucket:@"library" profile:[self currentProfileID] create:YES];
    bucket[mangaID] = [@{
        @"id": mangaID,
        @"title": MDString(manga[@"title"]),
        @"cover": MDString(manga[@"cover"]),
        @"source": @"mangadex",
        @"updatedAt": @(MDNow()),
        @"deleted": @NO
    } mutableCopy];
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDLibraryDidChangeNotification object:nil];
}

- (void)removeManga:(NSString *)mangaID {
    NSMutableDictionary *bucket = [self bucket:@"library" profile:[self currentProfileID] create:NO];
    NSMutableDictionary *item = [bucket[mangaID] isKindOfClass:[NSDictionary class]] ? [bucket[mangaID] mutableCopy] : nil;
    if (!item) return;
    item[@"deleted"] = @YES;
    item[@"updatedAt"] = @(MDNow());
    bucket[mangaID] = item;
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDLibraryDidChangeNotification object:nil];
}

- (NSString *)readingModeForManga:(NSString *)mangaID {
    NSDictionary *mode = [self bucket:@"modes" profile:[self currentProfileID] create:NO][mangaID];
    if ([mode isKindOfClass:[NSDictionary class]] && !MDBool(mode[@"deleted"]) && MDString(mode[@"readingMode"]).length) {
        return MDString(mode[@"readingMode"]);
    }
    NSString *fallback = MDString([self currentProfile][@"readingMode"]);
    return fallback.length ? fallback : @"rtl";
}

- (void)setReadingMode:(NSString *)mode forManga:(NSString *)mangaID {
    if (!mangaID.length) return;
    NSMutableDictionary *bucket = [self bucket:@"modes" profile:[self currentProfileID] create:YES];
    bucket[mangaID] = [@{
        @"id": mangaID,
        @"readingMode": mode ?: @"rtl",
        @"updatedAt": @(MDNow()),
        @"deleted": @NO
    } mutableCopy];
    [self save];
}

- (void)clearReadingModeForManga:(NSString *)mangaID {
    NSMutableDictionary *bucket = [self bucket:@"modes" profile:[self currentProfileID] create:NO];
    if (![bucket[mangaID] isKindOfClass:[NSDictionary class]]) return;
    NSMutableDictionary *item = [bucket[mangaID] mutableCopy];
    item[@"deleted"] = @YES;
    item[@"updatedAt"] = @(MDNow());
    bucket[mangaID] = item;
    [self save];
}

- (void)setDefaultReadingMode:(NSString *)mode {
    NSMutableDictionary *profile = [self profileRecord:[self currentProfileID]];
    if (!profile) return;
    profile[@"readingMode"] = mode ?: @"rtl";
    profile[@"updatedAt"] = @(MDNow());
    [self updatePreferences:@{@"readingMode": profile[@"readingMode"]}];
}

- (void)setColor:(NSInteger)color forProfile:(NSString *)profileID {
    NSMutableDictionary *profile = [self profileRecord:profileID];
    if (!profile) return;
    profile[@"color"] = @(color);
    profile[@"updatedAt"] = @(MDNow());
    [self save];
}

- (NSString *)chapterIdentifier:(id)entry {
    if ([entry isKindOfClass:[NSDictionary class]]) return MDString(((NSDictionary *)entry)[@"id"]);
    return MDString(entry);
}

- (void)rememberChapters:(NSArray *)chapters forManga:(NSString *)mangaID {
    if (!mangaID.length) return;
    NSMutableArray *slim = [NSMutableArray array];
    for (id chapter in chapters) {
        if (![chapter isKindOfClass:[NSDictionary class]]) continue;
        NSString *identifier = MDString(chapter[@"id"]);
        if (!identifier.length) continue;
        [slim addObject:@{
            @"id": identifier,
            @"chapter": MDString(chapter[@"chapter"]),
            @"title": MDString(chapter[@"title"]),
            @"volume": MDString(chapter[@"volume"]),
            @"readable": @(MDBool(chapter[@"readable"])),
            @"pages": @(MDInt(chapter[@"pages"])),
            @"language": MDString(chapter[@"language"])
        }];
    }
    NSMutableDictionary *bucket = [self bucket:@"chapters" profile:[self currentProfileID] create:YES];
    bucket[mangaID] = slim;
    [self save];
}

- (NSMutableDictionary *)progressBucket {
    return [self bucket:@"progress" profile:[self currentProfileID] create:YES];
}

- (void)saveProgressForChapter:(NSDictionary *)chapter mangaID:(NSString *)mangaID mangaTitle:(NSString *)mangaTitle page:(NSInteger)page pageCount:(NSInteger)pageCount finished:(BOOL)finished {
    NSString *chapterID = MDString(chapter[@"id"]);
    if (!chapterID.length) return;
    BOOL read = finished || MDBool([self progressBucket][chapterID][@"read"]);
    if (finished) read = YES;
    if (finished && [self autoDeleteRead]) {
        [self removeChapter:chapterID forProfile:[self currentProfileID]];
    }
    self.progressBucket[chapterID] = [@{
        @"id": chapterID,
        @"mangaId": mangaID ?: @"",
        @"mangaTitle": mangaTitle ?: @"",
        @"chapterTitle": MDString(chapter[@"title"]).length ? MDString(chapter[@"title"]) : MDString(chapter[@"chapter"]),
        @"volume": MDString(chapter[@"volume"]),
        @"chapter": MDString(chapter[@"chapter"]),
        @"page": @(MAX(page, 0)),
        @"pageCount": @(MAX(pageCount, 0)),
        @"read": @(read),
        @"updatedAt": @(MDNow()),
        @"deleted": @NO
    } mutableCopy];
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDLibraryDidChangeNotification object:nil];
}

- (void)setChapter:(NSDictionary *)chapter mangaID:(NSString *)mangaID read:(BOOL)read {
    NSString *chapterID = MDString(chapter[@"id"]);
    if (!chapterID.length) return;
    NSMutableDictionary *existing = [[self progressBucket][chapterID] isKindOfClass:[NSDictionary class]] ? [[self progressBucket][chapterID] mutableCopy] : [NSMutableDictionary dictionary];
    existing[@"id"] = chapterID;
    existing[@"mangaId"] = mangaID ?: MDString(existing[@"mangaId"]);
    if (!MDString(existing[@"chapterTitle"]).length) existing[@"chapterTitle"] = MDString(chapter[@"chapter"]);
    existing[@"read"] = @(read);
    existing[@"deleted"] = @NO;
    existing[@"updatedAt"] = @(MDNow());
    if (!existing[@"page"]) existing[@"page"] = @0;
    if (!existing[@"pageCount"]) existing[@"pageCount"] = chapter[@"pages"] ?: @0;
    self.progressBucket[chapterID] = existing;
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDLibraryDidChangeNotification object:nil];
}

- (BOOL)isChapterRead:(NSString *)chapterID {
    return MDBool([self progressBucket][chapterID][@"read"]);
}

- (NSInteger)savedPageForChapter:(NSString *)chapterID {
    return MDInt([self progressBucket][chapterID][@"page"]);
}

- (NSInteger)unreadCountForManga:(NSString *)mangaID {
    NSArray *ids = [self bucket:@"chapters" profile:[self currentProfileID] create:NO][mangaID];
    NSMutableSet *seen = [NSMutableSet set];
    NSInteger unread = 0;
    if ([ids isKindOfClass:[NSArray class]]) {
        for (id entry in ids) {
            NSString *chapterID = [self chapterIdentifier:entry];
            if (!chapterID.length) continue;
            [seen addObject:chapterID];
            if (![self isChapterRead:chapterID]) unread++;
        }
    }
    for (NSDictionary *download in [self.root[@"downloads"] allValues]) {
        if (![MDString(download[@"mangaId"]) isEqualToString:mangaID]) continue;
        NSString *chapterID = MDString(download[@"chapterId"]);
        if (!chapterID.length || [seen containsObject:chapterID]) continue;
        NSArray *refs = download[@"refs"];
        if (![refs isKindOfClass:[NSArray class]] || ![refs containsObject:[self currentProfileID]]) continue;
        if (![self isChapterRead:chapterID]) unread++;
    }
    return unread;
}

- (NSDictionary *)continueReading {
    NSDictionary *best = nil;
    for (NSDictionary *item in [self progressBucket].allValues) {
        if (MDBool(item[@"deleted"]) || MDBool(item[@"read"])) continue;
        if (MDLong(item[@"updatedAt"]) >= MDLong(best[@"updatedAt"])) best = item;
    }
    return best;
}

- (NSString *)chapterDirectory:(NSString *)chapterID {
    return [[self.directory stringByAppendingPathComponent:@"files"] stringByAppendingPathComponent:chapterID];
}

- (NSString *)fileForChapter:(NSString *)chapterID page:(NSInteger)index {
    return [[self chapterDirectory:chapterID] stringByAppendingPathComponent:[NSString stringWithFormat:@"%04ld.jpg", (long)index]];
}

- (NSMutableDictionary *)downloadRecord:(NSString *)chapterID create:(BOOL)create {
    id found = self.root[@"downloads"][chapterID];
    if ([found isKindOfClass:[NSMutableDictionary class]]) return found;
    if ([found isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *copy = [found mutableCopy];
        self.root[@"downloads"][chapterID] = copy;
        return copy;
    }
    if (!create) return nil;
    NSMutableDictionary *created = [NSMutableDictionary dictionary];
    self.root[@"downloads"][chapterID] = created;
    return created;
}

- (BOOL)refs:(NSDictionary *)record contain:(NSString *)profileID {
    NSArray *refs = record[@"refs"];
    return [refs isKindOfClass:[NSArray class]] && [refs containsObject:profileID];
}

- (BOOL)isChapterComplete:(NSString *)chapterID {
    NSDictionary *record = [self downloadRecord:chapterID create:NO];
    return MDBool(record[@"complete"]) && [self refs:record contain:[self currentProfileID]];
}

- (BOOL)useDownloadedChapter:(NSString *)chapterID {
    if (![self isChapterComplete:chapterID]) return NO;
    if (![[APIClient sharedClient] hasServer]) return YES;
    NSString *saved = MDString([self downloadRecord:chapterID create:NO][@"quality"]);
    if (!saved.length) saved = @"saver";
    NSString *current = [self imageQuality];
    if (!current.length) current = @"saver";
    return [saved isEqualToString:current];
}

- (BOOL)profileHasChapter:(NSString *)chapterID {
    return [self refs:[self downloadRecord:chapterID create:NO] contain:[self currentProfileID]];
}

- (unsigned long long)bytesInChapter:(NSString *)chapterID pages:(NSInteger)pages {
    unsigned long long total = 0;
    NSFileManager *files = [NSFileManager defaultManager];
    for (NSInteger index = 0; index < pages; index++) {
        NSDictionary *attributes = [files attributesOfItemAtPath:[self fileForChapter:chapterID page:index] error:nil];
        total += [attributes fileSize];
    }
    return total;
}

- (void)notePageFileForChapter:(NSString *)chapterID mangaID:(NSString *)mangaID title:(NSString *)title pageCount:(NSInteger)pageCount profile:(NSString *)profileID {
    NSMutableDictionary *record = [self downloadRecord:chapterID create:YES];
    record[@"chapterId"] = chapterID;
    record[@"mangaId"] = mangaID ?: @"";
    record[@"title"] = title ?: @"";
    record[@"pages"] = @(pageCount);
    NSString *quality = [self imageQuality];
    record[@"quality"] = quality.length ? quality : @"saver";
    if (!record[@"complete"]) record[@"complete"] = @NO;
    NSMutableArray *refs = [record[@"refs"] isKindOfClass:[NSArray class]] ? [record[@"refs"] mutableCopy] : [NSMutableArray array];
    if (profileID.length && ![refs containsObject:profileID]) [refs addObject:profileID];
    record[@"refs"] = refs;
    record[@"bytes"] = @([self bytesInChapter:chapterID pages:pageCount]);
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDDownloadDidChangeNotification object:nil];
}

- (void)finishChapter:(NSString *)chapterID forProfile:(NSString *)profileID {
    NSMutableDictionary *record = [self downloadRecord:chapterID create:NO];
    if (!record) return;
    record[@"complete"] = @YES;
    NSString *quality = [self imageQuality];
    record[@"quality"] = quality.length ? quality : @"saver";
    NSMutableArray *refs = [record[@"refs"] isKindOfClass:[NSArray class]] ? [record[@"refs"] mutableCopy] : [NSMutableArray array];
    if (profileID.length && ![refs containsObject:profileID]) [refs addObject:profileID];
    record[@"refs"] = refs;
    record[@"bytes"] = @([self bytesInChapter:chapterID pages:MDInt(record[@"pages"])]);
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDDownloadDidChangeNotification object:nil];
}

- (void)removeChapter:(NSString *)chapterID forProfile:(NSString *)profileID {
    NSMutableDictionary *record = [self downloadRecord:chapterID create:NO];
    if (!record) return;
    NSMutableArray *refs = [record[@"refs"] isKindOfClass:[NSArray class]] ? [record[@"refs"] mutableCopy] : [NSMutableArray array];
    [refs removeObject:profileID];
    if (refs.count == 0) {
        [[NSFileManager defaultManager] removeItemAtPath:[self chapterDirectory:chapterID] error:nil];
        [self.root[@"downloads"] removeObjectForKey:chapterID];
    } else {
        record[@"refs"] = refs;
    }
    [self save];
}

- (void)removeAllDownloadsForProfile:(NSString *)profileID {
    for (NSString *chapterID in [self.root[@"downloads"] allKeys]) {
        [self removeChapter:chapterID forProfile:profileID];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:MDDownloadDidChangeNotification object:nil];
}

- (void)removeMangaDownloads:(NSString *)mangaID forProfile:(NSString *)profileID {
    for (NSString *chapterID in [self.root[@"downloads"] allKeys]) {
        if ([MDString(self.root[@"downloads"][chapterID][@"mangaId"]) isEqualToString:mangaID]) {
            [self removeChapter:chapterID forProfile:profileID];
        }
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:MDDownloadDidChangeNotification object:nil];
}

- (unsigned long long)totalDownloadBytes {
    unsigned long long total = 0;
    for (NSDictionary *record in [self.root[@"downloads"] allValues]) total += (unsigned long long)MDLong(record[@"bytes"]);
    return total;
}

- (unsigned long long)downloadBytesForProfile:(NSString *)profileID {
    unsigned long long total = 0;
    for (NSDictionary *record in [self.root[@"downloads"] allValues]) {
        if ([self refs:record contain:profileID]) total += (unsigned long long)MDLong(record[@"bytes"]);
    }
    return total;
}

- (NSArray *)downloadedChaptersForManga:(NSString *)mangaID {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *record in [self.root[@"downloads"] allValues]) {
        if (![MDString(record[@"mangaId"]) isEqualToString:mangaID]) continue;
        if (![self refs:record contain:[self currentProfileID]]) continue;
        [rows addObject:record];
    }
    return rows;
}

- (NSArray *)downloadQueue {
    return [self.root[@"queue"] copy];
}

- (void)setDownloadQueue:(NSArray *)queue {
    self.root[@"queue"] = [queue mutableCopy] ?: [NSMutableArray array];
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDDownloadDidChangeNotification object:nil];
}

- (NSArray *)syncProfiles {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *profile in self.root[@"profiles"]) {
        if (MDBool(profile[@"localOnly"])) continue;
        [rows addObject:@{
            @"id": MDString(profile[@"id"]),
            @"name": MDString(profile[@"name"]),
            @"color": @(MDInt(profile[@"color"])),
            @"emoji": MDString(profile[@"emoji"]),
            @"pinHash": MDString(profile[@"pinHash"]),
            @"updatedAt": @(MDLong(profile[@"updatedAt"])),
            @"deleted": @NO
        }];
    }
    return rows;
}

- (NSArray *)liveValues:(NSDictionary *)bucket {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *item in bucket.allValues) {
        if ([item isKindOfClass:[NSDictionary class]]) [rows addObject:item];
    }
    return rows;
}

- (void)applyRemoteItem:(NSDictionary *)item into:(NSMutableDictionary *)bucket {
    NSString *identifier = MDString(item[@"id"]);
    if (!identifier.length) return;
    NSDictionary *local = bucket[identifier];
    if (local && MDLong(local[@"updatedAt"]) >= MDLong(item[@"updatedAt"])) return;
    bucket[identifier] = [item mutableCopy];
}

- (void)synchronizeWithCompletion:(void (^)(NSString *error))completion {
    [self synchronizeProfile:[self currentProfileID] completion:completion];
}

- (void)synchronizeProfile:(NSString *)profileID completion:(void (^)(NSString *error))completion {
    [self flushProfileDeletions];
    NSDictionary *profile = [self profileRecord:profileID];
    if (![[APIClient sharedClient] hasServer]) {
        if (completion) completion(MDText(@"error.syncBefore"));
        return;
    }
    if (MDBool(profile[@"localOnly"])) {
        if (completion) completion(MDText(@"error.localProfile"));
        return;
    }
    if (!MDBool(profile[@"syncEnabled"])) {
        if (completion) completion(MDText(@"error.syncOff"));
        return;
    }
    profileID = MDString(profile[@"id"]);
    NSDictionary *profilesBody = @{@"profiles": [self syncProfiles]};
    [[APIClient sharedClient] putJSON:profilesBody path:@"/v1/profiles" completion:^(id object, NSError *error) {
        if (error) {
            if (completion) completion(error.localizedDescription);
            return;
        }
        NSDictionary *state = @{
            @"library": [self liveValues:[self bucket:@"library" profile:profileID create:YES]],
            @"progress": [self liveValues:[self bucket:@"progress" profile:profileID create:YES]],
            @"modes": [self liveValues:[self bucket:@"modes" profile:profileID create:YES]],
            @"settings": [self liveValues:[self bucket:@"settings" profile:profileID create:YES]]
        };
        NSString *statePath = [NSString stringWithFormat:@"/v1/profiles/%@/state", profileID];
        [[APIClient sharedClient] putJSON:state path:statePath completion:^(id putObject, NSError *putError) {
            if (putError) {
                if (completion) completion(putError.localizedDescription);
                return;
            }
            [self pullProfilesThenState:profileID completion:completion];
        }];
    }];
}

- (void)pullProfilesThenState:(NSString *)profileID completion:(void (^)(NSString *error))completion {
    [[APIClient sharedClient] getJSON:@"/v1/profiles" completion:^(id object, NSError *error) {
        if (error) {
            if (completion) completion(error.localizedDescription);
            return;
        }
        for (id raw in [object isKindOfClass:[NSDictionary class]] ? object[@"profiles"] : nil) {
            if ([raw isKindOfClass:[NSDictionary class]]) [self mergeRemoteProfile:raw];
        }
        NSString *path = [NSString stringWithFormat:@"/v1/profiles/%@/state", profileID];
        [[APIClient sharedClient] getJSON:path completion:^(id state, NSError *stateError) {
            if (stateError) {
                if (completion) completion(stateError.localizedDescription);
                return;
            }
            [self mergeRemoteState:state profile:profileID];
            [self save];
            [[NSNotificationCenter defaultCenter] postNotificationName:MDLibraryDidChangeNotification object:nil];
            [[NSNotificationCenter defaultCenter] postNotificationName:MDProfileDidChangeNotification object:nil];
            if (completion) completion(nil);
        }];
    }];
}

- (void)mergeRemoteProfile:(NSDictionary *)remote {
    NSString *identifier = MDString(remote[@"id"]);
    if ([self isTombstoned:identifier]) {
        if (MDBool(remote[@"deleted"])) [self forgetTombstone:identifier];
        return;
    }
    NSMutableDictionary *local = [self profileRecord:identifier];
    if (local && MDBool(local[@"localOnly"])) return;
    if (local && MDLong(local[@"updatedAt"]) >= MDLong(remote[@"updatedAt"])) return;
    if (MDBool(remote[@"deleted"])) {
        if (local && [self.root[@"profiles"] count] > 1) [self removeProfileLocally:identifier];
        return;
    }
    if (!local) {
        [self.root[@"profiles"] addObject:[@{
            @"id": identifier,
            @"name": MDString(remote[@"name"]).length ? MDString(remote[@"name"]) : @"Perfil",
            @"color": @(MDInt(remote[@"color"])),
            @"emoji": MDString(remote[@"emoji"]),
            @"pinHash": MDString(remote[@"pinHash"]),
            @"syncEnabled": @YES,
            @"localOnly": @NO,
            @"readingMode": @"rtl",
            @"updatedAt": @(MDLong(remote[@"updatedAt"]))
        } mutableCopy]];
        return;
    }
    local[@"name"] = MDString(remote[@"name"]).length ? MDString(remote[@"name"]) : local[@"name"];
    local[@"color"] = @(MDInt(remote[@"color"]));
    local[@"emoji"] = MDString(remote[@"emoji"]);
    if (remote[@"pinHash"]) local[@"pinHash"] = MDString(remote[@"pinHash"]);
    local[@"updatedAt"] = @(MDLong(remote[@"updatedAt"]));
}

- (void)mergeRemoteState:(NSDictionary *)state profile:(NSString *)profileID {
    if (![state isKindOfClass:[NSDictionary class]]) return;
    NSMutableDictionary *library = [self bucket:@"library" profile:profileID create:YES];
    for (id item in state[@"library"]) if ([item isKindOfClass:[NSDictionary class]]) [self applyRemoteItem:item into:library];
    NSMutableDictionary *progress = [self bucket:@"progress" profile:profileID create:YES];
    for (id item in state[@"progress"]) if ([item isKindOfClass:[NSDictionary class]]) [self applyRemoteItem:item into:progress];
    NSMutableDictionary *modes = [self bucket:@"modes" profile:profileID create:YES];
    for (id item in state[@"modes"]) if ([item isKindOfClass:[NSDictionary class]]) [self applyRemoteItem:item into:modes];
    for (id item in state[@"settings"]) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSMutableDictionary *settings = [self bucket:@"settings" profile:profileID create:YES];
        [self applyRemoteItem:item into:settings];
        if ([MDString(item[@"id"]) isEqualToString:@"default"] && MDString(item[@"readingMode"]).length) {
            NSMutableDictionary *profile = [self profileRecord:profileID];
            if (MDLong(item[@"updatedAt"]) >= MDLong(profile[@"updatedAt"])) {
                profile[@"readingMode"] = MDString(item[@"readingMode"]);
            }
        }
    }
}

- (NSDictionary *)preferencesForProfile:(NSString *)profileID {
    NSString *pid = profileID.length ? profileID : [self currentProfileID];
    NSMutableDictionary *bucket = [self bucket:@"settings" profile:pid create:YES];
    NSMutableDictionary *item = [bucket[@"default"] isKindOfClass:[NSDictionary class]] ? [bucket[@"default"] mutableCopy] : [NSMutableDictionary dictionary];
    item[@"id"] = @"default";
    if (![item[@"languages"] isKindOfClass:[NSArray class]]) item[@"languages"] = @[@"pt-br"];
    if (![item[@"excludedTags"] isKindOfClass:[NSArray class]]) item[@"excludedTags"] = @[];
    if (!MDString(item[@"quality"]).length) item[@"quality"] = @"saver";
    if (![item[@"ratings"] isKindOfClass:[NSArray class]]) item[@"ratings"] = @[@"safe", @"suggestive", @"erotica"];
    if (!item[@"autoDownload"]) item[@"autoDownload"] = @0;
    if (!item[@"autoDelete"]) item[@"autoDelete"] = @NO;
    if (!item[@"spread"]) item[@"spread"] = @NO;
    bucket[@"default"] = item;
    return item;
}

- (NSMutableDictionary *)preferencesRecord {
    return (NSMutableDictionary *)[self preferencesForProfile:[self currentProfileID]];
}

- (NSArray *)languageList { return [self preferencesRecord][@"languages"]; }
- (NSString *)imageQuality { return MDString([self preferencesRecord][@"quality"]); }
- (NSArray *)contentRatings { return [self preferencesRecord][@"ratings"]; }
- (NSArray *)excludedContentTags { return [self preferencesRecord][@"excludedTags"] ?: @[]; }

- (NSDictionary *)libraryItem:(NSString *)mangaID {
    NSDictionary *item = [self bucket:@"library" profile:[self currentProfileID] create:NO][mangaID];
    if (![item isKindOfClass:[NSDictionary class]] || MDBool(item[@"deleted"])) return nil;
    return item;
}

- (NSArray *)chaptersForManga:(NSString *)mangaID {
    id chapters = [self bucket:@"chapters" profile:[self currentProfileID] create:NO][mangaID];
    return [chapters isKindOfClass:[NSArray class]] ? chapters : @[];
}

- (void)forgetProgressForManga:(NSString *)mangaID {
    if (!mangaID.length) return;
    NSMutableDictionary *bucket = [self progressBucket];
    for (NSString *key in [bucket allKeys]) {
        id raw = bucket[key];
        if (![raw isKindOfClass:[NSDictionary class]]) continue;
        if (![MDString(raw[@"mangaId"]) isEqualToString:mangaID]) continue;
        NSMutableDictionary *item = [raw mutableCopy];
        item[@"deleted"] = @YES;
        item[@"updatedAt"] = @(MDNow());
        bucket[key] = item;
    }
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDLibraryDidChangeNotification object:nil];
}
- (NSInteger)autoDownloadCount { return MDInt([self preferencesRecord][@"autoDownload"]); }
- (BOOL)autoDeleteRead { return MDBool([self preferencesRecord][@"autoDelete"]); }
- (BOOL)spreadEnabled { return MDBool([self preferencesRecord][@"spread"]); }

- (void)updatePreferences:(NSDictionary *)values {
    [self updatePreferences:values forProfile:[self currentProfileID] error:nil];
}

- (void)updatePreferences:(NSDictionary *)values forProfile:(NSString *)profileID {
    [self updatePreferences:values forProfile:profileID error:nil];
}

- (BOOL)updatePreferences:(NSDictionary *)values forProfile:(NSString *)profileID error:(NSString **)error {
    if (!profileID.length) {
        if (error) *error = MDText(@"error.badProfile");
        return NO;
    }
    NSMutableDictionary *clean = [NSMutableDictionary dictionary];
    for (id key in values) {
        id value = values[key];
        if (!value || value == [NSNull null]) continue;
        if ([value isKindOfClass:[NSArray class]]) value = [NSArray arrayWithArray:value];
        else if ([value isKindOfClass:[NSDictionary class]]) value = [NSDictionary dictionaryWithDictionary:value];
        clean[key] = value;
    }
    NSMutableDictionary *item = (NSMutableDictionary *)[self preferencesForProfile:profileID];
    [item addEntriesFromDictionary:clean];
    item[@"id"] = @"default";
    item[@"updatedAt"] = @(MDNow());
    item[@"deleted"] = @NO;
    NSMutableDictionary *bucket = [self bucket:@"settings" profile:profileID create:YES];
    bucket[@"default"] = item;
    if (clean[@"readingMode"]) {
        NSMutableDictionary *profile = [self profileRecord:profileID];
        if (profile) profile[@"readingMode"] = MDString(clean[@"readingMode"]);
    }
    BOOL ok = [self save];
    if (ok && clean[@"quality"]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:MDImageQualityDidChangeNotification object:clean[@"quality"]];
    }
    if (!ok && error) *error = self.lastSaveError ?: MDText(@"error.save");
    NSArray *saved = [self preferencesForProfile:profileID][@"ratings"];
    if (ok && clean[@"ratings"] && ![saved isEqualToArray:clean[@"ratings"]]) {
        ok = NO;
        self.lastSaveError = MDText(@"error.ratingsMismatch");
        if (error) *error = self.lastSaveError;
        NSLog(@"Manga3: ratings written %@ read %@", clean[@"ratings"], saved);
    }
    return ok;
}

- (void)pushProfileIfShared:(NSString *)profileID completion:(void (^)(NSString *error))completion {
    NSMutableDictionary *profile = [self profileRecord:profileID];
    if (!profile || MDBool(profile[@"localOnly"])) {
        if (completion) completion(nil);
        return;
    }
    profile[@"syncEnabled"] = @YES;
    profile[@"updatedAt"] = @(MDNow());
    if (![self save]) {
        if (completion) completion(self.lastSaveError);
        return;
    }
    if (![[APIClient sharedClient] hasServer]) {
        if (completion) completion(nil);
        return;
    }
    [self synchronizeProfile:profileID completion:completion];
}

- (void)setShelf:(NSString *)shelf forManga:(NSString *)mangaID {
    NSMutableDictionary *bucket = [self bucket:@"library" profile:[self currentProfileID] create:NO];
    NSMutableDictionary *item = [bucket[mangaID] isKindOfClass:[NSDictionary class]] ? [bucket[mangaID] mutableCopy] : nil;
    if (!item) return;
    item[@"shelf"] = shelf ?: @"reading";
    item[@"updatedAt"] = @(MDNow());
    bucket[mangaID] = item;
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:MDLibraryDidChangeNotification object:nil];
}

- (NSString *)shelfForManga:(NSString *)mangaID {
    NSString *shelf = MDString([self bucket:@"library" profile:[self currentProfileID] create:NO][mangaID][@"shelf"]);
    return shelf.length ? shelf : @"reading";
}

- (NSDictionary *)nextChapterAfter:(NSString *)chapterID manga:(NSString *)mangaID {
    NSArray *chapters = [self bucket:@"chapters" profile:[self currentProfileID] create:NO][mangaID];
    if (![chapters isKindOfClass:[NSArray class]]) return nil;
    BOOL found = chapterID.length == 0;
    for (id entry in chapters) {
        NSString *identifier = [self chapterIdentifier:entry];
        if (!found) {
            if ([identifier isEqualToString:chapterID]) found = YES;
            continue;
        }
        if ([entry isKindOfClass:[NSDictionary class]] && (MDBool(entry[@"readable"]) || MDInt(entry[@"pages"]) > 0)) return entry;
    }
    return nil;
}

- (void)noteLatestUpdate:(NSDictionary *)update {
    NSString *mangaID = MDString(update[@"mangaId"]);
    NSMutableDictionary *bucket = [self bucket:@"library" profile:[self currentProfileID] create:NO];
    NSMutableDictionary *item = [bucket[mangaID] isKindOfClass:[NSDictionary class]] ? [bucket[mangaID] mutableCopy] : nil;
    if (!item) return;
    NSString *latest = MDString(update[@"chapterId"]);
    item[@"latestChapterId"] = latest;
    item[@"latestChapter"] = MDString(update[@"chapter"]);
    NSString *seen = MDString(item[@"seenChapterId"]);
    item[@"hasNew"] = @(latest.length && ![latest isEqualToString:seen]);
    bucket[mangaID] = item;
    [self save];
}

- (BOOL)mangaHasNewChapter:(NSString *)mangaID {
    return MDBool([self bucket:@"library" profile:[self currentProfileID] create:NO][mangaID][@"hasNew"]);
}

- (void)markMangaSeen:(NSString *)mangaID {
    NSMutableDictionary *bucket = [self bucket:@"library" profile:[self currentProfileID] create:NO];
    NSMutableDictionary *item = [bucket[mangaID] isKindOfClass:[NSDictionary class]] ? [bucket[mangaID] mutableCopy] : nil;
    if (!item) return;
    if (MDString(item[@"latestChapterId"]).length) item[@"seenChapterId"] = item[@"latestChapterId"];
    item[@"hasNew"] = @NO;
    bucket[mangaID] = item;
    [self save];
}

- (NSArray *)readingHistory {
    NSMutableArray *items = [NSMutableArray array];
    for (id item in [self progressBucket].allValues) {
        if ([item isKindOfClass:[NSDictionary class]] && !MDBool(item[@"deleted"])) [items addObject:item];
    }
    NSArray *sorted = [items sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        if (MDLong(a[@"updatedAt"]) > MDLong(b[@"updatedAt"])) return NSOrderedAscending;
        if (MDLong(a[@"updatedAt"]) < MDLong(b[@"updatedAt"])) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    if (sorted.count > 40) return [sorted subarrayWithRange:NSMakeRange(0, 40)];
    return sorted;
}

- (NSString *)pinHashForProfile:(NSString *)profileID {
    return MDString([self profileRecord:profileID][@"pinHash"]);
}

- (void)setPIN:(NSString *)pin forProfile:(NSString *)profileID {
    NSMutableDictionary *profile = [self profileRecord:profileID];
    if (!profile) return;
    profile[@"pinHash"] = pin.length ? MDHashPIN(profileID, pin) : @"";
    profile[@"updatedAt"] = @(MDNow());
    [self save];
}

- (BOOL)profile:(NSString *)profileID acceptsPIN:(NSString *)pin {
    NSString *stored = [self pinHashForProfile:profileID];
    if (!stored.length) return YES;
    return [stored isEqualToString:MDHashPIN(profileID, pin)];
}

@end
