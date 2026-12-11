#import "MDLocale.h"
#import "LibraryViewController.h"
#import "APIClient.h"
#import "DownloadManager.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "MDSource.h"
#import "MDUI.h"
#import "MangaDetailViewController.h"
#import "ProfilePickerViewController.h"
#import "ReaderViewController.h"

@interface ShelfCoverCell : UICollectionViewCell
@property (strong, nonatomic) UIImageView *coverView;
@property (strong, nonatomic) UILabel *titleLabel;
@property (strong, nonatomic) UILabel *badgeLabel;
@property (copy, nonatomic) NSString *coverPath;
@property (strong, nonatomic) MDImageTicket *coverTicket;
@property (nonatomic) NSInteger generation;
- (void)showManga:(NSDictionary *)manga;
- (void)dropCover;
@end

@implementation ShelfCoverCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = MDCardColor();
        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = MDFieldColor();
        [self.contentView addSubview:_coverView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont boldSystemFontOfSize:12];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.numberOfLines = 2;
        _titleLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        [self.contentView addSubview:_titleLabel];
        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.font = [UIFont boldSystemFontOfSize:12];
        _badgeLabel.textColor = [UIColor whiteColor];
        _badgeLabel.backgroundColor = [UIColor blackColor];
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _badgeLabel.clipsToBounds = YES;
        [self.contentView addSubview:_badgeLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    CGFloat height = self.contentView.bounds.size.height;
    self.coverView.frame = self.contentView.bounds;
    self.titleLabel.frame = CGRectMake(6, height - 36, width - 12, 32);
    CGSize badge = [self.badgeLabel sizeThatFits:CGSizeMake(80, 22)];
    CGFloat badgeW = MAX(badge.width + 12, 22);
    self.badgeLabel.frame = CGRectMake(width - badgeW - 6, 6, badgeW, 22);
    self.badgeLabel.layer.cornerRadius = 11;
}

- (void)dropCover {
    [self.coverTicket cancel];
    self.coverTicket = nil;
    self.coverPath = nil;
    self.generation += 1;
    self.coverView.image = nil;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self dropCover];
    self.titleLabel.text = nil;
    self.badgeLabel.hidden = YES;
}

- (void)showManga:(NSDictionary *)manga {
    self.titleLabel.text = MDString(manga[@"title"]);
    NSInteger unread = [[LibraryStore sharedStore] unreadCountForManga:MDString(manga[@"id"])];
    BOOL fresh = [[LibraryStore sharedStore] mangaHasNewChapter:MDString(manga[@"id"])];
    if (unread > 0) {
        self.badgeLabel.hidden = NO;
        self.badgeLabel.text = unread > 99 ? @"99+" : [NSString stringWithFormat:@"%ld", (long)unread];
    } else if (fresh) {
        self.badgeLabel.hidden = NO;
        self.badgeLabel.text = @"novo";
    } else {
        self.badgeLabel.hidden = YES;
        self.badgeLabel.text = nil;
    }
    [self setNeedsLayout];
    NSString *path = MDString(manga[@"cover"]);
    [self dropCover];
    self.coverPath = path;
    if (!path.length) return;
    NSInteger generation = ++self.generation;
    __weak ShelfCoverCell *weakSelf = self;
    self.coverTicket = [[ImageLoader sharedLoader] loadCoverPath:path maxPixel:320 completion:^(UIImage *image) {
        ShelfCoverCell *cell = weakSelf;
        if (!cell || cell.generation != generation || !image) return;
        if (![cell.coverPath isEqualToString:path]) return;
        cell.coverView.image = image;
    }];
}

@end

@interface LibraryViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (strong, nonatomic) UIButton *continueButton;
@property (strong, nonatomic) NSDictionary *resumeItem;
@property (strong, nonatomic) UISegmentedControl *shelves;
@property (strong, nonatomic) UICollectionView *collectionView;
@property (strong, nonatomic) UILabel *emptyLabel;
@property (strong, nonatomic) UILabel *downloadLabel;
@property (strong, nonatomic) NSArray *entries;
@property (copy, nonatomic) NSString *shelfFilter;
@property (copy, nonatomic) NSString *sortKey;
@end

@implementation LibraryViewController

