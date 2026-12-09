#import "MDLocale.h"
#import "MangaDetailViewController.h"
#import "APIClient.h"
#import "DownloadManager.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "MDIcon.h"
#import "MDUI.h"
#import "ReaderViewController.h"

static NSString *MDChapterTitle(NSDictionary *chapter) {
    NSMutableArray *parts = [NSMutableArray array];
    NSString *volume = MDString(chapter[@"volume"]);
    NSString *number = MDString(chapter[@"chapter"]);
    if (volume.length) [parts addObject:[NSString stringWithFormat:MDText(@"detail.volume"), volume]];
    if (number.length) [parts addObject:[NSString stringWithFormat:MDText(@"history.chapter"), number]];
    else [parts addObject:MDText(@"detail.oneshot")];
    NSString *line = [parts componentsJoinedByString:@" · "];
    NSString *title = MDString(chapter[@"title"]);
    if (title.length) line = [NSString stringWithFormat:@"%@ — %@", line, title];
    return line;
}

static NSString *MDChapterDetail(NSDictionary *chapter) {
    if (!MDBool(chapter[@"readable"])) return MDText(@"detail.unavailable");
    NSMutableArray *parts = [NSMutableArray array];
    NSString *group = MDString(chapter[@"group"]);
    if (group.length) [parts addObject:group];
    NSInteger pages = MDInt(chapter[@"pages"]);
    if (pages > 0) [parts addObject:[NSString stringWithFormat:MDText(@"detail.pages"), (long)pages]];
    return [parts componentsJoinedByString:@" · "];
}

@interface MangaDetailViewController ()
@property (copy, nonatomic) NSString *mangaID;
@property (copy, nonatomic) NSString *fallbackTitle;
@property (copy, nonatomic) NSString *order;
@property (strong, nonatomic) NSDictionary *manga;
@property (strong, nonatomic) NSMutableArray *chapters;
@property (strong, nonatomic) UIView *headerView;
@property (strong, nonatomic) UILabel *emptyLabel;
@property (nonatomic) CGFloat headerWidth;
@property (nonatomic) BOOL loadingManga;
@property (nonatomic) BOOL loadingChapters;
@property (nonatomic) BOOL hasMore;
@property (nonatomic) NSInteger chapterGeneration;
@property (nonatomic) BOOL synopsisExpanded;
@end

@implementation MangaDetailViewController

- (instancetype)initWithMangaID:(NSString *)mangaID title:(NSString *)title {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _mangaID = [mangaID copy];
        _fallbackTitle = [title copy];
        _order = @"asc";
        _chapters = [NSMutableArray array];
        _hasMore = YES;
        _headerWidth = -1;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.fallbackTitle.length ? self.fallbackTitle : MDText(@"mode.manga");
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.tableView.backgroundColor = MDBackgroundColor();
    self.tableView.separatorColor = [UIColor colorWithWhite:0.22 alpha:1];
    self.tableView.rowHeight = 64;
    self.tableView.tableFooterView = [[UIView alloc] init];
    self.refreshControl = [[UIRefreshControl alloc] init];
    self.refreshControl.tintColor = MDAccentColor();
    [self.refreshControl addTarget:self action:@selector(refreshAll) forControlEvents:UIControlEventValueChanged];
    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.textColor = MDSecondaryColor();
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.font = [UIFont systemFontOfSize:16];
    [self updateOrderButton];
    [[LibraryStore sharedStore] markMangaSeen:self.mangaID];
    [self loadManga];
    [self loadChaptersReset:YES];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationController.navigationBar.translucent = NO;
    MDStyleNavigationBar(self.navigationController.navigationBar);
    self.navigationController.toolbar.barStyle = UIBarStyleDefault;
    self.navigationController.toolbar.barTintColor = [UIColor whiteColor];
    self.navigationController.toolbar.tintColor = MDAccentColor();
    [self.navigationController setToolbarHidden:NO animated:animated];
    [self updateToolbar];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.navigationController setToolbarHidden:YES animated:animated];
}

- (NSDictionary *)resumeChapter {
    for (NSDictionary *chapter in self.chapters) {
        if (!MDBool(chapter[@"readable"])) continue;
        if (![[LibraryStore sharedStore] isChapterRead:MDString(chapter[@"id"])]) return chapter;
    }
    for (NSDictionary *chapter in self.chapters) {
        if (MDBool(chapter[@"readable"])) return chapter;
    }
    return nil;
}

