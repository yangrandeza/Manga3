#import <Foundation/Foundation.h>

@interface APIClient : NSObject

+ (instancetype)sharedClient;

+ (NSString *)normalizeServerInput:(NSString *)raw error:(NSString **)error;

- (NSString *)serverURLString;
- (void)setServerURLString:(NSString *)url;
- (NSString *)password;
- (void)setPassword:(NSString *)password;
- (NSString *)language;
- (void)setLanguage:(NSString *)language;
- (NSArray *)selectedTagIDs;
- (void)setSelectedTagIDs:(NSArray *)tagIDs;
- (NSArray *)excludedTagIDs;
- (void)setExcludedTagIDs:(NSArray *)tagIDs;
@property (copy, nonatomic) NSString *searchStatus;
@property (copy, nonatomic) NSString *searchDemographic;
@property (copy, nonatomic) NSString *searchOrder;
@property (copy, nonatomic) NSArray *searchRatings;
- (BOOL)hasServer;
- (NSString *)profileFilterQuery;
- (NSURL *)URLWithPath:(NSString *)path;
- (BOOL)isRemoteImagePath:(NSString *)path;
- (NSMutableURLRequest *)authenticatedRequestWithURL:(NSURL *)url;

- (void)checkHealth:(void (^)(BOOL ok, NSString *message))completion;
- (void)fetchTags:(void (^)(NSArray *tags, NSError *error))completion;
- (void)searchQuery:(NSString *)query
             offset:(NSInteger)offset
              limit:(NSInteger)limit
         completion:(void (^)(NSDictionary *result, NSError *error))completion;
- (void)searchQuery:(NSString *)query
             offset:(NSInteger)offset
              limit:(NSInteger)limit
              order:(NSString *)order
         completion:(void (^)(NSDictionary *result, NSError *error))completion;
- (void)fetchManga:(NSString *)mangaID
        completion:(void (^)(NSDictionary *manga, NSError *error))completion;
- (void)fetchChaptersForManga:(NSString *)mangaID
                       offset:(NSInteger)offset
                        order:(NSString *)order
                   completion:(void (^)(NSDictionary *result, NSError *error))completion;
- (void)fetchPagesForChapter:(NSString *)chapterID
                  completion:(void (^)(NSDictionary *result, NSError *error))completion;
- (void)getJSON:(NSString *)path completion:(void (^)(id object, NSError *error))completion;
- (void)putJSON:(NSDictionary *)body path:(NSString *)path completion:(void (^)(id object, NSError *error))completion;
- (void)deletePath:(NSString *)path completion:(void (^)(id object, NSError *error))completion;

@end