- (instancetype)init {
    self = [super init];
    if (self) {
        self.title = MDText(@"tab.library");
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.library") image:nil tag:0];
        self.sortKey = @"recent";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.continueButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.continueButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.continueButton.backgroundColor = [UIColor blackColor];
    self.continueButton.layer.cornerRadius = 8;
    self.continueButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    self.continueButton.hidden = YES;
    [self.continueButton addTarget:self action:@selector(continueReading) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.continueButton];
    self.shelves = [[UISegmentedControl alloc] initWithItems:@[MDText(@"common.all"), MDText(@"shelf.reading"), MDText(@"shelf.want"), MDText(@"shelf.done"), MDText(@"shelf.paused")]];
    self.shelves.selectedSegmentIndex = 0;
    self.shelves.tintColor = [UIColor blackColor];
    [self.shelves addTarget:self action:@selector(shelfChanged) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.shelves];

    self.downloadLabel = [[UILabel alloc] init];
    self.downloadLabel.font = [UIFont systemFontOfSize:13];
    self.downloadLabel.textColor = MDSecondaryColor();
    self.downloadLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:self.downloadLabel];

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 12;
    layout.minimumLineSpacing = 12;
    layout.sectionInset = UIEdgeInsetsMake(12, 16, 24, 16);
    self.collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.collectionView.backgroundColor = MDBackgroundColor();
    self.collectionView.dataSource = self;
    self.collectionView.delegate = self;
    self.collectionView.alwaysBounceVertical = YES;
    [self.collectionView registerClass:[ShelfCoverCell class] forCellWithReuseIdentifier:@"cover"];
    [self.view addSubview:self.collectionView];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.text = MDText(@"library.empty");
    self.emptyLabel.textColor = MDSecondaryColor();
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.hidden = YES;
    [self.view addSubview:self.emptyLabel];

    UIRefreshControl *refresh = [[UIRefreshControl alloc] init];
    [refresh addTarget:self action:@selector(refreshNews) forControlEvents:UIControlEventValueChanged];
    [self.collectionView addSubview:refresh];
    self.collectionView.alwaysBounceVertical = YES;

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.profile") style:UIBarButtonItemStylePlain target:self action:@selector(switchProfile)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.order") style:UIBarButtonItemStylePlain target:self action:@selector(sortOptions)];
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPress:)];
    [self.collectionView addGestureRecognizer:press];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDLibraryDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDDownloadDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDDownloadProgressNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDProfileDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    [[ImageLoader sharedLoader] purge];
    for (UICollectionViewCell *cell in self.collectionView.visibleCells) {
        if ([cell isKindOfClass:[ShelfCoverCell class]]) [(ShelfCoverCell *)cell dropCover];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    CGFloat height = self.view.bounds.size.height;
    BOOL resume = self.resumeItem != nil;
    self.continueButton.hidden = !resume;
    self.continueButton.frame = CGRectMake(16, 8, width - 32, resume ? 36 : 0);
    CGFloat shelfY = resume ? 52 : 8;
    self.shelves.frame = CGRectMake(16, shelfY, width - 32, 32);
    BOOL downloading = self.downloadLabel.text.length > 0;
    self.downloadLabel.frame = CGRectMake(16, shelfY + 36, width - 32, downloading ? 18 : 0);
    CGFloat top = shelfY + 40 + (downloading ? 18 : 0);
    self.collectionView.frame = CGRectMake(0, top, width, height - top);
    self.emptyLabel.frame = CGRectMake(24, top + 40, width - 48, 60);
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    MDStyleNavigationBar(self.navigationController.navigationBar);
    NSDictionary *profile = [[LibraryStore sharedStore] currentProfile];
    self.navigationItem.leftBarButtonItem.title = MDString(profile[@"name"]).length ? MDString(profile[@"name"]) : MDText(@"common.profile");
    [self reload];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self refreshNews];
}

- (void)shelfChanged {
    NSArray *codes = @[@"", @"reading", @"want", @"done", @"paused"];
    NSInteger index = self.shelves.selectedSegmentIndex;
    self.shelfFilter = (index >= 0 && index < (NSInteger)codes.count) ? codes[index] : @"";
    [self reload];
}

- (void)sortOptions {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"common.order") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"library.sortRecent") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { self.sortKey = @"recent"; [self reload]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.name") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { self.sortKey = @"name"; [self reload]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"library.sortUnread") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { self.sortKey = @"unread"; [self reload]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"library.sortUpdated") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { self.sortKey = @"updated"; [self reload]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)refreshNews {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSDictionary *manga in [[LibraryStore sharedStore] library]) {
        if (MDString(manga[@"id"]).length) [ids addObject:MDString(manga[@"id"])];
    }
    UIRefreshControl *refresh = nil;
    for (UIView *view in self.collectionView.subviews) {
        if ([view isKindOfClass:[UIRefreshControl class]]) refresh = (UIRefreshControl *)view;
    }
    if (!ids.count || ![[APIClient sharedClient] hasServer]) {
        [refresh endRefreshing];
        return;
    }
    NSString *langs = [[[LibraryStore sharedStore] languageList] componentsJoinedByString:@","];
    NSString *path = [NSString stringWithFormat:@"/v1/updates?ids=%@&langs=%@&%@", [ids componentsJoinedByString:@","], langs ?: @"pt-br", [[APIClient sharedClient] profileFilterQuery]];
    [[APIClient sharedClient] getJSON:path completion:^(id object, NSError *error) {
        [refresh endRefreshing];
        if (error) return;
        for (id item in [object isKindOfClass:[NSDictionary class]] ? object[@"items"] : nil) {
            if ([item isKindOfClass:[NSDictionary class]]) [[LibraryStore sharedStore] noteLatestUpdate:item];
        }
        [[DownloadManager sharedManager] enqueueSavedIfNeeded];
        [self reload];
    }];
}

