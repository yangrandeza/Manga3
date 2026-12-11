#import "MDLocale.h"
#import "SearchViewController.h"
#import "APIClient.h"
#import "FilterSheetViewController.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "MDUI.h"
#import "MangaDetailViewController.h"
#import "ProfilePickerViewController.h"
#import "TagFilterViewController.h"

static const NSInteger MDPageSize = 24;
static const NSInteger MDResultWindow = 10000;

@interface CoverCell : UICollectionViewCell
@property (strong, nonatomic) UIImageView *coverView;
@property (strong, nonatomic) UILabel *titleLabel;
@property (copy, nonatomic) NSString *coverPath;
@property (strong, nonatomic) MDImageTicket *coverTicket;
@property (nonatomic) NSInteger generation;
- (void)showItem:(NSDictionary *)item;
- (void)dropCover;
@end

@implementation CoverCell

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
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.coverView.frame = self.contentView.bounds;
    CGFloat height = self.contentView.bounds.size.height;
    CGFloat width = self.contentView.bounds.size.width;
    self.titleLabel.frame = CGRectMake(6, height - 36, width - 12, 32);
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
}

- (void)showItem:(NSDictionary *)item {
    self.titleLabel.text = MDString(item[@"title"]);
    NSString *path = MDString(item[@"cover"]);
    [self dropCover];
    self.coverPath = path;
    if (!path.length) return;
    NSInteger generation = ++self.generation;
    __weak CoverCell *weakSelf = self;
    self.coverTicket = [[ImageLoader sharedLoader] loadCoverPath:path maxPixel:320 completion:^(UIImage *image) {
        CoverCell *cell = weakSelf;
        if (!cell || cell.generation != generation) return;
        if (![cell.coverPath isEqualToString:path]) return;
        cell.coverView.image = image;
    }];
}

@end

@interface SectionTitle : UICollectionReusableView
@property (strong, nonatomic) UILabel *label;
@end

@implementation SectionTitle
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _label = [[UILabel alloc] init];
        _label.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
        _label.textColor = MDTextColor();
        [self addSubview:_label];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.label.frame = CGRectInset(self.bounds, 16, 0);
}
@end

@interface PageBar : UICollectionReusableView
@property (strong, nonatomic) UIButton *previousButton;
@property (strong, nonatomic) UIButton *nextButton;
@property (strong, nonatomic) UILabel *label;
@property (strong, nonatomic) UIActivityIndicatorView *spinner;
@end

@implementation PageBar

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor whiteColor];
        UIView *line = [[UIView alloc] init];
        line.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1];
        line.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        line.frame = CGRectMake(12, 0, frame.size.width - 24, 0.5);
        [self addSubview:line];
        _previousButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _nextButton = [UIButton buttonWithType:UIButtonTypeSystem];
        for (UIButton *button in @[_previousButton, _nextButton]) {
            button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
            [button setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
            [button setTitleColor:[UIColor colorWithWhite:0.72 alpha:1] forState:UIControlStateDisabled];
            [self addSubview:button];
        }
        _label = [[UILabel alloc] init];
        _label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _label.textColor = MDTextColor();
        _label.textAlignment = NSTextAlignmentCenter;
        _label.adjustsFontSizeToFitWidth = YES;
        _label.minimumScaleFactor = 0.75;
        [self addSubview:_label];
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _spinner.hidesWhenStopped = YES;
        [self addSubview:_spinner];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    self.previousButton.frame = CGRectMake(4, 0, 108, height);
    self.nextButton.frame = CGRectMake(width - 112, 0, 108, height);
    self.label.frame = CGRectMake(116, 0, width - 232, height);
    self.spinner.center = CGPointMake(124, height / 2.0);
}

@end

@interface SearchViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UISearchBarDelegate, FilterSheetDelegate>
@property (strong, nonatomic) UISearchBar *searchBar;
@property (strong, nonatomic) UIButton *filterButton;
@property (strong, nonatomic) UICollectionView *collectionView;
@property (strong, nonatomic) UILabel *statusLabel;
@property (strong, nonatomic) NSMutableArray *popular;
@property (strong, nonatomic) NSMutableArray *latest;
@property (strong, nonatomic) NSMutableArray *results;
@property (nonatomic) NSInteger generation;
@property (nonatomic) BOOL loadingPopular;
@property (nonatomic) BOOL loadingLatest;
@property (nonatomic) BOOL loadingResults;
@property (nonatomic) NSInteger popularPage;
@property (nonatomic) NSInteger latestPage;
@property (nonatomic) NSInteger resultsPage;
@property (nonatomic) NSInteger popularTotal;
@property (nonatomic) NSInteger latestTotal;
@property (nonatomic) NSInteger resultsTotal;
@end

@implementation SearchViewController

