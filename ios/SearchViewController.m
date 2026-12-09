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

@interface CoverCell : UICollectionViewCell
@property (strong, nonatomic) UIImageView *coverView;
@property (strong, nonatomic) UILabel *titleLabel;
@property (nonatomic) NSInteger generation;
- (void)showItem:(NSDictionary *)item;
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

- (void)prepareForReuse {
    [super prepareForReuse];
    self.generation += 1;
    self.coverView.image = nil;
    self.titleLabel.text = nil;
}

- (void)showItem:(NSDictionary *)item {
    self.titleLabel.text = MDString(item[@"title"]);
    NSString *path = MDString(item[@"cover"]);
    NSInteger generation = ++self.generation;
    __weak CoverCell *weakSelf = self;
    [[ImageLoader sharedLoader] loadPath:path page:NO completion:^(UIImage *image) {
        CoverCell *cell = weakSelf;
        if (!cell || cell.generation != generation) return;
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

@interface SearchViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UISearchBarDelegate, FilterSheetDelegate>
@property (strong, nonatomic) UISearchBar *searchBar;
@property (strong, nonatomic) UIButton *filterButton;
@property (strong, nonatomic) UICollectionView *collectionView;
@property (strong, nonatomic) UILabel *statusLabel;
@property (strong, nonatomic) NSMutableArray *popular;
@property (strong, nonatomic) NSMutableArray *latest;
@property (strong, nonatomic) NSMutableArray *results;
@property (nonatomic) BOOL loading;
@property (nonatomic) NSInteger generation;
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
    if (self.browsing && self.popular.count == 0 && self.latest.count == 0 && !self.loading) [self reloadContent];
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

- (void)reloadContent {
    self.title = self.browsing ? MDText(@"search.discover") : MDText(@"tab.search");
    if (![[APIClient sharedClient] hasServer]) {
        [self showMessage:MDText(@"search.needServer")];
        return;
    }
    self.generation += 1;
    NSInteger generation = self.generation;
    self.loading = YES;
    [self showMessage:MDText(@"common.loading")];
    if (self.browsing) {
        [self.results removeAllObjects];
        [self loadOrder:@"popular" into:self.popular generation:generation];
        [self loadOrder:@"latest" into:self.latest generation:generation];
    } else {
        [self.popular removeAllObjects];
        [self.latest removeAllObjects];
        [self loadOrder:nil into:self.results generation:generation];
    }
}

- (void)loadOrder:(NSString *)order into:(NSMutableArray *)bucket generation:(NSInteger)generation {
    NSString *query = self.browsing ? @"" : (self.searchBar.text ?: @"");
    [[APIClient sharedClient] searchQuery:query offset:0 limit:24 order:order completion:^(NSDictionary *result, NSError *error) {
        if (generation != self.generation) return;
        self.loading = NO;
        if (error) {
            [self showMessage:error.localizedDescription];
            if (error.code != 401) MDPresentError(self, error.localizedDescription);
            [self.collectionView reloadData];
            return;
        }
        NSArray *rows = [result[@"items"] isKindOfClass:[NSArray class]] ? result[@"items"] : @[];
        [bucket removeAllObjects];
        [bucket addObjectsFromArray:rows];
        BOOL empty = self.browsing ? (self.popular.count + self.latest.count == 0) : (self.results.count == 0);
        [self showMessage:empty ? MDText(@"search.none") : @""];
        [self.collectionView reloadData];
    }];
}

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return self.browsing ? 2 : 1;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    if (!self.browsing) return self.results.count;
    return section == 0 ? self.popular.count : self.latest.count;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath {
    SectionTitle *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"header" forIndexPath:indexPath];
    if (!self.browsing) header.label.text = MDText(@"search.results");
    else header.label.text = indexPath.section == 0 ? MDText(@"search.popular") : MDText(@"search.updated");
    return header;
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
    return UIEdgeInsetsMake(8, 12, 20, 12);
}

- (CGFloat)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout minimumLineSpacingForSectionAtIndex:(NSInteger)section { return 12; }
- (CGFloat)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout minimumInteritemSpacingForSectionAtIndex:(NSInteger)section { return 12; }

@end