- (void)reload {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *manga in [[LibraryStore sharedStore] library]) {
        NSString *shelf = [[LibraryStore sharedStore] shelfForManga:MDString(manga[@"id"])];
        if (self.shelfFilter.length && ![shelf isEqualToString:self.shelfFilter]) continue;
        [rows addObject:manga];
    }
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        if ([self.sortKey isEqualToString:@"name"]) return [MDString(a[@"title"]) localizedCaseInsensitiveCompare:MDString(b[@"title"])];
        if ([self.sortKey isEqualToString:@"unread"]) {
            NSInteger ua = [[LibraryStore sharedStore] unreadCountForManga:MDString(a[@"id"])];
            NSInteger ub = [[LibraryStore sharedStore] unreadCountForManga:MDString(b[@"id"])];
            if (ua == ub) return NSOrderedSame;
            return ua > ub ? NSOrderedAscending : NSOrderedDescending;
        }
        long long da = MDLong(a[@"updatedAt"]);
        long long db = MDLong(b[@"updatedAt"]);
        if (da == db) return NSOrderedSame;
        return da > db ? NSOrderedAscending : NSOrderedDescending;
    }];
    self.entries = rows;
    self.resumeItem = [[LibraryStore sharedStore] continueReading];
    if (self.resumeItem) {
        NSString *title = MDString(self.resumeItem[@"mangaTitle"]);
        NSString *chapter = MDString(self.resumeItem[@"chapter"]);
        NSString *line = chapter.length ? [NSString stringWithFormat:MDText(@"library.continueChapter"), title, chapter] : [NSString stringWithFormat:MDText(@"library.continue"), title];
        [self.continueButton setTitle:line forState:UIControlStateNormal];
    }
    NSDictionary *progress = [[DownloadManager sharedManager] progress];
    if (progress) {
        self.downloadLabel.text = [NSString stringWithFormat:MDText(@"library.downloading"), MDString(progress[@"title"]), (long)MDInt(progress[@"done"]), (long)MDInt(progress[@"total"])];
    } else {
        self.downloadLabel.text = nil;
    }
    self.emptyLabel.hidden = rows.count > 0;
    [self.view setNeedsLayout];
    [self.collectionView reloadData];
}

- (void)switchProfile {
    ProfilePickerViewController *picker = [[ProfilePickerViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (scrollView.contentOffset.y < -60) [self refreshNews];
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.entries.count;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = collectionView.bounds.size.width;
    NSInteger columns = width >= 900 ? 6 : (width >= 700 ? 5 : 3);
    CGFloat item = floor((width - 32 - (columns - 1) * 12) / columns);
    return CGSizeMake(MAX(item, 80), floor(item * 1.45));
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    ShelfCoverCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"cover" forIndexPath:indexPath];
    [cell showManga:self.entries[indexPath.item]];
    return cell;
}

- (void)continueReading {
    if (!self.resumeItem) return;
    ReaderViewController *reader = [[ReaderViewController alloc] initWithChapterID:MDString(self.resumeItem[@"id"])
                                                                             title:MDString(self.resumeItem[@"chapterTitle"])
                                                                           mangaID:MDString(self.resumeItem[@"mangaId"])
                                                                        mangaTitle:MDString(self.resumeItem[@"mangaTitle"])
                                                                         startPage:MDInt(self.resumeItem[@"page"])];
    [self.navigationController pushViewController:reader animated:YES];
}

- (void)openManga:(NSDictionary *)manga {
    if (!MDSourceIsMangaDex(manga)) {
        MDPresentError(self, MDText(@"library.unsupported"));
        return;
    }
    MangaDetailViewController *detail = [[MangaDetailViewController alloc] initWithMangaID:MDString(manga[@"id"]) title:MDString(manga[@"title"])];
    [self.navigationController pushViewController:detail animated:YES];
}

- (void)longPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *indexPath = [self.collectionView indexPathForItemAtPoint:[gesture locationInView:self.collectionView]];
    if (!indexPath || indexPath.item >= (NSInteger)self.entries.count) return;
    NSDictionary *manga = self.entries[indexPath.item];
    NSString *mangaID = MDString(manga[@"id"]);
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDString(manga[@"title"]) message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSArray *shelf in @[@[MDText(@"shelf.reading"), @"reading"], @[MDText(@"shelf.want"), @"want"], @[MDText(@"shelf.done"), @"done"], @[MDText(@"shelf.paused"), @"paused"]]) {
        NSString *label = shelf[0];
        NSString *code = shelf[1];
        [alert addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[LibraryStore sharedStore] setShelf:code forManga:mangaID];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"library.remove") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [[LibraryStore sharedStore] removeManga:mangaID];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"library.deleteFiles") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [[LibraryStore sharedStore] removeMangaDownloads:mangaID forProfile:[[LibraryStore sharedStore] currentProfileID]];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    UICollectionViewCell *cell = [self.collectionView cellForItemAtIndexPath:indexPath];
    alert.popoverPresentationController.sourceView = cell ?: self.view;
    alert.popoverPresentationController.sourceRect = cell ? cell.bounds : CGRectMake(self.view.bounds.size.width / 2.0, 80, 1, 1);
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [self openManga:self.entries[indexPath.item]];
}

@end
