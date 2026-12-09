#import "MDLocale.h"
#import "ProfilePickerViewController.h"
#import "AppDelegate.h"
#import "LibraryStore.h"
#import "MDUI.h"
#import "ServerSetupViewController.h"
#import "OnboardingViewController.h"
#import "ProfileEditViewController.h"
#import "SettingsViewController.h"
#import "APIClient.h"

@interface ProfileCell : UICollectionViewCell
@property (strong, nonatomic) UILabel *badge;
@property (strong, nonatomic) UILabel *nameLabel;
@end

@implementation ProfileCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _badge = [[UILabel alloc] init];
        _badge.textAlignment = NSTextAlignmentCenter;
        _badge.textColor = [UIColor whiteColor];
        _badge.font = [UIFont systemFontOfSize:32 weight:UIFontWeightSemibold];
        _badge.clipsToBounds = YES;
        [self.contentView addSubview:_badge];
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.textColor = MDTextColor();
        _nameLabel.font = [UIFont systemFontOfSize:15];
        _nameLabel.numberOfLines = 2;
        [self.contentView addSubview:_nameLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(self.contentView.bounds.size.width - 16, 104);
    self.badge.frame = CGRectMake((self.contentView.bounds.size.width - side) / 2.0, 8, side, side);
    self.badge.layer.cornerRadius = side / 2.0;
    self.nameLabel.frame = CGRectMake(4, CGRectGetMaxY(self.badge.frame) + 8, self.contentView.bounds.size.width - 8, 40);
}

@end

@interface ProfileEditor : UIViewController
@property (copy, nonatomic) NSString *profileID;
@property (strong, nonatomic) UITextField *nameField;
@property (strong, nonatomic) UITextField *emojiField;
@property (strong, nonatomic) UISwitch *localSwitch;
@end

@implementation ProfileEditor

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.title = self.profileID.length ? MDText(@"settings.editProfile") : MDText(@"picker.new");
    NSDictionary *existing = nil;
    for (NSDictionary *profile in [[LibraryStore sharedStore] profiles]) {
        if ([MDString(profile[@"id"]) isEqualToString:self.profileID]) existing = profile;
    }
    self.nameField = [self field:existing ? MDString(existing[@"name"]) : @"" placeholder:MDText(@"common.name")];
    self.emojiField = [self field:existing ? MDString(existing[@"emoji"]) : @"" placeholder:MDText(@"picker.emoji")];
    self.localSwitch = [[UISwitch alloc] init];
    self.localSwitch.onTintColor = MDAccentColor();
    self.localSwitch.on = existing ? MDBool(existing[@"localOnly"]) : NO;
    UILabel *localLabel = [[UILabel alloc] init];
    localLabel.text = MDText(@"edit.local");
    localLabel.textColor = MDTextColor();
    localLabel.font = [UIFont systemFontOfSize:16];
    UIButton *save = [UIButton buttonWithType:UIButtonTypeSystem];
    [save setTitle:MDText(@"common.save") forState:UIControlStateNormal];
    save.backgroundColor = MDAccentColor();
    [save setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    save.layer.cornerRadius = 8;
    save.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [save addTarget:self action:@selector(save) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *view in @[self.nameField, self.emojiField, localLabel, self.localSwitch, save]) [self.view addSubview:view];
    self.nameField.frame = CGRectMake(24, 24, self.view.bounds.size.width - 48, 40);
    self.emojiField.frame = CGRectMake(24, 80, self.view.bounds.size.width - 48, 40);
    localLabel.frame = CGRectMake(24, 140, 220, 32);
    self.localSwitch.frame = CGRectMake(self.view.bounds.size.width - 80, 140, 60, 32);
    save.frame = CGRectMake(24, 200, self.view.bounds.size.width - 48, 46);
    self.nameField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.emojiField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    save.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.localSwitch.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.cancel") style:UIBarButtonItemStylePlain target:self action:@selector(close)];
}

- (UITextField *)field:(NSString *)text placeholder:(NSString *)placeholder {
    UITextField *field = [[UITextField alloc] init];
    field.text = text;
    field.placeholder = placeholder;
    field.textColor = MDTextColor();
    field.backgroundColor = MDFieldColor();
    field.borderStyle = UITextBorderStyleRoundedRect;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.keyboardAppearance = UIKeyboardAppearanceDark;
    field.font = [UIFont systemFontOfSize:17];
    return field;
}

- (void)save {
    NSString *name = self.nameField.text;
    if (self.profileID.length) {
        [[LibraryStore sharedStore] updateProfile:self.profileID name:name emoji:self.emojiField.text localOnly:self.localSwitch.on];
    } else {
        [[LibraryStore sharedStore] addProfileNamed:name emoji:self.emojiField.text localOnly:self.localSwitch.on];
    }
    [self close];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

@end

@interface ProfilePickerViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (strong, nonatomic) UICollectionView *collectionView;
@property (strong, nonatomic) NSArray *profiles;
@property (nonatomic) BOOL pressAdded;
@end

@implementation ProfilePickerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.title = MDText(@"picker.title");
    self.edgesForExtendedLayout = UIRectEdgeNone;
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    self.collectionView = [[UICollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:layout];
    self.collectionView.backgroundColor = MDBackgroundColor();
    self.collectionView.dataSource = self;
    self.collectionView.delegate = self;
    self.collectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.collectionView registerClass:[ProfileCell class] forCellWithReuseIdentifier:@"profile"];
    [self.view addSubview:self.collectionView];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"reader.settings") style:UIBarButtonItemStylePlain target:self action:@selector(openSettings)];
    if (self.presentingViewController || self.navigationController.presentingViewController) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.close") style:UIBarButtonItemStylePlain target:self action:@selector(close)];
    } else {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"server.title") style:UIBarButtonItemStylePlain target:self action:@selector(openServer)];
    }
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:MDProfileDidChangeNotification object:nil];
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

