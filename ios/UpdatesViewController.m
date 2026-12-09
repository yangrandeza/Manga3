#import "MDLocale.h"
#import "UpdatesViewController.h"
#import "APIClient.h"
#import "DownloadManager.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "MDUI.h"
#import "MangaDetailViewController.h"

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
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"update"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"update"];
    MDStyleCell(cell);
    NSDictionary *manga = [self items][indexPath.row];
    cell.textLabel.text = MDString(manga[@"title"]);
    NSString *chapter = MDString(manga[@"latestChapter"]);
    cell.detailTextLabel.text = chapter.length ? [NSString stringWithFormat:MDText(@"updates.chapter"), chapter] : MDText(@"updates.newChapter");
    cell.detailTextLabel.textColor = MDSecondaryColor();
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.imageView.image = nil;
    cell.imageView.backgroundColor = MDFieldColor();
    NSString *cover = MDString(manga[@"cover"]);
    if (cover.length) {
        [[ImageLoader sharedLoader] loadPath:cover page:NO completion:^(UIImage *image) {
            if (image && [[tableView indexPathForCell:cell] isEqual:indexPath]) {
                cell.imageView.image = image;
                [cell setNeedsLayout];
            }
        }];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *manga = [self items][indexPath.row];
    MangaDetailViewController *detail = [[MangaDetailViewController alloc] initWithMangaID:MDString(manga[@"id"]) title:MDString(manga[@"title"])];
    [self.navigationController pushViewController:detail animated:YES];
}

@end
