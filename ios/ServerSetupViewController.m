#import "MDLocale.h"
#import "ServerSetupViewController.h"
#import "APIClient.h"
#import "MDUI.h"

@interface ServerSetupViewController () <UITextFieldDelegate>
@property (strong, nonatomic) UITextField *urlField;
@property (strong, nonatomic) UITextField *passwordField;
@property (strong, nonatomic) UILabel *resultLabel;
@property (nonatomic) BOOL didFocus;
@end

@implementation ServerSetupViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = MDText(@"server.title");
    self.view.backgroundColor = [UIColor whiteColor];
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.close") style:UIBarButtonItemStylePlain target:self action:@selector(close)];

    UILabel *urlCaption = [self caption:MDText(@"server.url")];
    self.urlField = [self field:@"http://SEU-SERVIDOR:8095" secure:NO];
    self.urlField.keyboardType = UIKeyboardTypeURL;
    self.urlField.text = [[APIClient sharedClient] serverURLString];
    UILabel *passwordCaption = [self caption:MDText(@"common.password")];
    self.passwordField = [self field:MDText(@"server.password") secure:YES];
    self.passwordField.text = [[APIClient sharedClient] password];
    UIButton *save = [self button:MDText(@"common.save") filled:YES action:@selector(save)];
    UIButton *test = [self button:MDText(@"settings.test") filled:NO action:@selector(testConnection)];
    self.resultLabel = [[UILabel alloc] init];
    self.resultLabel.numberOfLines = 0;
    self.resultLabel.font = [UIFont systemFontOfSize:15];
    self.resultLabel.textColor = [UIColor blackColor];
    self.resultLabel.text = MDText(@"server.localNote");
    NSArray *views = @[urlCaption, self.urlField, passwordCaption, self.passwordField, save, test, self.resultLabel];
    for (UIView *view in views) [self.view addSubview:view];
    self.view.accessibilityElements = views;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = MIN(self.view.bounds.size.width - 40, 520);
    CGFloat x = (self.view.bounds.size.width - width) / 2.0;
    CGFloat y = 24;
    NSArray *subviews = self.view.subviews;
    if (subviews.count < 7) return;
    ((UIView *)subviews[0]).frame = CGRectMake(x, y, width, 18);
    y += 22;
    ((UIView *)subviews[1]).frame = CGRectMake(x, y, width, 40);
    y += 52;
    ((UIView *)subviews[2]).frame = CGRectMake(x, y, width, 18);
    y += 22;
    ((UIView *)subviews[3]).frame = CGRectMake(x, y, width, 40);
    y += 56;
    ((UIView *)subviews[4]).frame = CGRectMake(x, y, width, 46);
    y += 58;
    ((UIView *)subviews[5]).frame = CGRectMake(x, y, width, 46);
    y += 58;
    ((UIView *)subviews[6]).frame = CGRectMake(x, y, width, 72);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.didFocus) return;
    self.didFocus = YES;
    UITextField *target = self.passwordField.text.length ? self.urlField : self.passwordField;
    dispatch_async(dispatch_get_main_queue(), ^{
        [target becomeFirstResponder];
    });
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }

- (UILabel *)caption:(NSString *)text {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont boldSystemFontOfSize:13];
    label.textColor = [UIColor darkGrayColor];
    return label;
}

- (UITextField *)field:(NSString *)placeholder secure:(BOOL)secure {
    UITextField *field = [[UITextField alloc] init];
    field.placeholder = placeholder;
    field.borderStyle = UITextBorderStyleRoundedRect;
    field.backgroundColor = [UIColor colorWithWhite:0.96 alpha:1];
    field.textColor = [UIColor blackColor];
    field.secureTextEntry = secure;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.keyboardAppearance = UIKeyboardAppearanceDefault;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.delegate = self;
    field.font = [UIFont systemFontOfSize:17];
    return field;
}

- (UIButton *)button:(NSString *)title filled:(BOOL)filled action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    button.layer.cornerRadius = 8;
    button.layer.borderWidth = 1;
    button.layer.borderColor = [UIColor blackColor].CGColor;
    if (filled) {
        button.backgroundColor = [UIColor blackColor];
        [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    } else {
        [button setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    }
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.urlField) [self.passwordField becomeFirstResponder];
    else [textField resignFirstResponder];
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
        self.resultLabel.text = error;
        return;
    }
    self.resultLabel.text = MDText(@"server.saved");
}

- (void)testConnection {
    NSString *error = nil;
    if (![self saveFields:&error]) {
        self.resultLabel.text = error;
        return;
    }
    self.resultLabel.text = MDText(@"server.testing");
    [[APIClient sharedClient] checkHealth:^(BOOL ok, NSString *message) {
        if (!ok) {
            self.resultLabel.text = message;
            return;
        }
        [[APIClient sharedClient] fetchTags:^(NSArray *tags, NSError *tagError) {
            if (tagError) self.resultLabel.text = tagError.localizedDescription;
            else self.resultLabel.text = [NSString stringWithFormat:MDText(@"server.connected"), (unsigned long)tags.count];
        }];
    }];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
