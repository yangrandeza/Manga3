#import "MDLocale.h"
#import "SettingsViewController.h"
#import "AppLanguageViewController.h"
#import "APIClient.h"
#import "LanguageSettingsViewController.h"
#import "LibraryStore.h"
#import "MDLanguages.h"
#import "MDUI.h"
#import "ContentFilterViewController.h"
#import "ProfileEditViewController.h"
#import "ProfilePickerViewController.h"
#import "TagFilterViewController.h"
#import "ImageLoader.h"

@interface SettingsViewController () <UITextFieldDelegate, TagFilterDelegate>
@property (strong, nonatomic) UITextField *urlField;
@property (strong, nonatomic) UITextField *passwordField;
@property (strong, nonatomic) UISwitch *syncSwitch;
@property (strong, nonatomic) UISwitch *spreadSwitch;
@property (strong, nonatomic) UISwitch *deleteSwitch;
@property (copy, nonatomic) NSString *statusText;
@end

@implementation SettingsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = MDText(@"reader.settings");
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.more") image:nil tag:4];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    self.tableView.separatorColor = [UIColor colorWithWhite:0.85 alpha:1];
    self.tableView.rowHeight = 48;
    self.tableView.estimatedRowHeight = 48;
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.urlField = [self field:@"http://SEU-SERVIDOR:8095" secure:NO];
    self.urlField.keyboardType = UIKeyboardTypeURL;
    self.passwordField = [self field:MDText(@"server.passwordHint") secure:YES];
    self.syncSwitch = [[UISwitch alloc] init];
    [self.syncSwitch addTarget:self action:@selector(syncToggled) forControlEvents:UIControlEventValueChanged];
    self.spreadSwitch = [[UISwitch alloc] init];
    [self.spreadSwitch addTarget:self action:@selector(spreadToggled) forControlEvents:UIControlEventValueChanged];
    self.deleteSwitch = [[UISwitch alloc] init];
    [self.deleteSwitch addTarget:self action:@selector(deleteToggled) forControlEvents:UIControlEventValueChanged];
    if (self.presentingViewController || self.navigationController.presentingViewController) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.close") style:UIBarButtonItemStylePlain target:self action:@selector(closeSettings)];
    }
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDProfileDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDDownloadDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    MDStyleNavigationBar(self.navigationController.navigationBar);
    [self reload];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (UITextField *)field:(NSString *)placeholder secure:(BOOL)secure {
    UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(16, 8, 200, 32)];
    field.placeholder = placeholder;
    field.borderStyle = UITextBorderStyleNone;
    field.backgroundColor = [UIColor clearColor];
    field.textColor = MDTextColor();
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.secureTextEntry = secure;
    field.keyboardAppearance = UIKeyboardAppearanceDefault;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.delegate = self;
    field.font = [UIFont systemFontOfSize:17];
    field.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    return field;
}

- (void)reload {
    NSDictionary *profile = [[LibraryStore sharedStore] currentProfile];
    self.urlField.text = [[APIClient sharedClient] serverURLString];
    self.passwordField.text = [[APIClient sharedClient] password];
    self.syncSwitch.on = MDBool(profile[@"syncEnabled"]) && !MDBool(profile[@"localOnly"]);
    self.syncSwitch.enabled = !MDBool(profile[@"localOnly"]);
    self.spreadSwitch.on = [[LibraryStore sharedStore] spreadEnabled];
    self.deleteSwitch.on = [[LibraryStore sharedStore] autoDeleteRead];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 7; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger counts[] = {6, 4, 5, 3, 0, 3, 1};
    return counts[section];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 4) return nil;
    NSArray *titles = @[MDText(@"common.profile"), MDText(@"server.title"), MDText(@"settings.reading"), MDText(@"settings.downloads"), @"", MDText(@"settings.sync"), MDText(@"settings.storage")];
    return titles[section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) return self.statusText;
    if (section == 6) {
        unsigned long long total = [[LibraryStore sharedStore] totalDownloadBytes];
        NSMutableString *storage = [NSMutableString stringWithFormat:MDText(@"settings.spaceTotal"), MDByteString(total)];
        for (NSDictionary *item in [[LibraryStore sharedStore] profiles]) {
            unsigned long long bytes = [[LibraryStore sharedStore] downloadBytesForProfile:MDString(item[@"id"])];
            [storage appendFormat:MDText(@"settings.spaceJoin"), MDString(item[@"name"]), MDByteString(bytes)];
        }
        [storage appendString:MDText(@"settings.spaceNote")];
        return storage;
    }
    return nil;
}

