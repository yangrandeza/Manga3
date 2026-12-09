#import "MDLocale.h"
#import "OnboardingViewController.h"
#import "LibraryStore.h"
#import "MDLanguages.h"
#import "MDUI.h"

@interface OnboardingViewController ()
@property (nonatomic) NSInteger step;
@property (copy, nonatomic) NSString *name;
@property (nonatomic) NSInteger color;
@property (strong, nonatomic) NSMutableArray *languages;
@property (strong, nonatomic) NSMutableArray *ratings;
@property (copy, nonatomic) NSString *mode;
@property (nonatomic) BOOL localOnly;
@property (copy, nonatomic) NSString *pin;
@property (strong, nonatomic) UILabel *titleLabel;
@property (strong, nonatomic) UILabel *bodyLabel;
@property (strong, nonatomic) UIView *form;
@end

@implementation OnboardingViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MDBackgroundColor();
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.name = @"";
    self.languages = [@[@"pt-br"] mutableCopy];
    self.ratings = [@[@"safe", @"suggestive", @"erotica"] mutableCopy];
    self.mode = @"rtl";
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.font = [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];
    self.titleLabel.textColor = MDTextColor();
    self.bodyLabel = [[UILabel alloc] init];
    self.bodyLabel.font = [UIFont systemFontOfSize:15];
    self.bodyLabel.textColor = MDSecondaryColor();
    self.bodyLabel.numberOfLines = 0;
    self.form = [[UIView alloc] init];
    [self.view addSubview:self.titleLabel];
    [self.view addSubview:self.bodyLabel];
    [self.view addSubview:self.form];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.skip") style:UIBarButtonItemStylePlain target:self action:@selector(skip)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.next") style:UIBarButtonItemStyleDone target:self action:@selector(advance)];
    [self showStep];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    self.titleLabel.frame = CGRectMake(24, 16, width - 48, 32);
    self.bodyLabel.frame = CGRectMake(24, 52, width - 48, 48);
    self.form.frame = CGRectMake(0, 108, width, self.view.bounds.size.height - 108);
    [self layoutForm];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (void)showStep {
    NSArray *titles = @[MDText(@"onboard.who"), MDText(@"settings.mangaLanguages"), MDText(@"onboard.content"), MDText(@"onboard.how")];
    NSArray *bodies = @[
        MDText(@"onboard.whoBody"),
        MDText(@"onboard.langBody"),
        MDText(@"onboard.contentBody"),
        MDText(@"onboard.howBody")
    ];
    self.titleLabel.text = titles[self.step];
    self.bodyLabel.text = bodies[self.step];
    self.navigationItem.rightBarButtonItem.title = self.step == 3 ? MDText(@"common.create") : MDText(@"common.next");
    for (UIView *view in [self.form.subviews copy]) [view removeFromSuperview];
    if (self.step == 0) [self buildName];
    else if (self.step == 1) [self buildLanguages];
    else if (self.step == 2) [self buildRatings];
    else [self buildReading];
    [self layoutForm];
}

- (void)layoutForm {
    CGFloat y = 8;
    CGFloat width = self.form.bounds.size.width;
    if (width < 2) return;
    CGFloat swatchX = 24;
    for (UIView *view in self.form.subviews) {
        if (view.tag >= 100) {
            view.frame = CGRectMake(swatchX, y, 36, 36);
            view.layer.cornerRadius = 18;
            swatchX += 44;
            continue;
        }
        if (swatchX > 24) {
            y += 44;
            swatchX = 24;
        }
        CGFloat height = [view isKindOfClass:[UITextField class]] ? 40 : 44;
        view.frame = CGRectMake(24, y, width - 48, height);
        y += height + 8;
    }
}

- (UIButton *)choice:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:MDTextColor() forState:UIControlStateNormal];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.titleLabel.font = [UIFont systemFontOfSize:17];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    button.tag = 7;
    return button;
}

- (void)buildName {
    UITextField *field = [[UITextField alloc] init];
    field.placeholder = MDText(@"common.name");
    field.text = self.name;
    field.borderStyle = UITextBorderStyleRoundedRect;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.tag = 11;
    [field addTarget:self action:@selector(nameChanged:) forControlEvents:UIControlEventEditingChanged];
    [self.form addSubview:field];
    for (NSInteger index = 0; index < 8; index++) {
        UIButton *swatch = [UIButton buttonWithType:UIButtonTypeCustom];
        swatch.backgroundColor = MDProfileColor(index);
        swatch.tag = 100 + index;
        swatch.layer.borderWidth = index == self.color ? 3 : 0;
        swatch.layer.borderColor = [UIColor blackColor].CGColor;
        [swatch addTarget:self action:@selector(pickColor:) forControlEvents:UIControlEventTouchUpInside];
        [self.form addSubview:swatch];
    }
}

- (void)nameChanged:(UITextField *)field { self.name = field.text ?: @""; }

- (void)pickColor:(UIButton *)button {
    self.color = button.tag - 100;
    [self showStep];
}