- (void)updateToolbar {
    BOOL saved = [[LibraryStore sharedStore] isFavourite:self.mangaID];
    UIBarButtonItem *keep = [[UIBarButtonItem alloc] initWithTitle:(saved ? MDText(@"detail.inLibrary") : MDText(@"detail.save")) style:UIBarButtonItemStylePlain target:self action:@selector(toggleFavourite)];
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    BOOL started = NO;
    for (NSDictionary *chapter in self.chapters) {
        NSString *chapterID = MDString(chapter[@"id"]);
        if ([[LibraryStore sharedStore] isChapterRead:chapterID] || [[LibraryStore sharedStore] savedPageForChapter:chapterID] > 0) started = YES;
    }
    UIButton *go = [UIButton buttonWithType:UIButtonTypeSystem];
    [go setTitle:(started ? MDText(@"common.continue") : MDText(@"detail.start")) forState:UIControlStateNormal];
    [go setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    go.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    go.backgroundColor = [UIColor blackColor];
    go.layer.cornerRadius = 8;
    go.frame = CGRectMake(0, 0, 148, 36);
    [go addTarget:self action:@selector(continueReading) forControlEvents:UIControlEventTouchUpInside];
    UIBarButtonItem *resume = [[UIBarButtonItem alloc] initWithCustomView:go];
    UIBarButtonItem *range = [[UIBarButtonItem alloc] initWithTitle:MDText(@"detail.range") style:UIBarButtonItemStylePlain target:self action:@selector(downloadRange)];
    NSString *shelfName = @{@"reading": MDText(@"shelf.reading"), @"want": MDText(@"shelf.want"), @"done": MDText(@"shelf.done"), @"paused": MDText(@"shelf.paused")}[[[LibraryStore sharedStore] shelfForManga:self.mangaID]] ?: MDText(@"shelf.reading");
    UIBarButtonItem *shelf = [[UIBarButtonItem alloc] initWithTitle:shelfName style:UIBarButtonItemStylePlain target:self action:@selector(chooseShelf)];
    self.toolbarItems = @[keep, shelf, flex, resume, flex, range];
}

- (void)chooseShelf {
    if (![[LibraryStore sharedStore] isFavourite:self.mangaID]) {
        [[LibraryStore sharedStore] addManga:self.manga ?: @{@"id": self.mangaID, @"title": self.title ?: @"", @"source": @"mangadex"}];
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"detail.shelf") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSArray *row in @[@[MDText(@"shelf.reading"), @"reading"], @[MDText(@"shelf.want"), @"want"], @[MDText(@"shelf.done"), @"done"], @[MDText(@"shelf.paused"), @"paused"]]) {
        NSString *label = row[0];
        NSString *code = row[1];
        [alert addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[LibraryStore sharedStore] setShelf:code forManga:self.mangaID];
            [self updateToolbar];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.barButtonItem = self.toolbarItems[1];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)continueReading {
    NSDictionary *chapter = [self resumeChapter];
    if (!chapter) return;
    NSInteger start = [[LibraryStore sharedStore] savedPageForChapter:MDString(chapter[@"id"])];
    ReaderViewController *reader = [[ReaderViewController alloc] initWithChapterID:MDString(chapter[@"id"])
                                                                             title:MDChapterTitle(chapter)
                                                                           mangaID:self.mangaID
                                                                        mangaTitle:self.title
                                                                         startPage:start];
    [self.navigationController pushViewController:reader animated:YES];
}

- (void)toggleSynopsis {
    self.synopsisExpanded = !self.synopsisExpanded;
    self.headerWidth = -1;
    [self rebuildHeader];
}

- (void)toggleFavourite {
    if ([[LibraryStore sharedStore] isFavourite:self.mangaID]) [[LibraryStore sharedStore] removeManga:self.mangaID];
    else [[LibraryStore sharedStore] addManga:self.manga ?: @{@"id": self.mangaID, @"title": self.title ?: @""}];
    self.headerWidth = -1;
    [self rebuildHeader];
    [self updateToolbar];
}

- (void)downloadRange {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"detail.downloadRange") message:MDText(@"detail.rangeMessage") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = MDText(@"detail.from");
        field.keyboardType = UIKeyboardTypeDecimalPad;
        field.keyboardAppearance = UIKeyboardAppearanceDark;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = MDText(@"detail.to");
        field.keyboardType = UIKeyboardTypeDecimalPad;
        field.keyboardAppearance = UIKeyboardAppearanceDark;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"detail.download") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        double from = [alert.textFields[0].text doubleValue];
        double to = [alert.textFields[1].text doubleValue];
        if (to < from) { double swap = from; from = to; to = swap; }
        NSMutableArray *picked = [NSMutableArray array];
        for (NSDictionary *chapter in self.chapters) {
            if (!MDBool(chapter[@"readable"])) continue;
            double number = [MDString(chapter[@"chapter"]) doubleValue];
            if (number + 0.001 >= from && number - 0.001 <= to) [picked addObject:chapter];
        }
        [[DownloadManager sharedManager] enqueueChapters:picked mangaID:self.mangaID mangaTitle:self.title];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleDefault;
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    [self rebuildHeader];
}