- (UITableViewCell *)plainCell:(NSString *)identifier text:(NSString *)text detail:(NSString *)detail {
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:identifier];
    MDStyleCell(cell);
    cell.textLabel.text = text;
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = MDSecondaryColor();
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LibraryStore *store = [LibraryStore sharedStore];
    NSDictionary *profile = [store currentProfile];
    if (indexPath.section == 0 && indexPath.row == 0) {
        NSString *setting = [[LibraryStore sharedStore] appLanguageSetting];
        NSString *detail = MDText(@"app.language.auto");
        if ([setting isEqualToString:@"pt-BR"]) detail = MDText(@"app.language.pt");
        else if ([setting isEqualToString:@"en"]) detail = MDText(@"app.language.en");
        UITableViewCell *cell = [self plainCell:@"applang" text:MDText(@"settings.appLanguage") detail:detail];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 0 && indexPath.row == 1) {
        UITableViewCell *cell = [self plainCell:@"who" text:MDString(profile[@"name"]) detail:MDBool(profile[@"localOnly"]) ? MDText(@"settings.localShort") : @""];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (indexPath.section == 0 && indexPath.row == 2) {
        UITableViewCell *cell = [self plainCell:@"switch" text:MDText(@"settings.switchProfile") detail:nil];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 0 && indexPath.row == 3) {
        UITableViewCell *cell = [self plainCell:@"editprofile" text:MDText(@"settings.editProfile") detail:nil];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 0 && indexPath.row == 4) {
        UITableViewCell *cell = [self plainCell:@"content" text:MDText(@"settings.content") detail:nil];
        cell.detailTextLabel.text = nil;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 0) {
        UITableViewCell *cell = [self plainCell:@"deleteprofile" text:MDText(@"settings.deleteProfile") detail:nil];
        cell.textLabel.textColor = [UIColor colorWithRed:0.7 green:0.1 blue:0.1 alpha:1];
        return cell;
    }
    if (indexPath.section == 1 && indexPath.row == 0) return [self fieldCell:@"url" caption:MDText(@"common.url") field:self.urlField];
    if (indexPath.section == 1 && indexPath.row == 1) return [self fieldCell:@"pass" caption:MDText(@"common.password") field:self.passwordField];
    if (indexPath.section == 1 && indexPath.row == 2) return [self plainCell:@"save" text:MDText(@"settings.saveServer") detail:nil];
    if (indexPath.section == 1) return [self plainCell:@"test" text:MDText(@"settings.test") detail:nil];

    if (indexPath.section == 2 && indexPath.row == 0) {
        NSString *mode = MDString(profile[@"readingMode"]);
        NSString *label = [mode isEqualToString:@"ltr"] ? MDText(@"mode.western") : ([mode isEqualToString:@"vertical"] ? MDText(@"mode.vertical") : MDText(@"mode.manga"));
        UITableViewCell *cell = [self plainCell:@"mode" text:MDText(@"settings.defaultMode") detail:label];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 2 && indexPath.row == 1) {
        NSString *codes = [[store languageList] componentsJoinedByString:@", "];
        UITableViewCell *cell = [self plainCell:@"langs" text:MDText(@"settings.mangaLanguages") detail:codes.length ? codes : @"pt-br"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 2 && indexPath.row == 2) {
        NSString *quality = [[store imageQuality] isEqualToString:@"data"] ? MDText(@"settings.high") : MDText(@"settings.saver");
        UITableViewCell *cell = [self plainCell:@"quality" text:MDText(@"settings.quality") detail:quality];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 2 && indexPath.row == 3) {
        UITableViewCell *cell = [self plainCell:@"spread" text:MDText(@"settings.spread") detail:nil];
        cell.accessoryView = self.spreadSwitch;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (indexPath.section == 2) {
        UITableViewCell *pin = [self plainCell:@"pin" text:MDText(@"settings.pin") detail:[store pinHashForProfile:[store currentProfileID]].length ? MDText(@"common.on") : MDText(@"common.none")];
        pin.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return pin;
    }

    if (indexPath.section == 3 && indexPath.row == 0) {
        NSInteger count = [store autoDownloadCount];
        UITableViewCell *cell = [self plainCell:@"auto" text:MDText(@"settings.auto") detail:count ? [NSString stringWithFormat:MDText(@"settings.unreadCount"), (long)count] : MDText(@"common.off")];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 3 && indexPath.row == 1) {
        UITableViewCell *cell = [self plainCell:@"autodel" text:MDText(@"settings.autoDelete") detail:nil];
        cell.accessoryView = self.deleteSwitch;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (indexPath.section == 3) return [self plainCell:@"wipe" text:MDText(@"settings.wipe") detail:nil];

    if (indexPath.section == 4 && indexPath.row < 4) {
        NSArray *titles = @[MDText(@"rating.safe"), MDText(@"rating.suggestive"), MDText(@"rating.erotica"), MDText(@"rating.adult")];
        NSArray *codes = @[@"safe", @"suggestive", @"erotica", @"pornographic"];
        UITableViewCell *cell = [self plainCell:codes[indexPath.row] text:titles[indexPath.row] detail:nil];
        cell.accessoryType = [[store contentRatings] containsObject:codes[indexPath.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return cell;
    }
    if (indexPath.section == 4) {
        UITableViewCell *cell = [self plainCell:@"blocked" text:MDText(@"settings.excluded") detail:[NSString stringWithFormat:@"%lu", (unsigned long)[store excludedContentTags].count]];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    if (indexPath.section == 5 && indexPath.row == 0) {
        UITableViewCell *cell = [self plainCell:@"sync" text:MDText(@"settings.syncProfile") detail:nil];
        cell.accessoryView = self.syncSwitch;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (indexPath.section == 5 && indexPath.row == 1) return [self plainCell:@"syncnow" text:MDText(@"settings.syncNow") detail:nil];
    if (indexPath.section == 5) {
        UITableViewCell *cell = [self plainCell:@"localnote" text:MDBool(profile[@"localOnly"]) ? MDText(@"settings.localOnly") : MDText(@"settings.passwordDevice") detail:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    unsigned long long mine = [store downloadBytesForProfile:[store currentProfileID]];
    UITableViewCell *space = [self plainCell:@"space" text:MDText(@"settings.space") detail:MDByteString(mine)];
    space.selectionStyle = UITableViewCellSelectionStyleNone;
    return space;
}

- (UITableViewCell *)fieldCell:(NSString *)identifier caption:(NSString *)caption field:(UITextField *)field {
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
        MDStyleCell(cell);
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(16, 8, 72, 32)];
        label.tag = 7;
        label.font = [UIFont systemFontOfSize:17];
        label.textColor = MDTextColor();
        label.autoresizingMask = UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleHeight;
        [cell.contentView addSubview:label];
    }
    UILabel *label = (UILabel *)[cell.contentView viewWithTag:7];
    label.text = caption;
    if (field.superview != cell.contentView) {
        [field removeFromSuperview];
        CGFloat width = CGRectGetWidth(cell.contentView.bounds);
        if (width < 2) width = CGRectGetWidth(self.tableView.bounds) - 32;
        field.frame = CGRectMake(96, 8, MAX(width - 112, 80), 32);
        [cell.contentView addSubview:field];
    }
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != 1 || indexPath.row > 1) return;
    UITextField *field = indexPath.row == 0 ? self.urlField : self.passwordField;
    CGFloat width = CGRectGetWidth(cell.contentView.bounds);
    field.frame = CGRectMake(96, 8, MAX(width - 112, 120), 32);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 0) {
        [self.navigationController pushViewController:[[AppLanguageViewController alloc] init] animated:YES];
    }
    else if (indexPath.section == 0 && indexPath.row == 2) [self switchProfile];
    else if (indexPath.section == 0 && indexPath.row == 3) [self editCurrentProfile];
    else if (indexPath.section == 0 && indexPath.row == 4) [self openContentFilter];
    else if (indexPath.section == 0 && indexPath.row == 5) [self deleteCurrentProfile];
    else if (indexPath.section == 1 && indexPath.row == 2) [self save];
    else if (indexPath.section == 1 && indexPath.row == 3) [self testConnection];
    else if (indexPath.section == 2 && indexPath.row == 0) {
        [self chooseMode:indexPath];
        return;
    }
    else if (indexPath.section == 2 && indexPath.row == 1) [self.navigationController pushViewController:[[LanguageSettingsViewController alloc] init] animated:YES];
    else if (indexPath.section == 2 && indexPath.row == 2) {
        [self chooseQuality:indexPath];
        return;
    }
    else if (indexPath.section == 2 && indexPath.row == 4) [self definePIN];
    else if (indexPath.section == 3 && indexPath.row == 0) {
        [self chooseAutoDownload:indexPath];
        return;
    }
    else if (indexPath.section == 3 && indexPath.row == 2) [self wipeProfileDownloads];
    else if (indexPath.section == 5 && indexPath.row == 1) [self syncNow];
    [self reload];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (BOOL)saveFields:(NSString **)error {
    NSString *normalized = [APIClient normalizeServerInput:self.urlField.text error:error];
    if (!normalized) return NO;
    [[APIClient sharedClient] setServerURLString:normalized];
    [[APIClient sharedClient] setPassword:self.passwordField.text];
    self.urlField.text = normalized;
    return YES;
}

- (void)save {
    NSString *error = nil;
    if (![self saveFields:&error]) {
        self.statusText = error;
        return;
    }
    self.statusText = MDText(@"server.savedShort");
}

- (void)testConnection {
    NSString *error = nil;
    if (![self saveFields:&error]) {
        self.statusText = error;
        return;
    }
    self.statusText = MDText(@"server.testing");
    [self.tableView reloadData];
    [[APIClient sharedClient] checkHealth:^(BOOL ok, NSString *message) {
        if (!ok) {
            self.statusText = message;
            [self.tableView reloadData];
            return;
        }
        [[APIClient sharedClient] fetchTags:^(NSArray *tags, NSError *tagError) {
            self.statusText = tagError ? tagError.localizedDescription : [NSString stringWithFormat:MDText(@"server.connected"), (unsigned long)tags.count];
            [self.tableView reloadData];
        }];
    }];
}

- (void)anchorAlert:(UIAlertController *)alert at:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    UIPopoverPresentationController *popover = alert.popoverPresentationController;
    popover.sourceView = cell ?: self.view;
    popover.sourceRect = cell ? cell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds) - 1, CGRectGetMidY(self.view.bounds) - 1, 2, 2);
}

- (void)chooseMode:(NSIndexPath *)indexPath {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"settings.readingMode") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *titles = @[MDText(@"mode.manga"), MDText(@"mode.western"), MDText(@"mode.vertical")];
    NSArray *modes = @[@"rtl", @"ltr", @"vertical"];
    for (NSUInteger index = 0; index < titles.count; index++) {
        [alert addAction:[UIAlertAction actionWithTitle:titles[index] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[LibraryStore sharedStore] setDefaultReadingMode:modes[index]];
            [self reload];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self anchorAlert:alert at:indexPath];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)chooseQuality:(NSIndexPath *)indexPath {
    NSString *current = [[LibraryStore sharedStore] imageQuality];
    if (![current isEqualToString:@"data"]) current = @"saver";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"settings.qualityTitle") message:MDText(@"settings.qualityHint") preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *saverTitle = [current isEqualToString:@"saver"] ? [@"✓ " stringByAppendingString:MDText(@"settings.saver")] : MDText(@"settings.saver");
    NSString *highTitle = [current isEqualToString:@"data"] ? [@"✓ " stringByAppendingString:MDText(@"settings.high")] : MDText(@"settings.high");
    [alert addAction:[UIAlertAction actionWithTitle:saverTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [[LibraryStore sharedStore] updatePreferences:@{@"quality": @"saver"}];
        [[ImageLoader sharedLoader] purgePages];
        [self reload];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:highTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [[LibraryStore sharedStore] updatePreferences:@{@"quality": @"data"}];
        [[ImageLoader sharedLoader] purgePages];
        [self reload];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self anchorAlert:alert at:indexPath];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)chooseAutoDownload:(NSIndexPath *)indexPath {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"settings.autoTitle") message:MDText(@"settings.autoMessage") preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *count in @[@0, @3, @5, @10]) {
        NSString *title = count.integerValue ? [NSString stringWithFormat:MDText(@"settings.unreadCount"), (long)count.integerValue] : MDText(@"common.off2");
        [alert addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[LibraryStore sharedStore] updatePreferences:@{@"autoDownload": count}];
            [self reload];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self anchorAlert:alert at:indexPath];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)spreadToggled {
    [[LibraryStore sharedStore] updatePreferences:@{@"spread": @(self.spreadSwitch.on)}];
}

- (void)deleteToggled {
    [[LibraryStore sharedStore] updatePreferences:@{@"autoDelete": @(self.deleteSwitch.on)}];
}

- (void)syncToggled {
    [[LibraryStore sharedStore] setSyncEnabled:self.syncSwitch.on];
    if (!self.syncSwitch.on) return;
    self.statusText = MDText(@"settings.syncing");
    [[LibraryStore sharedStore] synchronizeWithCompletion:^(NSString *error) {
        self.statusText = error.length ? error : MDText(@"settings.synced");
        [self.tableView reloadData];
    }];
}

- (void)syncNow {
    [self save];
    self.statusText = MDText(@"settings.syncing");
    [self.tableView reloadData];
    [[LibraryStore sharedStore] synchronizeWithCompletion:^(NSString *error) {
        self.statusText = error.length ? error : MDText(@"settings.synced");
        [self reload];
    }];
}

- (void)wipeProfileDownloads {
    [[LibraryStore sharedStore] removeAllDownloadsForProfile:[[LibraryStore sharedStore] currentProfileID]];
    self.statusText = MDText(@"settings.wiped");
    [self reload];
}

- (void)closeSettings { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)definePIN {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"common.pin") message:MDText(@"settings.pinMessage") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.secureTextEntry = YES;
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.placeholder = MDText(@"common.pin");
    }];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.remove") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [[LibraryStore sharedStore] setPIN:@"" forProfile:[[LibraryStore sharedStore] currentProfileID]];
        self.statusText = MDText(@"settings.pinRemoved");
        [self reload];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.save") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *pin = alert.textFields.firstObject.text;
        if (pin.length != 4) {
            self.statusText = MDText(@"settings.pinShort");
            [self.tableView reloadData];
            return;
        }
        [[LibraryStore sharedStore] setPIN:pin forProfile:[[LibraryStore sharedStore] currentProfileID]];
        self.statusText = MDText(@"settings.pinSaved");
        [self reload];
    }]];
    [self presentViewController:alert animated:YES completion:^{
        [alert.textFields.firstObject becomeFirstResponder];
    }];
}

