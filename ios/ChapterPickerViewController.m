#import "MDLocale.h"
#import "ChapterPickerViewController.h"
#import "APIClient.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "MDUI.h"

@interface ChapterPickerViewController ()
@property (copy, nonatomic) NSString *mangaID;
@property (copy, nonatomic) NSString *mangaTitle;
@property (copy, nonatomic) NSString *chapterID;
@property (strong, nonatomic) NSDictionary *manga;
@property (strong, nonatomic) NSMutableArray *chapters;
@property (strong, nonatomic) UIView *header;
@property (nonatomic) BOOL loading;
@property (nonatomic) BOOL hasMore;
@property (nonatomic) NSInteger generation;
@end

@implementation ChapterPickerViewController

- (instancetype)initWithMangaID:(NSString *)mangaID mangaTitle:(NSString *)mangaTitle chapterID:(NSString *)chapterID {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _mangaID = [mangaID copy];
        _mangaTitle = [mangaTitle copy];
        _chapterID = [chapterID copy];
        self.title = MDText(@"detail.chapters");
        _chapters = [NSMutableArray array];
        _hasMore = YES;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.tableView.rowHeight = 64;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.close") style:UIBarButtonItemStylePlain target:self action:@selector(close)];
    NSArray *cached = [[LibraryStore sharedStore] chaptersForManga:self.mangaID];
    if (cached.count) [self.chapters addObjectsFromArray:cached];
    [self buildHeader];
    if ([[APIClient sharedClient] hasServer]) {
        [[APIClient sharedClient] fetchManga:self.mangaID completion:^(NSDictionary *manga, NSError *error) {
            if (manga) {
                self.manga = manga;
                [self buildHeader];
            }
        }];
        [self loadMoreReset:YES];
    } else if (self.chapters.count == 0) {
        self.tableView.backgroundView = [self message:MDText(@"reader.noList")];
    } else {
        self.hasMore = NO;
    }
}

- (void)loadMoreReset:(BOOL)reset {
    if (self.loading && !reset) return;
    if (!reset && !self.hasMore) return;
    if (!reset && self.chapters.count >= 10000) {
        self.hasMore = NO;
        return;
    }
    if (reset) {
        self.generation += 1;
        [self.chapters removeAllObjects];
        self.hasMore = YES;
        [self.tableView reloadData];
    }
    NSInteger generation = self.generation;
    NSInteger offset = self.chapters.count;
    self.loading = YES;
    [self updateFooter];
    if (self.chapters.count == 0) self.tableView.backgroundView = [self message:MDText(@"detail.loadingChapters")];
    [[APIClient sharedClient] fetchChaptersForManga:self.mangaID offset:offset order:@"asc" completion:^(NSDictionary *result, NSError *error) {
        if (generation != self.generation) return;
        self.loading = NO;
        if (error) {
            [self updateFooter];
            if (self.chapters.count == 0) self.tableView.backgroundView = [self message:error.localizedDescription];
            return;
        }
        NSArray *rows = [result[@"chapters"] isKindOfClass:[NSArray class]] ? result[@"chapters"] : @[];
        NSInteger added = [self appendChapters:rows];
        if (self.chapters.count) [[LibraryStore sharedStore] rememberChapters:self.chapters forManga:self.mangaID];
        NSInteger total = MDInt(result[@"total"]);
        self.hasMore = added > 0 && self.chapters.count < 10000 && (total <= 0 || self.chapters.count < total);
        [self updateFooter];
        [self.tableView reloadData];
        if (self.chapters.count == 0) self.tableView.backgroundView = [self message:MDText(@"detail.noChapters")];
        else self.tableView.backgroundView = nil;
    }];
}

- (NSInteger)appendChapters:(NSArray *)rows {
    NSMutableSet *seen = [NSMutableSet set];
    for (id chapter in self.chapters) {
        NSString *identifier = MDString([chapter isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)chapter)[@"id"] : nil);
        if (identifier.length) [seen addObject:identifier];
    }
    NSInteger added = 0;
    for (id chapter in rows) {
        if (![chapter isKindOfClass:[NSDictionary class]]) continue;
        NSString *identifier = MDString(((NSDictionary *)chapter)[@"id"]);
        if (identifier.length && [seen containsObject:identifier]) continue;
        if (identifier.length) [seen addObject:identifier];
        [self.chapters addObject:chapter];
        added += 1;
    }
    return added;
}