- (void)updateOrderButton {
    NSString *title = [self.order isEqualToString:@"desc"] ? MDText(@"detail.recent") : MDText(@"detail.oldest");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:title
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(toggleOrder)];
}

- (void)toggleOrder {
    self.order = [self.order isEqualToString:@"asc"] ? @"desc" : @"asc";
    [self updateOrderButton];
    [self loadChaptersReset:YES];
}

- (void)refreshAll {
    self.headerWidth = -1;
    [self loadManga];
    [self loadChaptersReset:YES];
}

- (void)loadManga {
    if (self.loadingManga) return;
    self.loadingManga = YES;
    [[APIClient sharedClient] fetchManga:self.mangaID completion:^(NSDictionary *manga, NSError *error) {
        self.loadingManga = NO;
        [self.refreshControl endRefreshing];
        if (error) {
            if (error.code != 401) MDPresentError(self, error.localizedDescription);
            return;
        }
        self.manga = manga;
        NSString *title = MDString(manga[@"title"]);
        if (title.length) self.title = title;
        self.headerWidth = -1;
        [self rebuildHeader];
    }];
}

- (void)loadChaptersReset:(BOOL)reset {
    if (self.loadingChapters && !reset) return;
    if (!reset && !self.hasMore) return;
    if (!reset && self.chapters.count >= 10000) {
        self.hasMore = NO;
        return;
    }
    if (reset) {
        self.chapterGeneration += 1;
        [self.chapters removeAllObjects];
        self.hasMore = YES;
        [self.tableView reloadData];
    }
    NSInteger generation = self.chapterGeneration;
    NSInteger offset = self.chapters.count;
    self.loadingChapters = YES;
    [self updateChapterFooter];
    if (self.chapters.count == 0) [self updateEmptyState:MDText(@"detail.loadingChapters")];
    [[APIClient sharedClient] fetchChaptersForManga:self.mangaID offset:offset order:self.order completion:^(NSDictionary *result, NSError *error) {
        if (generation != self.chapterGeneration) return;
        self.loadingChapters = NO;
        [self.refreshControl endRefreshing];
        if (error) {
            [self updateChapterFooter];
            if (self.chapters.count == 0) {
                [self updateEmptyState:error.localizedDescription];
                if (error.code != 401) MDPresentError(self, error.localizedDescription);
            }
            return;
        }
        NSArray *rows = [result[@"chapters"] isKindOfClass:[NSArray class]] ? result[@"chapters"] : @[];
        NSInteger added = [self appendChapters:rows];
        [[LibraryStore sharedStore] rememberChapters:self.chapters forManga:self.mangaID];
        NSInteger total = MDInt(result[@"total"]);
        self.hasMore = added > 0 && self.chapters.count < 10000 && (total <= 0 || self.chapters.count < total);
        [self updateChapterFooter];
        [self.tableView reloadData];
        [self updateToolbar];
        [self updateEmptyState:self.chapters.count ? @"" : MDText(@"detail.noChapters")];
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

- (void)updateChapterFooter {
    if (!(self.loadingChapters && self.chapters.count > 0)) {
        self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
        return;
    }
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.tableView.bounds), 44)];
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    spinner.center = CGPointMake(CGRectGetMidX(footer.bounds), 22);
    spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [spinner startAnimating];
    [footer addSubview:spinner];
    self.tableView.tableFooterView = footer;
}

