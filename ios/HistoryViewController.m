#import "MDLocale.h"
#import "HistoryViewController.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "MDSource.h"
#import "MDUI.h"
#import "MangaDetailViewController.h"
#import "ReaderViewController.h"

@interface HistoryCell : UITableViewCell
@property (copy, nonatomic) NSString *coverPath;
@property (strong, nonatomic) MDImageTicket *coverTicket;
@property (nonatomic) NSInteger generation;
@end

@implementation HistoryCell

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.coverTicket cancel];
    self.coverTicket = nil;
    self.coverPath = nil;
    self.generation += 1;
    self.imageView.image = nil;
    self.textLabel.text = nil;
    self.detailTextLabel.text = nil;
    self.accessoryView = nil;
}

- (void)showCover:(NSString *)path {
    [self.coverTicket cancel];
    self.coverTicket = nil;
    self.coverPath = path;
    self.imageView.image = nil;
    if (!path.length) return;
    NSInteger generation = ++self.generation;
    __weak HistoryCell *weakSelf = self;
    self.coverTicket = [[ImageLoader sharedLoader] loadCoverPath:path maxPixel:320 completion:^(UIImage *image) {
        HistoryCell *cell = weakSelf;
        if (!cell || cell.generation != generation || !image) return;
        if (![cell.coverPath isEqualToString:path]) return;
        cell.imageView.image = image;
        [cell setNeedsLayout];
    }];
}

@end

@implementation HistoryViewController {
    NSArray *_groups;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = MDText(@"tab.history");
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.history") image:nil tag:2];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.tableView.separatorColor = [UIColor colorWithWhite:0.88 alpha:1];
    self.tableView.rowHeight = 76;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDLibraryDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDProfileDidChangeNotification object:nil];
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPress:)];
    [self.tableView addGestureRecognizer:press];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    [[ImageLoader sharedLoader] purge];
    for (UITableViewCell *cell in self.tableView.visibleCells) {
        if ([cell isKindOfClass:[HistoryCell class]]) {
            HistoryCell *row = (HistoryCell *)cell;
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
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (void)reload {
    NSMutableArray *groups = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *item in [[LibraryStore sharedStore] readingHistory]) {
        NSString *mangaID = MDString(item[@"mangaId"]);
        if (!mangaID.length || [seen containsObject:mangaID]) continue;
        [seen addObject:mangaID];
        NSDictionary *library = [[LibraryStore sharedStore] libraryItem:mangaID];
        [groups addObject:@{@"progress": item, @"library": library ?: @{}}];
    }
    _groups = groups;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _groups.count; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _groups.count ? nil : MDText(@"history.empty");
}

- (NSString *)subtitleForProgress:(NSDictionary *)item {
    NSString *chapter = MDString(item[@"chapter"]);
    NSString *line = chapter.length ? [NSString stringWithFormat:MDText(@"history.chapter"), chapter] : MDString(item[@"chapterTitle"]);
    NSInteger page = MDInt(item[@"page"]) + 1;
    NSInteger count = MDInt(item[@"pageCount"]);
    if (count > 0) line = [NSString stringWithFormat:MDText(@"history.page"), line ?: @"", (long)page, (long)count];
    if (MDBool(item[@"read"])) line = [line stringByAppendingString:MDText(@"history.read")];
    return line;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    HistoryCell *cell = [tableView dequeueReusableCellWithIdentifier:@"history"];
    if (!cell) cell = [[HistoryCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"history"];
    MDStyleCell(cell);
    NSDictionary *group = _groups[indexPath.row];
    NSDictionary *progress = group[@"progress"];
    NSDictionary *library = group[@"library"];
    NSString *title = MDString(library[@"title"]);
    if (!title.length) title = MDString(progress[@"mangaTitle"]);
    cell.textLabel.text = title.length ? title : MDText(@"mode.manga");
    cell.detailTextLabel.text = [self subtitleForProgress:progress];
    cell.detailTextLabel.textColor = MDSecondaryColor();
    cell.imageView.backgroundColor = MDFieldColor();
    [cell showCover:MDString(library[@"cover"])];
    UIButton *go = [UIButton buttonWithType:UIButtonTypeSystem];
    [go setTitle:MDText(@"common.continue") forState:UIControlStateNormal];
    [go setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    go.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    go.backgroundColor = [UIColor blackColor];
    go.layer.cornerRadius = 6;
    go.frame = CGRectMake(0, 0, 92, 32);
    go.tag = indexPath.row;
    [go addTarget:self action:@selector(continueGroup:) forControlEvents:UIControlEventTouchUpInside];
    cell.accessoryView = go;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self openDetails:_groups[indexPath.row]];
}

- (void)openDetails:(NSDictionary *)group {
    NSDictionary *progress = group[@"progress"];
    NSDictionary *library = group[@"library"];
    if (library[@"id"] && !MDSourceIsMangaDex(library)) {
        MDPresentError(self, MDText(@"library.unsupported"));
        return;
    }
    NSString *mangaID = MDString(progress[@"mangaId"]);
    if (!mangaID.length) return;
    NSString *title = MDString(library[@"title"]);
    if (!title.length) title = MDString(progress[@"mangaTitle"]);
    MangaDetailViewController *detail = [[MangaDetailViewController alloc] initWithMangaID:mangaID title:title];
    [self.navigationController pushViewController:detail animated:YES];
}

- (void)continueGroup:(UIButton *)button {
    if (button.tag < 0 || button.tag >= (NSInteger)_groups.count) return;
    NSDictionary *progress = _groups[button.tag][@"progress"];
    NSString *chapterID = MDString(progress[@"id"]);
    if (!chapterID.length) return;
    ReaderViewController *reader = [[ReaderViewController alloc] initWithChapterID:chapterID
                                                                             title:MDString(progress[@"chapterTitle"])
                                                                           mangaID:MDString(progress[@"mangaId"])
                                                                        mangaTitle:MDString(progress[@"mangaTitle"])
                                                                         startPage:MDInt(progress[@"page"])];
    [self.navigationController pushViewController:reader animated:YES];
}

- (void)longPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:[gesture locationInView:self.tableView]];
    if (!indexPath || indexPath.row >= (NSInteger)_groups.count) return;
    NSDictionary *group = _groups[indexPath.row];
    NSDictionary *progress = group[@"progress"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDString(progress[@"mangaTitle"]) message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"history.open") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self openDetails:group];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.continue") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIButton *fake = [UIButton buttonWithType:UIButtonTypeSystem];
        fake.tag = indexPath.row;
        [self continueGroup:fake];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"history.forget") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [[LibraryStore sharedStore] forgetProgressForManga:MDString(progress[@"mangaId"])];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = self.tableView;
    alert.popoverPresentationController.sourceRect = [self.tableView rectForRowAtIndexPath:indexPath];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