- (instancetype)init {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        self.title = MDText(@"search.discover");
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.search") image:nil tag:3];
        _popular = [NSMutableArray array];
        _latest = [NSMutableArray array];
        _results = [NSMutableArray array];
        _popularPage = 1;
        _latestPage = 1;
        _resultsPage = 1;
    }
    return self;
}

- (BOOL)browsing { return self.searchBar.text.length == 0; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.profile") style:UIBarButtonItemStylePlain target:self action:@selector(switchProfile)];

    self.searchBar = [[UISearchBar alloc] init];
    self.searchBar.placeholder = MDText(@"search.placeholder");
    self.searchBar.delegate = self;
    self.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchBar.returnKeyType = UIReturnKeySearch;
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchBar.keyboardAppearance = UIKeyboardAppearanceDefault;
    [self.view addSubview:self.searchBar];

    self.filterButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.filterButton setTitle:MDText(@"search.filters") forState:UIControlStateNormal];
    self.filterButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [self.filterButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.filterButton.backgroundColor = [UIColor blackColor];
    self.filterButton.layer.cornerRadius = 6;
    [self.filterButton addTarget:self action:@selector(openFilters) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.filterButton];

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.headerReferenceSize = CGSizeMake(100, 36);
    self.collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.collectionView.backgroundColor = MDBackgroundColor();
    self.collectionView.dataSource = self;
    self.collectionView.delegate = self;
    self.collectionView.alwaysBounceVertical = YES;
    self.collectionView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.collectionView registerClass:[CoverCell class] forCellWithReuseIdentifier:@"cover"];
    [self.collectionView registerClass:[SectionTitle class] forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"header"];
    [self.collectionView registerClass:[PageBar class] forSupplementaryViewOfKind:UICollectionElementKindSectionFooter withReuseIdentifier:@"pager"];
    [self.view addSubview:self.collectionView];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.textColor = MDSecondaryColor();
    self.statusLabel.font = [UIFont systemFontOfSize:16];
    self.statusLabel.numberOfLines = 0;
    [self.view addSubview:self.statusLabel];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    CGFloat height = self.view.bounds.size.height;
    self.filterButton.frame = CGRectMake(width - 108, 6, 96, 32);
    self.searchBar.frame = CGRectMake(0, 0, width - 112, 44);
    self.collectionView.frame = CGRectMake(0, 44, width, height - 44);
    self.statusLabel.frame = CGRectMake(24, 96, width - 48, 80);
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    [[ImageLoader sharedLoader] purge];
    for (UICollectionViewCell *cell in self.collectionView.visibleCells) {
        if ([cell isKindOfClass:[CoverCell class]]) [(CoverCell *)cell dropCover];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationController.navigationBar.translucent = NO;
    MDStyleNavigationBar(self.navigationController.navigationBar);
    NSDictionary *profile = [[LibraryStore sharedStore] currentProfile];
    self.navigationItem.rightBarButtonItem.title = MDString(profile[@"name"]).length ? MDString(profile[@"name"]) : MDText(@"common.profile");
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.presentedViewController) return;
    if (self.browsing && self.popular.count == 0 && self.latest.count == 0 && !self.loadingPopular && !self.loadingLatest) [self reloadContent];
}

