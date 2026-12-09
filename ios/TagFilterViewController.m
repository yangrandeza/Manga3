#import "MDLocale.h"
#import "TagFilterViewController.h"
#import "APIClient.h"
#import "MDUI.h"

@interface TagFilterViewController ()
@property (strong, nonatomic) NSMutableSet *selected;
@property (strong, nonatomic) NSMutableArray *sections;
@property (strong, nonatomic) UILabel *statusLabel;
@property (nonatomic) BOOL loading;
@end

@implementation TagFilterViewController

- (instancetype)initWithSelectedIDs:(NSArray *)ids {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _selected = [NSMutableSet set];
        for (id tag in ids) {
            if ([tag isKindOfClass:[NSString class]]) [_selected addObject:tag];
        }
        _sections = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = MDText(@"filter.genresTitle");
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.tableView.separatorColor = [UIColor colorWithWhite:0.22 alpha:1];
    self.tableView.rowHeight = 48;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.cancel")
                                                                            style:UIBarButtonItemStylePlain
                                                                           target:self
                                                                           action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.done")
                                                                             style:UIBarButtonItemStyleDone
                                                                            target:self
                                                                            action:@selector(apply)];
    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 200, 80)];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.textColor = MDSecondaryColor();
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.text = MDText(@"tags.loading");
    self.tableView.backgroundView = self.statusLabel;
    [self loadTags];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setToolbarHidden:NO animated:animated];
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    UIBarButtonItem *clear = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.clear") style:UIBarButtonItemStylePlain target:self action:@selector(clearSelection)];
    self.toolbarItems = @[flex, clear, flex];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.navigationController setToolbarHidden:YES animated:animated];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleDefault;
}

- (void)loadTags {
    if (self.loading) return;
    self.loading = YES;
    [[APIClient sharedClient] fetchTags:^(NSArray *tags, NSError *error) {
        self.loading = NO;
        if (error) {
            self.statusLabel.text = error.localizedDescription;
            return;
        }
        [self.sections removeAllObjects];
        NSMutableDictionary *buckets = [NSMutableDictionary dictionary];
        for (id raw in tags) {
            if (![raw isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary *tag = raw;
            NSString *group = MDString(tag[@"group"]);
            NSMutableArray *bucket = buckets[group];
            if (!bucket) {
                bucket = [NSMutableArray array];
                buckets[group] = bucket;
                NSString *title = MDString(tag[@"groupLabel"]);
                if (!title.length) title = group.length ? group : MDText(@"tags.others");
                [self.sections addObject:[@{@"title": title, @"items": bucket} mutableCopy]];
            }
            [bucket addObject:tag];
        }
        self.statusLabel.text = self.sections.count ? @"" : MDText(@"tags.none");
        self.tableView.backgroundView = self.sections.count ? nil : self.statusLabel;
        [self.tableView reloadData];
    }];
}

- (void)closeAfterChange:(void (^)(void))completion {
    if (self.navigationController.viewControllers.count > 1) {
        [self.navigationController popViewControllerAnimated:YES];
        id<UIViewControllerTransitionCoordinator> coordinator = self.navigationController.transitionCoordinator;
        if (coordinator) {
            [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                if (completion) completion();
            }];
        } else if (completion) {
            completion();
        }
        return;
    }
    [self dismissViewControllerAnimated:YES completion:completion];
}

- (void)cancel {
    [self closeAfterChange:nil];
}

- (void)apply {
    NSArray *ids = self.selected.allObjects;
    id<TagFilterDelegate> delegate = self.delegate;
    [self closeAfterChange:^{
        [delegate tagFilter:self didSelectTagIDs:ids];
    }];
}

- (void)clearSelection {
    [self.selected removeAllObjects];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.sections[section][@"items"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[section][@"title"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"tag"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"tag"];
    NSDictionary *tag = self.sections[indexPath.section][@"items"][indexPath.row];
    MDStyleCell(cell);
    cell.textLabel.text = MDString(tag[@"name"]);
    BOOL on = [self.selected containsObject:MDString(tag[@"id"])];
    cell.accessoryType = on ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.tintColor = MDAccentColor();
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *tag = self.sections[indexPath.section][@"items"][indexPath.row];
    NSString *identifier = MDString(tag[@"id"]);
    if (!identifier.length) return;
    if ([self.selected containsObject:identifier]) [self.selected removeObject:identifier];
    else [self.selected addObject:identifier];
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

@end
