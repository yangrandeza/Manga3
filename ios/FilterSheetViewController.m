#import "MDLocale.h"
#import "FilterSheetViewController.h"
#import "APIClient.h"
#import "LibraryStore.h"
#import "MDUI.h"
#import "TagFilterViewController.h"

@interface FilterSheetViewController () <TagFilterDelegate>
@property (nonatomic) NSInteger tagTarget;
@end

@implementation FilterSheetViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) self.title = MDText(@"search.filters");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.close") style:UIBarButtonItemStyleDone target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"filter.clearSearch") style:UIBarButtonItemStylePlain target:self action:@selector(clearSearchFilters)];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)changed {
    [self.tableView reloadData];
    if ([self.delegate respondsToSelector:@selector(filterSheetDidChange:)]) [self.delegate filterSheetDidChange:self];
}

- (void)clearSearchFilters {
    APIClient *client = [APIClient sharedClient];
    client.searchOrder = @"";
    client.searchStatus = @"";
    client.searchDemographic = @"";
    [client setSelectedTagIDs:@[]];
    [client setExcludedTagIDs:@[]];
    [self changed];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 5; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger counts[] = {4, 5, 5, (NSInteger)[[LibraryStore sharedStore] contentRatings].count, 2};
    return counts[section];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[MDText(@"common.order"), MDText(@"common.status"), MDText(@"filter.audience"), MDText(@"filter.thisSearch"), MDText(@"common.tags")][section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 3) return MDText(@"filter.narrow");
    if (section == 4) return MDText(@"filter.searchOnly");
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"filter"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"filter"];
    MDStyleCell(cell);
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.detailTextLabel.text = nil;
    APIClient *client = [APIClient sharedClient];
    if (indexPath.section == 0) {
        NSArray *titles = @[MDText(@"filter.popularity"), MDText(@"filter.updated"), MDText(@"common.note"), MDText(@"common.title")];
        NSArray *values = @[@"popular", @"latest", @"rating", @"title"];
        cell.textLabel.text = titles[indexPath.row];
        NSString *current = client.searchOrder.length ? client.searchOrder : @"popular";
        cell.accessoryType = [current isEqualToString:values[indexPath.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if (indexPath.section == 1) {
        NSArray *titles = @[MDText(@"common.all"), MDText(@"filter.ongoing"), MDText(@"filter.completed"), MDText(@"filter.hiatus"), MDText(@"filter.cancelled")];
        NSArray *values = @[@"", @"ongoing", @"completed", @"hiatus", @"cancelled"];
        cell.textLabel.text = titles[indexPath.row];
        cell.accessoryType = [client.searchStatus ?: @"" isEqualToString:values[indexPath.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if (indexPath.section == 2) {
        NSArray *titles = @[MDText(@"common.all"), MDText(@"filter.shounen"), MDText(@"filter.shoujo"), MDText(@"filter.seinen"), MDText(@"filter.josei")];
        NSArray *values = @[@"", @"shounen", @"shoujo", @"seinen", @"josei"];
        cell.textLabel.text = titles[indexPath.row];
        cell.accessoryType = [client.searchDemographic ?: @"" isEqualToString:values[indexPath.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if (indexPath.section == 3) {
        NSDictionary *names = @{@"safe": MDText(@"rating.safe"), @"suggestive": MDText(@"rating.suggestive"), @"erotica": MDText(@"rating.erotica"), @"pornographic": MDText(@"rating.pornographic")};
        NSArray *allowed = [[LibraryStore sharedStore] contentRatings];
        NSString *code = indexPath.row < (NSInteger)allowed.count ? allowed[indexPath.row] : @"";
        cell.textLabel.text = names[code] ?: code;
        BOOL on = !client.searchRatings || [client.searchRatings containsObject:code];
        cell.accessoryType = on ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if (indexPath.row == 0) {
        cell.textLabel.text = MDText(@"filter.genres");
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu", (unsigned long)client.selectedTagIDs.count];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.row == 1) {
        cell.textLabel.text = MDText(@"filter.excludeSearch");
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu", (unsigned long)client.excludedTagIDs.count];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    cell.tintColor = [UIColor blackColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    APIClient *client = [APIClient sharedClient];
    if (indexPath.section == 0) {
        client.searchOrder = @[@"popular", @"latest", @"rating", @"title"][indexPath.row];
        [self changed];
    } else if (indexPath.section == 1) {
        client.searchStatus = @[@"", @"ongoing", @"completed", @"hiatus", @"cancelled"][indexPath.row];
        [self changed];
    } else if (indexPath.section == 2) {
        client.searchDemographic = @[@"", @"shounen", @"shoujo", @"seinen", @"josei"][indexPath.row];
        [self changed];
    } else if (indexPath.section == 3) {
        NSArray *allowed = [[LibraryStore sharedStore] contentRatings];
        if (indexPath.row >= (NSInteger)allowed.count) return;
        NSString *code = allowed[indexPath.row];
        NSMutableArray *chosen = [NSMutableArray array];
        for (id item in allowed) {
            BOOL on = !client.searchRatings || [client.searchRatings containsObject:item];
            if (on) [chosen addObject:item];
        }
        if ([chosen containsObject:code]) {
            if (chosen.count > 1) [chosen removeObject:code];
        } else {
            [chosen addObject:code];
        }
        client.searchRatings = chosen;
        [self changed];
    } else {
        self.tagTarget = indexPath.row;
        NSArray *selected = indexPath.row == 0 ? client.selectedTagIDs : (indexPath.row == 1 ? client.excludedTagIDs : [[LibraryStore sharedStore] excludedContentTags]);
        TagFilterViewController *filter = [[TagFilterViewController alloc] initWithSelectedIDs:selected];
        filter.delegate = self;
        filter.excluding = indexPath.row != 0;
        filter.title = indexPath.row == 0 ? MDText(@"filter.genresTitle") : MDText(@"filter.excludeTitle");
        [self.navigationController pushViewController:filter animated:YES];
    }
}

- (void)tagFilter:(TagFilterViewController *)controller didSelectTagIDs:(NSArray *)tagIDs {
    NSArray *clean = tagIDs ?: @[];
    if (self.tagTarget == 0) [[APIClient sharedClient] setSelectedTagIDs:clean];
    else if (self.tagTarget == 1) [[APIClient sharedClient] setExcludedTagIDs:clean];
    else [[LibraryStore sharedStore] updatePreferences:@{@"excludedTags": clean}];
    [self changed];
}

@end