- (void)updateFooter {
    if (!(self.loading && self.chapters.count > 0)) {
        self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
        return;
    }
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.tableView.bounds), 44)];
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    spinner.center = CGPointMake(CGRectGetMidX(footer.bounds), 22);
    [spinner startAnimating];
    [footer addSubview:spinner];
    self.tableView.tableFooterView = footer;
}

- (UILabel *)message:(NSString *)text {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = MDSecondaryColor();
    label.numberOfLines = 0;
    return label;
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)buildHeader {
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width < 2) width = 540;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 132)];
    header.backgroundColor = MDBackgroundColor();
    UIImageView *cover = [[UIImageView alloc] initWithFrame:CGRectMake(16, 16, 70, 100)];
    cover.backgroundColor = MDFieldColor();
    cover.contentMode = UIViewContentModeScaleAspectFill;
    cover.clipsToBounds = YES;
    [header addSubview:cover];
    NSString *title = MDString(self.manga[@"title"]);
    if (!title.length) title = self.mangaTitle.length ? self.mangaTitle : MDText(@"mode.manga");
    NSMutableArray *people = [NSMutableArray array];
    for (id name in self.manga[@"authors"]) if (MDString(name).length) [people addObject:MDString(name)];
    for (id name in self.manga[@"artists"]) if (MDString(name).length && ![people containsObject:MDString(name)]) [people addObject:MDString(name)];
    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(100, 16, width - 116, 44)];
    titleLabel.text = title;
    titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    titleLabel.textColor = MDTextColor();
    titleLabel.numberOfLines = 2;
    [header addSubview:titleLabel];
    UILabel *author = [[UILabel alloc] initWithFrame:CGRectMake(100, 60, width - 116, 20)];
    author.text = people.count ? [people componentsJoinedByString:@", "] : @"";
    author.font = [UIFont systemFontOfSize:14];
    author.textColor = MDSecondaryColor();
    [header addSubview:author];
    UIButton *open = [UIButton buttonWithType:UIButtonTypeSystem];
    [open setTitle:MDText(@"reader.openManga") forState:UIControlStateNormal];
    [open setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    open.backgroundColor = [UIColor blackColor];
    open.layer.cornerRadius = 6;
    open.frame = CGRectMake(100, 86, 120, 30);
    [open addTarget:self action:@selector(openDetails) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:open];
    NSString *coverPath = MDString(self.manga[@"cover"]);
    if (!coverPath.length) coverPath = MDString([[LibraryStore sharedStore] libraryItem:self.mangaID][@"cover"]);
    if (coverPath.length) {
        [[ImageLoader sharedLoader] loadPath:coverPath page:NO completion:^(UIImage *image) { cover.image = image; }];
    }
    self.tableView.tableHeaderView = header;
}

- (void)openDetails {
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onOpenDetails) self.onOpenDetails();
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.chapters.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"chapter"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"chapter"];
    MDStyleCell(cell);
    NSDictionary *chapter = self.chapters[indexPath.row];
    NSString *number = MDString(chapter[@"chapter"]);
    NSString *name = MDString(chapter[@"title"]);
    cell.textLabel.text = number.length ? [NSString stringWithFormat:MDText(@"detail.chapterLine"), number, name.length ? [MDText(@"detail.dash") stringByAppendingString:name] : @""] : (name.length ? name : MDText(@"reader.chapter"));
    NSMutableArray *marks = [NSMutableArray array];
    if ([[LibraryStore sharedStore] isChapterRead:MDString(chapter[@"id"])]) [marks addObject:MDText(@"detail.read")];
    if ([[LibraryStore sharedStore] isChapterComplete:MDString(chapter[@"id"])]) [marks addObject:MDText(@"detail.onDevice")];
    if (MDString(chapter[@"language"]).length) [marks addObject:MDString(chapter[@"language"])];
    cell.detailTextLabel.text = [marks componentsJoinedByString:@" · "];
    cell.detailTextLabel.textColor = MDSecondaryColor();
    BOOL current = [MDString(chapter[@"id"]) isEqualToString:self.chapterID];
    cell.accessoryType = current ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryDisclosureIndicator;
    cell.tintColor = [UIColor blackColor];
    cell.backgroundColor = current ? [UIColor colorWithWhite:0.93 alpha:1] : MDCardColor();
    return cell;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.chapters.count > 0 && indexPath.row >= (NSInteger)self.chapters.count - 4) [self loadMoreReset:NO];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *chapter = self.chapters[indexPath.row];
    if (!MDBool(chapter[@"readable"]) && ![[LibraryStore sharedStore] isChapterComplete:MDString(chapter[@"id"])]) return;
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onSelectChapter) self.onSelectChapter(chapter);
    }];
}

@end
