#import <Foundation/Foundation.h>

extern NSString * const MDAppLanguageDidChangeNotification;
extern NSString * const MDProfileDidChangeNotification;
extern NSString * const MDLibraryDidChangeNotification;
extern NSString * const MDDownloadDidChangeNotification;
extern NSString * const MDImageQualityDidChangeNotification;

@interface LibraryStore : NSObject

+ (instancetype)sharedStore;

- (NSArray *)profiles;
- (NSDictionary *)currentProfile;
- (NSString *)currentProfileID;
- (void)setCurrentProfileID:(NSString *)profileID;
- (NSString *)addProfileNamed:(NSString *)name emoji:(NSString *)emoji localOnly:(BOOL)localOnly;
- (void)updateProfile:(NSString *)profileID name:(NSString *)name emoji:(NSString *)emoji localOnly:(BOOL)localOnly;
- (void)setSyncEnabled:(BOOL)enabled;
- (BOOL)deleteProfile:(NSString *)profileID;

- (NSArray *)library;
- (BOOL)isFavourite:(NSString *)mangaID;
- (void)addManga:(NSDictionary *)manga;
- (void)removeManga:(NSString *)mangaID;

- (NSString *)readingModeForManga:(NSString *)mangaID;
- (void)setReadingMode:(NSString *)mode forManga:(NSString *)mangaID;
- (void)clearReadingModeForManga:(NSString *)mangaID;
- (void)setDefaultReadingMode:(NSString *)mode;
- (void)setColor:(NSInteger)color forProfile:(NSString *)profileID;

- (void)rememberChapters:(NSArray *)chapters forManga:(NSString *)mangaID;
- (void)saveProgressForChapter:(NSDictionary *)chapter mangaID:(NSString *)mangaID mangaTitle:(NSString *)mangaTitle page:(NSInteger)page pageCount:(NSInteger)pageCount finished:(BOOL)finished;
- (void)setChapter:(NSDictionary *)chapter mangaID:(NSString *)mangaID read:(BOOL)read;
- (BOOL)isChapterRead:(NSString *)chapterID;
- (NSInteger)savedPageForChapter:(NSString *)chapterID;
- (NSInteger)unreadCountForManga:(NSString *)mangaID;
- (NSDictionary *)continueReading;

- (NSString *)fileForChapter:(NSString *)chapterID page:(NSInteger)index;
- (BOOL)isChapterComplete:(NSString *)chapterID;
- (BOOL)useDownloadedChapter:(NSString *)chapterID;
- (BOOL)profileHasChapter:(NSString *)chapterID;
- (void)notePageFileForChapter:(NSString *)chapterID mangaID:(NSString *)mangaID title:(NSString *)title pageCount:(NSInteger)pageCount profile:(NSString *)profileID;
- (void)finishChapter:(NSString *)chapterID forProfile:(NSString *)profileID;
- (void)removeChapter:(NSString *)chapterID forProfile:(NSString *)profileID;
- (void)removeMangaDownloads:(NSString *)mangaID forProfile:(NSString *)profileID;
- (void)removeAllDownloadsForProfile:(NSString *)profileID;
- (unsigned long long)totalDownloadBytes;
- (unsigned long long)downloadBytesForProfile:(NSString *)profileID;
- (NSArray *)downloadedChaptersForManga:(NSString *)mangaID;

- (NSArray *)downloadQueue;
- (void)setDownloadQueue:(NSArray *)queue;

- (void)synchronizeWithCompletion:(void (^)(NSString *error))completion;
- (void)synchronizeProfile:(NSString *)profileID completion:(void (^)(NSString *error))completion;
- (NSArray *)languageList;
- (NSString *)imageQuality;
- (NSArray *)contentRatings;
- (NSArray *)excludedContentTags;
- (NSDictionary *)libraryItem:(NSString *)mangaID;
- (NSArray *)chaptersForManga:(NSString *)mangaID;
- (void)forgetProgressForManga:(NSString *)mangaID;
- (NSInteger)autoDownloadCount;
- (BOOL)autoDeleteRead;
- (BOOL)spreadEnabled;
- (NSDictionary *)preferencesForProfile:(NSString *)profileID;
- (void)updatePreferences:(NSDictionary *)values;
- (BOOL)updatePreferences:(NSDictionary *)values forProfile:(NSString *)profileID error:(NSString **)error;
- (void)updatePreferences:(NSDictionary *)values forProfile:(NSString *)profileID;
- (void)pushProfileIfShared:(NSString *)profileID completion:(void (^)(NSString *error))completion;
- (void)flushProfileDeletions;
- (NSString *)appLanguageSetting;
- (void)setAppLanguageSetting:(NSString *)setting;
- (NSString *)resolvedAppLanguage;
- (void)setShelf:(NSString *)shelf forManga:(NSString *)mangaID;
- (NSString *)shelfForManga:(NSString *)mangaID;
- (NSDictionary *)nextChapterAfter:(NSString *)chapterID manga:(NSString *)mangaID;
- (void)noteLatestUpdate:(NSDictionary *)update;
- (BOOL)mangaHasNewChapter:(NSString *)mangaID;
- (void)markMangaSeen:(NSString *)mangaID;
- (NSArray *)readingHistory;
- (void)setPIN:(NSString *)pin forProfile:(NSString *)profileID;
- (BOOL)profile:(NSString *)profileID acceptsPIN:(NSString *)pin;
- (NSString *)pinHashForProfile:(NSString *)profileID;

@end