- (void)updateEmptyState:(NSString *)text {
    if (self.chapters.count > 0 || text.length == 0) {
        self.tableView.backgroundView = nil;
        return;
    }
    self.emptyLabel.text = text;
    self.tableView.backgroundView = self.emptyLabel;
}

- (NSString *)metaLine {
    NSMutableArray *parts = [NSMutableArray array];
    NSInteger year = MDInt(self.manga[@"year"]);
    if (year > 0) [parts addObject:[NSString stringWithFormat:@"%ld", (long)year]];
    NSDictionary *statusMap = @{
        @"ongoing": MDText(@"filter.ongoing"),
        @"completed": MDText(@"filter.completed"),
        @"hiatus": MDText(@"filter.hiatus"),
        @"cancelled": MDText(@"filter.cancelled")
    };
    NSString *status = statusMap[MDString(self.manga[@"status"])];
    if (status) [parts addObject:status];
    NSDictionary *ratingMap = @{
        @"safe": MDText(@"rating.safe"),
        @"suggestive": MDText(@"rating.suggestive"),
        @"erotica": MDText(@"rating.erotica"),
        @"pornographic": MDText(@"rating.pornographic")
    };
    NSString *rating = ratingMap[MDString(self.manga[@"contentRating"])];
    if (rating) [parts addObject:rating];
    return [parts componentsJoinedByString:@" · "];
}

- (UILabel *)label:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

