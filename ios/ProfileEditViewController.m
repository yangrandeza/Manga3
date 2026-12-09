#import "MDLocale.h"
#import "ProfileEditViewController.h"
#import "APIClient.h"
#import "AppDelegate.h"
#import "ContentFilterViewController.h"
#import "LanguageSettingsViewController.h"
#import "LibraryStore.h"
#import "MDUI.h"
#import "ProfilePickerViewController.h"

static NSString *MDRatingSummary(NSArray *ratings) {
    NSDictionary *names = @{@"safe": MDText(@"rating.safe"), @"suggestive": MDText(@"rating.suggestive"), @"erotica": MDText(@"rating.erotica"), @"pornographic": MDText(@"rating.pornographic")};
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *code in @[@"safe", @"suggestive", @"erotica", @"pornographic"]) {
        if ([ratings containsObject:code]) [parts addObject:names[code]];
    }
    return parts.count ? [parts componentsJoinedByString:@", "] : MDText(@"rating.safe");
}

@implementation ProfileEditViewController {
    UITextField *_nameField;
    UISwitch *_localSwitch;
}

+ (void)askPIN:(NSString *)profileID presenter:(UIViewController *)presenter accepted:(void (^)(void))accepted {
    if (![[LibraryStore sharedStore] pinHashForProfile:profileID].length) {
        if (accepted) accepted();
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"common.pin") message:MDText(@"picker.pinMessage") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.secureTextEntry = YES;
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.placeholder = MDText(@"common.pin");
    }];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.ok") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        if ([[LibraryStore sharedStore] profile:profileID acceptsPIN:alert.textFields.firstObject.text]) {
            if (accepted) accepted();
        } else {
            MDPresentError(presenter, MDText(@"error.pin"));
        }
    }]];
    [presenter presentViewController:alert animated:YES completion:^{
        [alert.textFields.firstObject becomeFirstResponder];
    }];
}

+ (void)requestDeleteOfProfile:(NSString *)profileID presenter:(UIViewController *)presenter sourceView:(UIView *)sourceView {
    if ([[LibraryStore sharedStore] profiles].count <= 1) {
        MDPresentError(presenter, MDText(@"error.lastProfile"));
        return;
    }
    [self askPIN:profileID presenter:presenter accepted:^{
        NSDictionary *profile = nil;
        for (NSDictionary *item in [[LibraryStore sharedStore] profiles]) {
            if ([MDString(item[@"id"]) isEqualToString:profileID]) profile = item;
        }
        BOOL localOnly = MDBool(profile[@"localOnly"]);
        NSString *message = localOnly
            ? MDText(@"edit.deleteLocal")
            : MDText(@"edit.deleteSynced");
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"settings.deleteProfile") message:message preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:MDText(@"settings.deleteProfile") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            BOOL current = [profileID isEqualToString:[[LibraryStore sharedStore] currentProfileID]];
            if (![[LibraryStore sharedStore] deleteProfile:profileID]) {
                MDPresentError(presenter, MDText(@"error.lastProfile"));
                return;
            }
            if (current) {
                AppDelegate *app = (AppDelegate *)[UIApplication sharedApplication].delegate;
                [app returnToProfilePicker];
            }
        }]];
        [presenter presentViewController:alert animated:YES completion:nil];
    }];
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) self.title = MDText(@"settings.editProfile");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.tableView.backgroundColor = MDBackgroundColor();
    NSDictionary *profile = [self profile];
    _nameField = [[UITextField alloc] initWithFrame:CGRectMake(16, 8, 200, 32)];
    _nameField.text = MDString(profile[@"name"]);
    _nameField.placeholder = MDText(@"common.name");
    _nameField.font = [UIFont systemFontOfSize:17];
    _nameField.autocorrectionType = UITextAutocorrectionTypeNo;
    _nameField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _nameField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _localSwitch = [[UISwitch alloc] init];
    _localSwitch.on = MDBool(profile[@"localOnly"]);
    [_localSwitch addTarget:self action:@selector(localChanged) forControlEvents:UIControlEventValueChanged];
}

- (NSDictionary *)profile {
    for (NSDictionary *item in [[LibraryStore sharedStore] profiles]) {
        if ([MDString(item[@"id"]) isEqualToString:self.profileID]) return item;
    }
    return nil;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self saveName];
}