- (void)editCurrentProfile {
    ProfileEditViewController *edit = [[ProfileEditViewController alloc] init];
    edit.profileID = [[LibraryStore sharedStore] currentProfileID];
    [self.navigationController pushViewController:edit animated:YES];
}

- (void)openContentFilter {
    NSString *profileID = [[LibraryStore sharedStore] currentProfileID];
    [ProfileEditViewController askPIN:profileID presenter:self accepted:^{
        ContentFilterViewController *filter = [[ContentFilterViewController alloc] init];
        filter.profileID = profileID;
        [self.navigationController pushViewController:filter animated:YES];
    }];
}

- (void)deleteCurrentProfile {
    [ProfileEditViewController requestDeleteOfProfile:[[LibraryStore sharedStore] currentProfileID] presenter:self sourceView:self.view];
}

- (void)toggleRating:(NSString *)code {
    NSMutableArray *ratings = [[[LibraryStore sharedStore] contentRatings] mutableCopy] ?: [NSMutableArray array];
    if ([ratings containsObject:code]) {
        if (ratings.count > 1) [ratings removeObject:code];
    } else {
        [ratings addObject:code];
    }
    [[LibraryStore sharedStore] updatePreferences:@{@"ratings": ratings}];
}

- (void)editExcludedTags {
    TagFilterViewController *filter = [[TagFilterViewController alloc] initWithSelectedIDs:[[LibraryStore sharedStore] excludedContentTags]];
    filter.delegate = self;
    filter.excluding = YES;
    filter.title = MDText(@"filter.excludeTitle");
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:filter];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)tagFilter:(TagFilterViewController *)controller didSelectTagIDs:(NSArray *)tagIDs {
    [[LibraryStore sharedStore] updatePreferences:@{@"excludedTags": tagIDs ?: @[]}];
    [self reload];
}

- (void)switchProfile {
    ProfilePickerViewController *picker = [[ProfilePickerViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

@end