- (CGFloat)heightForLabel:(UILabel *)label width:(CGFloat)width {
    if (!label.text.length) return 0;
    CGSize size = [label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    return ceil(size.height);
}

- (void)place:(UILabel *)label x:(CGFloat)x y:(CGFloat *)y width:(CGFloat)width gap:(CGFloat)gap {
    if (!label.text.length) return;
    CGFloat height = [self heightForLabel:label width:width];
    label.frame = CGRectMake(x, *y, width, height);
    *y += height + gap;
}

- (void)rebuildHeader {
    if (!self.manga) return;
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width < 2) return;
    if (self.headerView && fabs(self.headerWidth - width) < 0.5) return;

    NSString *title = MDString(self.manga[@"title"]);
    if (!title.length) title = self.fallbackTitle.length ? self.fallbackTitle : MDText(@"mode.manga");
    NSString *synopsis = MDString(self.manga[@"synopsis"]);
    if (!synopsis.length) synopsis = MDText(@"detail.noSynopsis");
    NSMutableArray *authors = [NSMutableArray array];
    if ([self.manga[@"authors"] isKindOfClass:[NSArray class]]) {
        for (id name in self.manga[@"authors"]) {
            NSString *text = MDString(name);
            if (text.length) [authors addObject:text];
        }
    }
    NSMutableArray *tagNames = [NSMutableArray array];
    if ([self.manga[@"tags"] isKindOfClass:[NSArray class]]) {
        for (id tag in self.manga[@"tags"]) {
            if (![tag isKindOfClass:[NSDictionary class]]) continue;
            NSString *name = MDString(((NSDictionary *)tag)[@"name"]);
            if (name.length) [tagNames addObject:name];
        }
    }

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 10)];
    header.backgroundColor = MDBackgroundColor();
    UIImageView *cover = [[UIImageView alloc] init];
    cover.backgroundColor = [UIColor colorWithWhite:0.9 alpha:1];
    cover.contentMode = UIViewContentModeScaleAspectFill;
    cover.clipsToBounds = YES;

    UILabel *titleLabel = [self label:title font:[UIFont systemFontOfSize:24 weight:UIFontWeightSemibold] color:MDTextColor()];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    UILabel *metaLabel = [self label:[self metaLine] font:[UIFont systemFontOfSize:14] color:MDSecondaryColor()];
    metaLabel.textAlignment = NSTextAlignmentCenter;
    UILabel *authorLabel = [self label:[authors componentsJoinedByString:@", "] font:[UIFont systemFontOfSize:15] color:MDSecondaryColor()];
    authorLabel.textAlignment = NSTextAlignmentCenter;
    UILabel *synopsisLabel = [self label:synopsis font:[UIFont systemFontOfSize:16] color:MDTextColor()];
    if (!self.synopsisExpanded) synopsisLabel.numberOfLines = 4;
    synopsisLabel.userInteractionEnabled = YES;
    [synopsisLabel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleSynopsis)]];

    CGFloat pad = 16;
    CGFloat backdropH = 220;
    UIImageView *backdrop = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, width, backdropH)];
    backdrop.contentMode = UIViewContentModeScaleAspectFill;
    backdrop.clipsToBounds = YES;
    backdrop.backgroundColor = [UIColor colorWithWhite:0.92 alpha:1];
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleLight]];
    blur.frame = backdrop.bounds;
    blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [backdrop addSubview:blur];
    [header addSubview:backdrop];

    CGFloat coverW = width >= 700 ? 180 : 140;
    CGFloat coverH = coverW * 1.45;
    cover.layer.borderWidth = 1;
    cover.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.8].CGColor;
    cover.frame = CGRectMake((width - coverW) / 2.0, 36, coverW, coverH);
    [header addSubview:cover];

    CGFloat textW = width - pad * 2;
    CGFloat y = CGRectGetMaxY(cover.frame) + 14;
    [self place:titleLabel x:pad y:&y width:textW gap:6];
    [self place:authorLabel x:pad y:&y width:textW gap:4];
    [self place:metaLabel x:pad y:&y width:textW gap:12];

    BOOL saved = [[LibraryStore sharedStore] isFavourite:self.mangaID];
    UIButton *save = [UIButton buttonWithType:UIButtonTypeSystem];
    [save setTitle:(saved ? MDText(@"detail.inLibrary") : MDText(@"detail.favorite")) forState:UIControlStateNormal];
    [save setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    save.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    save.backgroundColor = [UIColor blackColor];
    save.layer.cornerRadius = 8;
    CGFloat buttonW = MIN(280, textW);
    save.frame = CGRectMake((width - buttonW) / 2.0, y, buttonW, 40);
    [save addTarget:self action:@selector(toggleFavourite) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:save];
    y = CGRectGetMaxY(save.frame) + 14;

    CGFloat chipX = pad;
    CGFloat chipY = y;
    CGFloat chipH = 0;
    for (NSString *name in tagNames) {
        UILabel *chip = [[UILabel alloc] init];
        chip.text = [NSString stringWithFormat:@"  %@  ", name];
        chip.font = [UIFont systemFontOfSize:13];
        chip.textColor = MDTextColor();
        chip.backgroundColor = [UIColor colorWithWhite:0.93 alpha:1];
        chip.layer.cornerRadius = 12;
        chip.clipsToBounds = YES;
        [chip sizeToFit];
        CGRect chipFrame = chip.frame;
        chipFrame.size.height = 26;
        chipFrame.size.width = MIN(chipFrame.size.width + 8, textW);
        if (chipX + chipFrame.size.width > width - pad) {
            chipX = pad;
            chipY += 32;
        }
        chipFrame.origin = CGPointMake(chipX, chipY);
        chip.frame = chipFrame;
        [header addSubview:chip];
        chipX += chipFrame.size.width + 8;
        chipH = chipY + 26;
    }
    y = (tagNames.count ? chipH : y) + 12;
    [self place:synopsisLabel x:pad y:&y width:textW gap:0];
    CGFloat bottom = y + pad;
    (void)backdropH;
    header.frame = CGRectMake(0, 0, width, bottom);
    self.tableView.tableHeaderView = header;
    self.headerView = header;
    self.headerWidth = width;

    NSString *coverPath = MDString(self.manga[@"cover"]);
    if (coverPath.length) {
        __weak UIImageView *weakCover = cover;
        __weak UIImageView *weakBackdrop = backdrop;
        [[ImageLoader sharedLoader] loadPath:coverPath page:NO completion:^(UIImage *image) {
            weakCover.image = image;
            weakBackdrop.image = image;
        }];
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.chapters.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.chapters.count ? MDText(@"detail.chapters") : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"chapter"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"chapter"];
    }
    NSDictionary *chapter = self.chapters[indexPath.row];
    BOOL readable = MDBool(chapter[@"readable"]);
    BOOL local = [[LibraryStore sharedStore] isChapterComplete:MDString(chapter[@"id"])];
    BOOL read = [[LibraryStore sharedStore] isChapterRead:MDString(chapter[@"id"])];
    cell.textLabel.text = MDChapterTitle(chapter);
    cell.textLabel.numberOfLines = 2;
    cell.textLabel.font = [UIFont systemFontOfSize:16];
    cell.textLabel.textColor = readable ? (read ? MDSecondaryColor() : MDTextColor()) : [UIColor grayColor];
    NSString *detail = MDChapterDetail(chapter);
    if (read) detail = [detail stringByAppendingString:MDText(@"history.read")];
    if (local) detail = [detail stringByAppendingString:MDText(@"chapter.dotDevice")];
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = MDSecondaryColor();
    MDStyleCell(cell);
    cell.selectionStyle = readable ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    if (readable && !local) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setImage:[MDIconImage icon:MDIconDownload pointSize:20] forState:UIControlStateNormal];
        button.tintColor = [UIColor blackColor];
        button.frame = CGRectMake(0, 0, 36, 36);
        button.tag = indexPath.row;
        [button addTarget:self action:@selector(downloadChapter:) forControlEvents:UIControlEventTouchUpInside];
        cell.accessoryView = button;
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        cell.accessoryView = nil;
        cell.accessoryType = local ? UITableViewCellAccessoryCheckmark : (readable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone);
    }
    return cell;
}