- (void)saveName {
    NSString *name = [_nameField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!name.length) return;
    NSDictionary *profile = [self profile];
    [[LibraryStore sharedStore] updateProfile:self.profileID name:name emoji:MDString(profile[@"emoji"]) localOnly:_localSwitch.on];
    [[LibraryStore sharedStore] pushProfileIfShared:self.profileID completion:nil];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 7; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger counts[] = {1, 8, 3, 1, 2, 2, 1};
    return counts[section];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[MDText(@"common.name"), MDText(@"common.color"), MDText(@"settings.readingMode"), MDText(@"edit.chapterLanguages"), MDText(@"common.pin"), MDText(@"content.title"), MDText(@"common.profile")][section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 6) return MDText(@"edit.deleteFooter");
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"name"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"name"];
            [cell.contentView addSubview:_nameField];
        }
        MDStyleCell(cell);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"row"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"row"];
    MDStyleCell(cell);
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.detailTextLabel.text = nil;
    cell.textLabel.textColor = MDTextColor();
    NSDictionary *profile = [self profile];
    NSDictionary *prefs = [[LibraryStore sharedStore] preferencesForProfile:self.profileID];
    if (indexPath.section == 1) {
        cell.textLabel.text = @[MDText(@"edit.colors.coral"), MDText(@"edit.colors.blue"), MDText(@"edit.colors.amber"), MDText(@"edit.colors.purple"), MDText(@"edit.colors.green"), MDText(@"edit.colors.indigo"), MDText(@"edit.colors.pink"), MDText(@"edit.colors.brown")][indexPath.row];
        cell.accessoryType = MDInt(profile[@"color"]) == indexPath.row ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if (indexPath.section == 2) {
        NSArray *titles = @[MDText(@"mode.manga"), MDText(@"mode.western"), MDText(@"mode.vertical")];
        NSArray *modes = @[@"rtl", @"ltr", @"vertical"];
        NSString *mode = MDString(profile[@"readingMode"]);
        if (!mode.length) mode = @"rtl";
        cell.textLabel.text = titles[indexPath.row];
        cell.accessoryType = [mode isEqualToString:modes[indexPath.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if (indexPath.section == 3) {
        cell.textLabel.text = MDText(@"edit.chapterLanguages");
        NSArray *langs = [prefs[@"languages"] isKindOfClass:[NSArray class]] ? prefs[@"languages"] : @[];
        cell.detailTextLabel.text = [langs componentsJoinedByString:@", "];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.section == 4 && indexPath.row == 0) {
        cell.textLabel.text = MDText(@"edit.setPIN");
        cell.detailTextLabel.text = [[LibraryStore sharedStore] pinHashForProfile:self.profileID].length ? MDText(@"common.on") : MDText(@"common.none");
    } else if (indexPath.section == 4) {
        cell.textLabel.text = MDText(@"edit.removePIN");
    } else if (indexPath.section == 5 && indexPath.row == 0) {
        cell.textLabel.text = MDText(@"settings.content");
        cell.detailTextLabel.text = MDRatingSummary(prefs[@"ratings"]);
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.section == 5) {
        cell.textLabel.text = MDText(@"edit.local");
        cell.accessoryView = _localSwitch;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.textLabel.text = MDText(@"settings.deleteProfile");
        cell.textLabel.textColor = [UIColor colorWithRed:0.7 green:0.1 blue:0.1 alpha:1];
    }
    cell.tintColor = [UIColor blackColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        _nameField.frame = CGRectMake(16, 8, CGRectGetWidth(cell.contentView.bounds) - 32, 32);
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        [[LibraryStore sharedStore] setColor:indexPath.row forProfile:self.profileID];
        [self.tableView reloadData];
    } else if (indexPath.section == 2) {
        NSString *mode = @[@"rtl", @"ltr", @"vertical"][indexPath.row];
        [[LibraryStore sharedStore] updatePreferences:@{@"readingMode": mode} forProfile:self.profileID];
        [self.tableView reloadData];
    } else if (indexPath.section == 3) {
        LanguageSettingsViewController *languages = [[LanguageSettingsViewController alloc] init];
        languages.profileID = self.profileID;
        [self.navigationController pushViewController:languages animated:YES];
    } else if (indexPath.section == 4 && indexPath.row == 0) {
        [self definePIN];
    } else if (indexPath.section == 4) {
        [[LibraryStore sharedStore] setPIN:@"" forProfile:self.profileID];
        [self.tableView reloadData];
    } else if (indexPath.section == 5 && indexPath.row == 0) {
        [ProfileEditViewController askPIN:self.profileID presenter:self accepted:^{
            ContentFilterViewController *filter = [[ContentFilterViewController alloc] init];
            filter.profileID = self.profileID;
            [self.navigationController pushViewController:filter animated:YES];
        }];
    } else if (indexPath.section == 6) {
        [ProfileEditViewController requestDeleteOfProfile:self.profileID presenter:self sourceView:self.view];
    }
}

- (void)localChanged {
    [self saveName];
}

- (void)definePIN {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"common.pin") message:MDText(@"edit.pinMessage") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.secureTextEntry = YES;
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.placeholder = MDText(@"common.pin");
    }];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.save") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *pin = alert.textFields.firstObject.text;
        if (pin.length != 4) {
            MDPresentError(self, MDText(@"settings.pinShort"));
            return;
        }
        [[LibraryStore sharedStore] setPIN:pin forProfile:self.profileID];
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:^{
        [alert.textFields.firstObject becomeFirstResponder];
    }];
}

@end