- (void)switchProfile {
    ProfilePickerViewController *picker = [[ProfilePickerViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)openFilters {
    FilterSheetViewController *sheet = [[FilterSheetViewController alloc] init];
    sheet.delegate = self;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:sheet];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)filterSheetDidChange:(FilterSheetViewController *)sheet {
    [self reloadContent];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    [self reloadContent];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    if (searchText.length == 0) [self reloadContent];
}

- (void)showMessage:(NSString *)text {
    self.statusLabel.hidden = text.length == 0;
    self.statusLabel.text = text;
}

- (NSMutableArray *)bucketForSection:(NSInteger)section browsing:(BOOL)browsing {
    if (!browsing) return self.results;
    return section == 0 ? self.popular : self.latest;
}

- (BOOL)loadingForSection:(NSInteger)section {
    if (!self.browsing) return self.loadingResults;
    return section == 0 ? self.loadingPopular : self.loadingLatest;
}

- (void)setLoading:(BOOL)loading section:(NSInteger)section browsing:(BOOL)browsing {
    if (!browsing) self.loadingResults = loading;
    else if (section == 0) self.loadingPopular = loading;
    else self.loadingLatest = loading;
}

- (NSInteger)pageForSection:(NSInteger)section {
    if (!self.browsing) return self.resultsPage;
    return section == 0 ? self.popularPage : self.latestPage;
}

- (void)setPage:(NSInteger)page section:(NSInteger)section browsing:(BOOL)browsing {
    if (page < 1) page = 1;
    if (!browsing) self.resultsPage = page;
    else if (section == 0) self.popularPage = page;
    else self.latestPage = page;
}

- (NSInteger)totalForSection:(NSInteger)section {
    if (!self.browsing) return self.resultsTotal;
    return section == 0 ? self.popularTotal : self.latestTotal;
}

- (void)setTotal:(NSInteger)total section:(NSInteger)section browsing:(BOOL)browsing {
    if (total < 0) total = 0;
    if (!browsing) self.resultsTotal = total;
    else if (section == 0) self.popularTotal = total;
    else self.latestTotal = total;
}

- (NSInteger)pageCountForTotal:(NSInteger)total {
    if (total < 1) return 1;
    NSInteger capped = total > MDResultWindow ? MDResultWindow : total;
    NSInteger pages = (capped + MDPageSize - 1) / MDPageSize;
    return pages < 1 ? 1 : pages;
}

- (NSInteger)countForSection:(NSInteger)section {
    if (!self.browsing) return self.results.count;
    return section == 0 ? self.popular.count : self.latest.count;
}

- (BOOL)showsPagerForSection:(NSInteger)section {
    return [self totalForSection:section] > 0 || [self countForSection:section] > 0;
}

- (void)scrollGridToTop {
    [self.collectionView setContentOffset:CGPointZero animated:NO];
}

- (void)reloadContent {
    self.title = self.browsing ? MDText(@"search.discover") : MDText(@"tab.search");
    if (![[APIClient sharedClient] hasServer]) {
        [self showMessage:MDText(@"search.needServer")];
        return;
    }
    self.generation += 1;
    [self.results removeAllObjects];
    [self.popular removeAllObjects];
    [self.latest removeAllObjects];
    self.popularPage = 1;
    self.latestPage = 1;
    self.resultsPage = 1;
    self.popularTotal = 0;
    self.latestTotal = 0;
    self.resultsTotal = 0;
    self.loadingPopular = NO;
    self.loadingLatest = NO;
    self.loadingResults = NO;
    [[ImageLoader sharedLoader] purgeCovers];
    [self showMessage:MDText(@"common.loading")];
    [self.collectionView reloadData];
    [self scrollGridToTop];
    if (self.browsing) {
        [self loadSection:0 page:1 scrollTop:NO];
        [self loadSection:1 page:1 scrollTop:NO];
    } else {
        [self loadSection:0 page:1 scrollTop:NO];
    }
}

- (void)loadSection:(NSInteger)section page:(NSInteger)page scrollTop:(BOOL)scrollTop {
    BOOL browsing = self.browsing;
    if (!browsing && section != 0) return;
    if (page < 1) page = 1;
    if ([self loadingForSection:section] && browsing == self.browsing) return;
    NSInteger offset = (page - 1) * MDPageSize;
    if (offset >= MDResultWindow) return;
    NSInteger limit = MDPageSize;
    if (offset + limit > MDResultWindow) limit = MDResultWindow - offset;
    if (limit < 1) return;

    [self setLoading:YES section:section browsing:browsing];
    [self setPage:page section:section browsing:browsing];
    NSMutableArray *bucket = [self bucketForSection:section browsing:browsing];
    [bucket removeAllObjects];
    [[ImageLoader sharedLoader] purgeCovers];
    [self.collectionView reloadData];
    if (scrollTop) [self scrollGridToTop];
    BOOL anything = self.browsing ? (self.popular.count + self.latest.count > 0) : (self.results.count > 0);
    if (!anything) [self showMessage:MDText(@"common.loading")];

    NSInteger generation = self.generation;
    NSString *query = browsing ? @"" : (self.searchBar.text ?: @"");
    NSString *order = nil;
    if (browsing) order = section == 0 ? @"popular" : @"latest";
    else order = [[APIClient sharedClient] searchOrder];

    [[APIClient sharedClient] searchQuery:query offset:offset limit:limit order:order.length ? order : nil completion:^(NSDictionary *result, NSError *error) {
        if (generation != self.generation) return;
        if (self.browsing != browsing) return;
        [self setLoading:NO section:section browsing:browsing];
        if (error) {
            BOOL empty = browsing ? (self.popular.count + self.latest.count == 0) : (self.results.count == 0);
            if (empty) {
                [self showMessage:error.localizedDescription];
                if (error.code != 401) MDPresentError(self, error.localizedDescription);
            }
            [self.collectionView reloadData];
            return;
        }
        NSArray *rows = [result[@"items"] isKindOfClass:[NSArray class]] ? result[@"items"] : @[];
        [bucket removeAllObjects];
        for (id item in rows) {
            if ([item isKindOfClass:[NSDictionary class]]) [bucket addObject:item];
        }
        NSInteger total = MDInt(result[@"total"]);
        if (total < 0) total = 0;
        if (total > MDResultWindow) total = MDResultWindow;
        [self setTotal:total section:section browsing:browsing];
        [self setPage:page section:section browsing:browsing];
        BOOL stillLoading = self.loadingPopular || self.loadingLatest || self.loadingResults;
        BOOL empty = browsing ? (self.popular.count + self.latest.count == 0) : (self.results.count == 0);
        if (!stillLoading) [self showMessage:empty ? MDText(@"search.none") : @""];
        [self.collectionView reloadData];
        if (scrollTop) [self scrollGridToTop];
    }];
}

- (void)goPrevious:(UIButton *)button {
    NSInteger section = button.tag;
    NSInteger page = [self pageForSection:section];
    if (page <= 1 || [self loadingForSection:section]) return;
    [self loadSection:section page:page - 1 scrollTop:YES];
}

- (void)goNext:(UIButton *)button {
    NSInteger section = button.tag;
    if ([self loadingForSection:section]) return;
    NSInteger page = [self pageForSection:section];
    NSInteger pages = [self pageCountForTotal:[self totalForSection:section]];
    if (page >= pages) return;
    [self loadSection:section page:page + 1 scrollTop:YES];
}

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return self.browsing ? 2 : 1;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return [self countForSection:section];
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath {
    if ([kind isEqualToString:UICollectionElementKindSectionFooter]) {
        PageBar *footer = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"pager" forIndexPath:indexPath];
        NSInteger page = [self pageForSection:indexPath.section];
        NSInteger pages = [self pageCountForTotal:[self totalForSection:indexPath.section]];
        if (page < 1) page = 1;
        footer.label.text = [NSString stringWithFormat:MDText(@"pager.page"), (long)page, (long)pages];
        [footer.previousButton setTitle:MDText(@"pager.previous") forState:UIControlStateNormal];
        [footer.nextButton setTitle:MDText(@"pager.next") forState:UIControlStateNormal];
        footer.previousButton.tag = indexPath.section;
        footer.nextButton.tag = indexPath.section;
        [footer.previousButton removeTarget:self action:@selector(goPrevious:) forControlEvents:UIControlEventTouchUpInside];
        [footer.nextButton removeTarget:self action:@selector(goNext:) forControlEvents:UIControlEventTouchUpInside];
        [footer.previousButton addTarget:self action:@selector(goPrevious:) forControlEvents:UIControlEventTouchUpInside];
        [footer.nextButton addTarget:self action:@selector(goNext:) forControlEvents:UIControlEventTouchUpInside];
        BOOL loading = [self loadingForSection:indexPath.section];
        footer.previousButton.enabled = !loading && page > 1;
        footer.nextButton.enabled = !loading && page < pages;
        if (loading) [footer.spinner startAnimating];
        else [footer.spinner stopAnimating];
        return footer;
    }
    SectionTitle *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"header" forIndexPath:indexPath];
    if (!self.browsing) header.label.text = MDText(@"search.results");
    else header.label.text = indexPath.section == 0 ? MDText(@"search.popular") : MDText(@"search.updated");
    return header;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout referenceSizeForFooterInSection:(NSInteger)section {
    if ([self showsPagerForSection:section]) return CGSizeMake(collectionView.bounds.size.width, 52);
    return CGSizeZero;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    CoverCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"cover" forIndexPath:indexPath];
    NSArray *source = self.results;
    if (self.browsing) source = indexPath.section == 0 ? self.popular : self.latest;
    if (indexPath.item < (NSInteger)source.count) [cell showItem:source[indexPath.item]];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSArray *source = self.browsing ? (indexPath.section == 0 ? self.popular : self.latest) : self.results;
    if (indexPath.item >= (NSInteger)source.count) return;
    NSDictionary *item = source[indexPath.item];
    MangaDetailViewController *detail = [[MangaDetailViewController alloc] initWithMangaID:MDString(item[@"id"]) title:MDString(item[@"title"])];
    [self.navigationController pushViewController:detail animated:YES];
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = collectionView.bounds.size.width;
    NSInteger columns = width >= 1000 ? 6 : (width >= 700 ? 4 : 2);
    CGFloat itemWidth = floor((width - 24 - 12 * (columns - 1)) / columns);
    if (itemWidth < 40) itemWidth = 40;
    return CGSizeMake(itemWidth, floor(itemWidth * 1.45));
}

- (UIEdgeInsets)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout insetForSectionAtIndex:(NSInteger)section {
    return UIEdgeInsetsMake(8, 12, 8, 12);
}

- (CGFloat)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout minimumLineSpacingForSectionAtIndex:(NSInteger)section { return 12; }
- (CGFloat)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout minimumInteritemSpacingForSectionAtIndex:(NSInteger)section { return 12; }

@end
