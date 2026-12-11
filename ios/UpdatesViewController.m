#import "MDLocale.h"
#import "UpdatesViewController.h"
#import "APIClient.h"
#import "DownloadManager.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "MDUI.h"
#import "MangaDetailViewController.h"

@interface UpdateCell : UITableViewCell
@property (copy, nonatomic) NSString *coverPath;
@property (strong, nonatomic) MDImageTicket *coverTicket;
@property (nonatomic) NSInteger generation;
@end

@implementation UpdateCell

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.coverTicket cancel];
    self.coverTicket = nil;
    self.coverPath = nil;
    self.generation += 1;
    self.imageView.image = nil;
    self.textLabel.text = nil;
    self.detailTextLabel.text = nil;
}

- (void)showCover:(NSString *)path {
    [self.coverTicket cancel];
    self.coverTicket = nil;
    self.coverPath = path;
    self.imageView.image = nil;
    if (!path.length) return;
    NSInteger generation = ++self.generation;
    __weak UpdateCell *weakSelf = self;
    self.coverTicket = [[ImageLoader sharedLoader] loadCoverPath:path maxPixel:320 completion:^(UIImage *image) {
        UpdateCell *cell = weakSelf;
        if (!cell || cell.generation != generation || !image) return;
        if (![cell.coverPath isEqualToString:path]) return;
        cell.imageView.image = image;
        [cell setNeedsLayout];
    }];
}

@end

@implementation UpdatesViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = MDText(@"tab.updates");
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.updates") image:nil tag:1];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.tableView.separatorColor = [UIColor colorWithWhite:0.88 alpha:1];
    self.tableView.rowHeight = 72;
    self.refreshControl = [[UIRefreshControl alloc] init];
    [self.refreshControl addTarget:self action:@selector(refreshNews) forControlEvents:UIControlEventValueChanged];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDLibraryDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDProfileDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    [[ImageLoader sharedLoader] purge];
    for (UITableViewCell *cell in self.tableView.visibleCells) {
        if ([cell isKindOfClass:[UpdateCell class]]) {
            UpdateCell *row = (UpdateCell *)cell;
            [row.coverTicket cancel];
            row.coverTicket = nil;
            row.imageView.image = nil;
        }
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    MDStyleNavigationBar(self.navigationController.navigationBar);
    [self reload];
    [self refreshNews];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (NSArray *)items {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *manga in [[LibraryStore sharedStore] library]) {
        if ([[LibraryStore sharedStore] mangaHasNewChapter:MDString(manga[@"id"])]) [rows addObject:manga];
    }
    return rows;
}

- (void)reload {
    [self.tableView reloadData];
}

- (void)refreshNews {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSDictionary *manga in [[LibraryStore sharedStore] library]) {
        if (MDString(manga[@"id"]).length) [ids addObject:MDString(manga[@"id"])];
    }
    if (!ids.count || ![[APIClient sharedClient] hasServer]) {
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
        return;
    }
    NSString *langs = [[[LibraryStore sharedStore] languageList] componentsJoinedByString:@","];
    NSString *path = [NSString stringWithFormat:@"/v1/updates?ids=%@&langs=%@&%@", [ids componentsJoinedByString:@","], langs ?: @"pt-br", [[APIClient sharedClient] profileFilterQuery]];
    [[APIClient sharedClient] getJSON:path completion:^(id object, NSError *error) {
        [self.refreshControl endRefreshing];
        if (error) {
            self.tableView.backgroundView = [self note:error.localizedDescription];
            return;
        }
        self.tableView.backgroundView = nil;
        for (id item in [object isKindOfClass:[NSDictionary class]] ? object[@"items"] : nil) {
            if ([item isKindOfClass:[NSDictionary class]]) [[LibraryStore sharedStore] noteLatestUpdate:item];
        }
        [[DownloadManager sharedManager] enqueueSavedIfNeeded];
        [self reload];
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self items].count;
}

- (UILabel *)note:(NSString *)text {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = MDSecondaryColor();
    label.numberOfLines = 0;
    label.font = [UIFont systemFontOfSize:16];
    return label;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [self items].count ? MDText(@"updates.header") : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if ([self items].count) return nil;
    if (![[LibraryStore sharedStore] library].count) return MDText(@"updates.emptyLibrary");
    return MDText(@"updates.empty");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UpdateCell *cell = [tableView dequeueReusableCellWithIdentifier:@"update"];
    if (!cell) cell = [[UpdateCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"update"];
    MDStyleCell(cell);
    NSDictionary *manga = [self items][indexPath.row];
    cell.textLabel.text = MDString(manga[@"title"]);
    NSString *chapter = MDString(manga[@"latestChapter"]);
    cell.detailTextLabel.text = chapter.length ? [NSString stringWithFormat:MDText(@"updates.chapter"), chapter] : MDText(@"updates.newChapter");
    cell.detailTextLabel.textColor = MDSecondaryColor();
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.imageView.backgroundColor = MDFieldColor();
    [cell showCover:MDString(manga[@"cover"])];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *manga = [self items][indexPath.row];
    MangaDetailViewController *detail = [[MangaDetailViewController alloc] initWithMangaID:MDString(manga[@"id"]) title:MDString(manga[@"title"])];
    [self.navigationController pushViewController:detail animated:YES];
}

@end
