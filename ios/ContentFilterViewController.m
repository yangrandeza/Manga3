#import "MDLocale.h"
#import "ContentFilterViewController.h"
#import "APIClient.h"
#import "LibraryStore.h"
#import "MDUI.h"
#import "TagFilterViewController.h"

static NSArray *MDRatingRows(void) {
    return @[
        @[@"safe", MDText(@"rating.safe")],
        @[@"suggestive", MDText(@"rating.suggestive")],
        @[@"erotica", MDText(@"rating.erotica")],
        @[@"pornographic", MDText(@"rating.pornographic")]
    ];
}

@interface ContentFilterViewController () <TagFilterDelegate>
@property (strong, nonatomic) NSMutableArray *ratings;
@property (strong, nonatomic) NSMutableArray *excluded;
@property (copy, nonatomic) NSString *statusText;
@end

@implementation ContentFilterViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) self.title = MDText(@"settings.content");
    return self;
}

- (NSString *)profileIDInUse {
    return self.profileID.length ? self.profileID : [[LibraryStore sharedStore] currentProfileID];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.ratings = [NSMutableArray array];
    self.excluded = [NSMutableArray array];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self loadFromStore];
}

- (void)loadFromStore {
    NSDictionary *prefs = [[LibraryStore sharedStore] preferencesForProfile:[self profileIDInUse]];
    [self.ratings removeAllObjects];
    for (id code in prefs[@"ratings"]) if ([code isKindOfClass:[NSString class]] && ![self.ratings containsObject:code]) [self.ratings addObject:code];
    if (!self.ratings.count) [self.ratings addObjectsFromArray:@[@"safe", @"suggestive"]];
    [self.excluded removeAllObjects];
    for (id tag in prefs[@"excludedTags"]) if ([tag isKindOfClass:[NSString class]]) [self.excluded addObject:tag];
    [self.tableView reloadData];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 4 : 1; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? MDText(@"content.header") : MDText(@"common.tags");
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return MDText(@"content.footer");
    return self.statusText ?: MDText(@"content.tagsFooter");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"row"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"row"];
    MDStyleCell(cell);
    if (indexPath.section == 0) {
        NSArray *row = MDRatingRows()[indexPath.row];
        cell.textLabel.text = row[1];
        cell.detailTextLabel.text = nil;
        cell.accessoryType = [self.ratings containsObject:row[0]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else {
        cell.textLabel.text = MDText(@"filter.excludeTitle");
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu", (unsigned long)self.excluded.count];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    cell.tintColor = [UIColor blackColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        TagFilterViewController *filter = [[TagFilterViewController alloc] initWithSelectedIDs:self.excluded];
        filter.delegate = self;
        filter.excluding = YES;
        filter.title = MDText(@"filter.excludeTitle");
        [self.navigationController pushViewController:filter animated:YES];
        return;
    }
    NSString *code = MDRatingRows()[indexPath.row][0];
    if ([self.ratings containsObject:code]) {
        if (self.ratings.count == 1) return;
        [self.ratings removeObject:code];
    } else {
        [self.ratings addObject:code];
    }
    [self persist];
}

- (void)tagFilter:(TagFilterViewController *)controller didSelectTagIDs:(NSArray *)tagIDs {
    [self.excluded removeAllObjects];
    for (id tag in tagIDs) if ([tag isKindOfClass:[NSString class]]) [self.excluded addObject:tag];
    [self persist];
}

- (void)persist {
    NSString *profileID = [self profileIDInUse];
    NSArray *ratings = [self.ratings copy];
    NSArray *excluded = [self.excluded copy];
    NSString *writeError = nil;
    BOOL saved = [[LibraryStore sharedStore] updatePreferences:@{@"ratings": ratings, @"excludedTags": excluded} forProfile:profileID error:&writeError];
    if (!saved) {
        self.statusText = writeError.length ? writeError : MDText(@"error.saveShort");
        [self.tableView reloadData];
        return;
    }
    NSDictionary *profile = nil;
    for (NSDictionary *item in [[LibraryStore sharedStore] profiles]) {
        if ([MDString(item[@"id"]) isEqualToString:profileID]) profile = item;
    }
    if (MDBool(profile[@"localOnly"]) || ![[APIClient sharedClient] hasServer]) {
        self.statusText = MDText(@"server.saved");
        [self.tableView reloadData];
        return;
    }
    self.statusText = MDText(@"content.syncing");
    [self.tableView reloadData];
    [[LibraryStore sharedStore] pushProfileIfShared:profileID completion:^(NSString *error) {
        self.statusText = error.length ? [NSString stringWithFormat:MDText(@"content.savedWith"), error] : MDText(@"content.synced");
        [self loadFromStore];
    }];
}

@end