- (void)buildLanguages {
    NSArray *codes = @[@"pt-br", @"en", @"es", @"es-la", @"ja", @"ko", @"zh", @"fr"];
    for (NSString *code in codes) {
        BOOL on = [self.languages containsObject:code];
        NSString *title = [NSString stringWithFormat:@"%@ %@", on ? @"✓" : @"○", [MDLanguages nativeNameForCode:code]];
        UIButton *button = [self choice:title action:@selector(toggleLanguage:)];
        button.accessibilityLabel = code;
        [self.form addSubview:button];
    }
}

- (void)toggleLanguage:(UIButton *)button {
    NSString *code = button.accessibilityLabel;
    if ([self.languages containsObject:code]) {
        if (self.languages.count > 1) [self.languages removeObject:code];
    } else {
        [self.languages addObject:code];
    }
    [self showStep];
}

- (void)buildRatings {
    NSArray *rows = @[
        @[@"safe", MDText(@"rating.safe")],
        @[@"suggestive", MDText(@"rating.suggestive")],
        @[@"erotica", MDText(@"rating.erotica")],
        @[@"pornographic", MDText(@"rating.pornographic")]
    ];
    for (NSArray *row in rows) {
        BOOL on = [self.ratings containsObject:row[0]];
        UIButton *button = [self choice:[NSString stringWithFormat:@"%@ %@", on ? @"✓" : @"○", row[1]] action:@selector(toggleRating:)];
        button.accessibilityLabel = row[0];
        [self.form addSubview:button];
    }
}

- (void)toggleRating:(UIButton *)button {
    NSString *code = button.accessibilityLabel;
    if ([self.ratings containsObject:code]) {
        if (self.ratings.count > 1) [self.ratings removeObject:code];
    } else {
        [self.ratings addObject:code];
    }
    [self showStep];
}

- (void)buildReading {
    for (NSArray *row in @[@[@"rtl", MDText(@"mode.rtlLong")], @[@"ltr", MDText(@"mode.western")], @[@"vertical", MDText(@"mode.vertical")]]) {
        BOOL on = [self.mode isEqualToString:row[0]];
        UIButton *button = [self choice:[NSString stringWithFormat:@"%@ %@", on ? @"✓" : @"○", row[1]] action:@selector(pickMode:)];
        button.accessibilityLabel = row[0];
        [self.form addSubview:button];
    }
    UIButton *local = [self choice:[NSString stringWithFormat:MDText(@"onboard.local"), self.localOnly ? @"✓" : @"○"] action:@selector(toggleLocal)];
    [self.form addSubview:local];
    UITextField *pin = [[UITextField alloc] init];
    pin.placeholder = MDText(@"onboard.pinPlaceholder");
    pin.keyboardType = UIKeyboardTypeNumberPad;
    pin.secureTextEntry = YES;
    pin.borderStyle = UITextBorderStyleRoundedRect;
    pin.text = self.pin;
    pin.tag = 12;
    [pin addTarget:self action:@selector(pinChanged:) forControlEvents:UIControlEventEditingChanged];
    [self.form addSubview:pin];
}

- (void)pickMode:(UIButton *)button { self.mode = button.accessibilityLabel; [self showStep]; }
- (void)toggleLocal { self.localOnly = !self.localOnly; [self showStep]; }
- (void)pinChanged:(UITextField *)field { self.pin = field.text ?: @""; }

- (void)advance {
    if (self.step < 3) {
        self.step += 1;
        [self showStep];
        return;
    }
    [self createWithDefaults:NO];
}

- (void)skip { [self createWithDefaults:YES]; }

- (void)createWithDefaults:(BOOL)defaults {
    NSString *name = defaults ? @"" : self.name;
    NSString *identifier = [[LibraryStore sharedStore] addProfileNamed:name emoji:@"" localOnly:defaults ? NO : self.localOnly];
    [[LibraryStore sharedStore] setCurrentProfileID:identifier];
    if (!defaults) {
        [[LibraryStore sharedStore] updateProfile:identifier name:self.name.length ? self.name : MDText(@"common.profile") emoji:@"" localOnly:self.localOnly];
        [[LibraryStore sharedStore] setColor:self.color forProfile:identifier];
        BOOL guest = [[self.name.lowercaseString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] isEqualToString:@"convidado"];
        [[LibraryStore sharedStore] updatePreferences:@{
            @"languages": self.languages.count ? self.languages : @[@"pt-br"],
            @"ratings": guest ? @[@"safe", @"suggestive"] : (self.ratings.count ? self.ratings : @[@"safe", @"suggestive"]),
            @"readingMode": self.mode ?: @"rtl"
        }];
        [[LibraryStore sharedStore] setDefaultReadingMode:self.mode ?: @"rtl"];
        if (self.pin.length == 4) [[LibraryStore sharedStore] setPIN:self.pin forProfile:identifier];
        else if (self.pin.length > 0) MDPresentError(self, MDText(@"error.pinCreated"));
    }
    [[LibraryStore sharedStore] pushProfileIfShared:identifier completion:nil];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