- (void)reload {
    self.profiles = [[LibraryStore sharedStore] profiles];
    [self.collectionView reloadData];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.profiles.count + 1;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    ProfileCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"profile" forIndexPath:indexPath];
    if (indexPath.item == (NSInteger)self.profiles.count) {
        cell.badge.backgroundColor = MDFieldColor();
        cell.badge.text = @"+";
        cell.nameLabel.text = MDText(@"picker.new");
        return cell;
    }
    NSDictionary *profile = self.profiles[indexPath.item];
    cell.badge.backgroundColor = MDProfileColor(MDInt(profile[@"color"]));
    NSString *emoji = MDString(profile[@"emoji"]);
    if (emoji.length) cell.badge.text = emoji;
    else {
        NSString *name = MDString(profile[@"name"]);
        cell.badge.text = name.length ? [[name substringToIndex:1] uppercaseString] : @"?";
    }
    NSString *suffix = MDBool(profile[@"localOnly"]) ? MDText(@"picker.localLine") : @"";
    cell.nameLabel.text = [MDString(profile[@"name"]) stringByAppendingString:suffix];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.item == (NSInteger)self.profiles.count) {
        [self edit:nil];
        return;
    }
    NSString *identifier = MDString(self.profiles[indexPath.item][@"id"]);
    if ([[LibraryStore sharedStore] pinHashForProfile:identifier].length) {
        [self askPIN:identifier];
        return;
    }
    [self enterProfile:identifier];
}

- (void)enterProfile:(NSString *)identifier {
    [[LibraryStore sharedStore] setCurrentProfileID:identifier];
    if (self.navigationController.presentingViewController) {
        [self close];
        return;
    }
    AppDelegate *app = (AppDelegate *)[UIApplication sharedApplication].delegate;
    [app enterApplication];
}

- (void)askPIN:(NSString *)identifier {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"common.pin") message:MDText(@"picker.pinMessage") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.secureTextEntry = YES;
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.placeholder = MDText(@"common.pin");
    }];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.enter") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        if ([[LibraryStore sharedStore] profile:identifier acceptsPIN:alert.textFields.firstObject.text]) [self enterProfile:identifier];
        else MDPresentError(self, MDText(@"error.pin"));
    }]];
    [self presentViewController:alert animated:YES completion:^{
        [alert.textFields.firstObject becomeFirstResponder];
    }];
}

- (void)edit:(NSString *)profileID {
    if (!profileID.length) {
        OnboardingViewController *onboarding = [[OnboardingViewController alloc] init];
        UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:onboarding];
        MDStyleNavigationBar(navigation.navigationBar);
        navigation.modalPresentationStyle = UIModalPresentationFormSheet;
        [self presentViewController:navigation animated:YES completion:nil];
        return;
    }
    ProfileEditor *editor = [[ProfileEditor alloc] init];
    editor.profileID = profileID;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:editor];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (BOOL)collectionView:(UICollectionView *)collectionView shouldShowMenuForItemAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.item < (NSInteger)self.profiles.count;
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *indexPath = [self.collectionView indexPathForItemAtPoint:[gesture locationInView:self.collectionView]];
    if (!indexPath || indexPath.item >= (NSInteger)self.profiles.count) return;
    NSDictionary *profile = self.profiles[indexPath.item];
    NSString *identifier = MDString(profile[@"id"]);
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDString(profile[@"name"]) message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.edit") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [ProfileEditViewController askPIN:identifier presenter:self accepted:^{
            ProfileEditViewController *edit = [[ProfileEditViewController alloc] init];
            edit.profileID = identifier;
            [self.navigationController pushViewController:edit animated:YES];
        }];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"settings.deleteProfile") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [ProfileEditViewController requestDeleteOfProfile:identifier presenter:self sourceView:self.view];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = self.view;
    alert.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2.0, self.view.bounds.size.height / 2.0, 1, 1);
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)openServer {
    ServerSetupViewController *setup = [[ServerSetupViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:setup];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)openSettings {
    SettingsViewController *settings = [[SettingsViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:settings];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.navigationController.presentingViewController && ![[APIClient sharedClient] password].length) {
        [self openServer];
    }
    if (!self.pressAdded) {
        self.pressAdded = YES;
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
        [self.collectionView addGestureRecognizer:press];
    }
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = collectionView.bounds.size.width;
    NSInteger columns = width >= 700 ? 4 : 2;
    CGFloat item = floor((width - 24) / columns);
    return CGSizeMake(item, item * 0.95);
}

- (UIEdgeInsets)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout insetForSectionAtIndex:(NSInteger)section {
    return UIEdgeInsetsMake(24, 12, 24, 12);
}

@end