- (void)downloadChapter:(UIButton *)button {
    if (button.tag < 0 || button.tag >= (NSInteger)self.chapters.count) return;
    NSDictionary *chapter = self.chapters[button.tag];
    [[DownloadManager sharedManager] enqueueChapters:@[chapter] mangaID:self.mangaID mangaTitle:self.title];
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row >= (NSInteger)self.chapters.count - 4) {
        [self loadChaptersReset:NO];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *chapter = self.chapters[indexPath.row];
    if (!MDBool(chapter[@"readable"])) return;
    NSInteger start = [[LibraryStore sharedStore] savedPageForChapter:MDString(chapter[@"id"])];
    ReaderViewController *reader = [[ReaderViewController alloc] initWithChapterID:MDString(chapter[@"id"])
                                                                             title:MDChapterTitle(chapter)
                                                                           mangaID:self.mangaID
                                                                        mangaTitle:self.title
                                                                         startPage:start];
    [self.navigationController pushViewController:reader animated:YES];
}

- (NSArray *)tableView:(UITableView *)tableView editActionsForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *chapter = self.chapters[indexPath.row];
    if (!MDBool(chapter[@"readable"])) return @[];
    NSString *chapterID = MDString(chapter[@"id"]);
    BOOL read = [[LibraryStore sharedStore] isChapterRead:chapterID];
    UITableViewRowAction *mark = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:(read ? MDText(@"detail.markUnread") : MDText(@"detail.markRead")) handler:^(UITableViewRowAction *action, NSIndexPath *path) {
        [[LibraryStore sharedStore] setChapter:chapter mangaID:self.mangaID read:!read];
        [tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
    }];
    UITableViewRowAction *download = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:MDText(@"detail.download") handler:^(UITableViewRowAction *action, NSIndexPath *path) {
        [[DownloadManager sharedManager] enqueueChapters:@[chapter] mangaID:self.mangaID mangaTitle:self.title];
    }];
    download.backgroundColor = MDAccentColor();
    mark.backgroundColor = [UIColor colorWithWhite:0.28 alpha:1];
    if ([[LibraryStore sharedStore] profileHasChapter:chapterID]) {
        UITableViewRowAction *erase = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleDestructive title:MDText(@"common.delete") handler:^(UITableViewRowAction *action, NSIndexPath *path) {
            [[LibraryStore sharedStore] removeChapter:chapterID forProfile:[[LibraryStore sharedStore] currentProfileID]];
            [[NSNotificationCenter defaultCenter] postNotificationName:MDDownloadDidChangeNotification object:nil];
            [tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
        }];
        return @[erase, download, mark];
    }
    return @[download, mark];
}

@end
