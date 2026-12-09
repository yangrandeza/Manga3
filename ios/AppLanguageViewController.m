#import "AppLanguageViewController.h"
#import "LibraryStore.h"
#import "MDLocale.h"
#import "MDUI.h"

@implementation AppLanguageViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) self.title = MDText(@"app.language");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 3; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return MDText(@"app.language.footer");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"lang"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"lang"];
    MDStyleCell(cell);
    NSArray *codes = @[@"auto", @"pt-BR", @"en"];
    NSArray *keys = @[@"app.language.auto", @"app.language.pt", @"app.language.en"];
    cell.textLabel.text = MDText(keys[indexPath.row]);
    NSString *current = [[LibraryStore sharedStore] appLanguageSetting];
    cell.accessoryType = [current isEqualToString:codes[indexPath.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.tintColor = [UIColor blackColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *code = @[@"auto", @"pt-BR", @"en"][indexPath.row];
    [[LibraryStore sharedStore] setAppLanguageSetting:code];
    [tableView reloadData];
}

@end
