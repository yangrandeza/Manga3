#import "MDLocale.h"
#import "LanguageSettingsViewController.h"
#import "LibraryStore.h"
#import "MDLanguages.h"
#import "MDUI.h"

@interface LanguageSettingsViewController ()
@property (strong, nonatomic) NSMutableArray *order;
@property (strong, nonatomic) NSArray *catalog;
@end

@implementation LanguageSettingsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) self.title = MDText(@"settings.mangaLanguages");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.tableView.separatorColor = [UIColor colorWithWhite:0.85 alpha:1];
    self.catalog = [MDLanguages codes];
    NSMutableArray *order = [NSMutableArray array];
    NSString *owner = self.profileID.length ? self.profileID : [[LibraryStore sharedStore] currentProfileID];
    NSArray *saved = [[LibraryStore sharedStore] preferencesForProfile:owner][@"languages"];
    for (id code in saved) {
        NSString *text = [code isKindOfClass:[NSString class]] ? code : @"";
        if (text.length && ![order containsObject:text]) [order addObject:text];
    }
    if (!order.count) [order addObject:@"pt-br"];
    self.order = order;
    self.navigationItem.rightBarButtonItem = self.editButtonItem;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.ok") style:UIBarButtonItemStyleDone target:self action:@selector(save)];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (void)save {
    if (![self.order containsObject:@"pt-br"] && !self.order.count) [self.order addObject:@"pt-br"];
    NSString *owner = self.profileID.length ? self.profileID : [[LibraryStore sharedStore] currentProfileID];
    [[LibraryStore sharedStore] updatePreferences:@{@"languages": self.order} forProfile:owner];
    [self.navigationController popViewControllerAnimated:YES];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? self.order.count : self.catalog.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? MDText(@"langs.order") : MDText(@"langs.catalog");
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return MDText(@"langs.orderFooter");
    return MDText(@"langs.catalogFooter");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"lang"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"lang"];
    MDStyleCell(cell);
    NSString *code = indexPath.section == 0 ? self.order[indexPath.row] : self.catalog[indexPath.row];
    cell.textLabel.text = [MDLanguages nativeNameForCode:code];
    cell.detailTextLabel.text = code;
    cell.detailTextLabel.textColor = MDSecondaryColor();
    BOOL on = [self.order containsObject:code];
    cell.accessoryType = on ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.tintColor = [UIColor blackColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *code = indexPath.section == 0 ? self.order[indexPath.row] : self.catalog[indexPath.row];
    if ([self.order containsObject:code]) {
        if (self.order.count == 1) return;
        [self.order removeObject:code];
    } else {
        [self.order addObject:code];
    }
    [tableView reloadData];
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 0;
}

- (NSIndexPath *)tableView:(UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)source toProposedIndexPath:(NSIndexPath *)proposed {
    if (proposed.section != 0) return [NSIndexPath indexPathForRow:self.order.count - 1 inSection:0];
    return proposed;
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)source toIndexPath:(NSIndexPath *)destination {
    if (source.section != 0 || destination.section != 0) return;
    id code = self.order[source.row];
    [self.order removeObjectAtIndex:source.row];
    [self.order insertObject:code atIndex:destination.row];
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewCellEditingStyleNone;
}

- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)indexPath {
    return NO;
}

@end
