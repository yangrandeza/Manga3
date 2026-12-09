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
@property (strong, nonatomic) NSArray *chapters;
@property (strong, nonatomic) UIView *header;
@end

@implementation ChapterPickerViewController

- (instancetype)initWithMangaID:(NSString *)mangaID mangaTitle:(NSString *)mangaTitle chapterID:(NSString *)chapterID {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _mangaID = [mangaID copy];
        _mangaTitle = [mangaTitle copy];
        _chapterID = [chapterID copy];
        self.title = MDText(@"detail.chapters");
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.tableView.rowHeight = 64;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.close") style:UIBarButtonItemStylePlain target:self action:@selector(close)];
    self.chapters = [[LibraryStore sharedStore] chaptersForManga:self.mangaID];
    [self buildHeader];
    if ([[APIClient sharedClient] hasServer]) {
        [[APIClient sharedClient] fetchManga:self.mangaID completion:^(NSDictionary *manga, NSError *error) {
            if (manga) {
                self.manga = manga;
                [self buildHeader];
            }
        }];
        [[APIClient sharedClient] fetchChaptersForManga:self.mangaID offset:0 order:@"asc" completion:^(NSDictionary *result, NSError *error) {
            NSArray *rows = [result[@"chapters"] isKindOfClass:[NSArray class]] ? result[@"chapters"] : nil;
            if (rows.count) {
                self.chapters = rows;
                [self.tableView reloadData];
            } else if (error && self.chapters.count == 0) {
                self.tableView.backgroundView = [self message:error.localizedDescription];
            }
        }];
    } else if (self.chapters.count == 0) {
        self.tableView.backgroundView = [self message:MDText(@"reader.noList")];
    }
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

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *chapter = self.chapters[indexPath.row];
    if (!MDBool(chapter[@"readable"]) && ![[LibraryStore sharedStore] isChapterComplete:MDString(chapter[@"id"])]) return;
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onSelectChapter) self.onSelectChapter(chapter);
    }];
}

@end
