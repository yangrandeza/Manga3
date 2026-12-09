#import "MDLocale.h"
#import "AppDelegate.h"
#import "APIClient.h"
#import "DownloadManager.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "LibraryViewController.h"
#import "MDUI.h"
#import "ProfilePickerViewController.h"
#import "SearchViewController.h"
#import "ServerSetupViewController.h"
#import "SettingsViewController.h"
#import "UpdatesViewController.h"
#import "HistoryViewController.h"
#import "MDIcon.h"

@interface AppDelegate ()
@property (strong, nonatomic) UITabBarController *tabs;
@end

static void MDMoveLegacyFolder(NSString *oldPath, NSString *newPath) {
    if (oldPath.length == 0 || newPath.length == 0) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDirectory = NO;
    if (![fm fileExistsAtPath:oldPath isDirectory:&isDirectory] || !isDirectory) return;
    if ([fm fileExistsAtPath:newPath]) return;
    NSString *parent = [newPath stringByDeletingLastPathComponent];
    [fm createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:nil];
    NSError *error = nil;
    if ([fm moveItemAtPath:oldPath toPath:newPath error:&error]) return;
    NSLog(@"Manga3: move of %@ failed: %@", oldPath.lastPathComponent, error);
    error = nil;
    if (![fm copyItemAtPath:oldPath toPath:newPath error:&error]) {
        NSLog(@"Manga3: copy of %@ failed: %@", oldPath.lastPathComponent, error);
    }
}

static void MDMigrateLegacyDefaults(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *library = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
    if (library.length == 0) return;
    NSString *prefs = [library stringByAppendingPathComponent:@"Preferences"];
    NSString *newName = [[[NSBundle mainBundle] bundleIdentifier] stringByAppendingString:@".plist"];
    if (newName.length == 0) return;
    NSString *newPath = [prefs stringByAppendingPathComponent:newName];
    if ([fm fileExistsAtPath:newPath]) return;
    NSArray *names = [fm contentsOfDirectoryAtPath:prefs error:nil];
    for (NSString *name in names) {
        if (![name isKindOfClass:[NSString class]] || [name isEqualToString:newName] || ![name hasSuffix:@".plist"]) continue;
        if ([name.lowercaseString rangeOfString:@"mangadex"].location == NSNotFound) continue;
        NSDictionary *old = [NSDictionary dictionaryWithContentsOfFile:[prefs stringByAppendingPathComponent:name]];
        if (![old isKindOfClass:[NSDictionary class]]) continue;
        if (old[@"MDServerURL"] == nil && old[@"MDAppPassword"] == nil && old[@"MDProxyToken"] == nil) continue;
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [old enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
            if (![key isKindOfClass:[NSString class]]) return;
            if ([defaults objectForKey:key] == nil) [defaults setObject:obj forKey:key];
        }];
        [defaults synchronize];
        return;
    }
}

static void MDMigrateLegacyData(void) {
    @try {
        NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        MDMoveLegacyFolder([support stringByAppendingPathComponent:@"MangaDex3"],
                           [support stringByAppendingPathComponent:@"Manga3"]);
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
        MDMoveLegacyFolder([caches stringByAppendingPathComponent:@"MangaDex3Covers"],
                           [caches stringByAppendingPathComponent:@"Manga3Covers"]);
        MDMigrateLegacyDefaults();
    } @catch (NSException *exception) {
        NSLog(@"Manga3: legacy data migration failed: %@", exception);
    }
}

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    MDMigrateLegacyData();
    NSURLCache *cache = [[NSURLCache alloc] initWithMemoryCapacity:(2 * 1024 * 1024)
                                                       diskCapacity:(48 * 1024 * 1024)
                                                           diskPath:@"manga3-url"];
    [NSURLCache setSharedURLCache:cache];
    [self applyTheme];
    [LibraryStore sharedStore];
    [[DownloadManager sharedManager] resumePending];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = MDBackgroundColor();
    ProfilePickerViewController *picker = [[ProfilePickerViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    MDStyleNavigationBar(navigation.navigationBar);
    self.window.rootViewController = navigation;
    [self.window makeKeyAndVisible];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(presentServerSetup) name:MDNeedsCredentialsNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appLanguageDidChange) name:MDAppLanguageDidChangeNotification object:nil];
    [[UIApplication sharedApplication] setMinimumBackgroundFetchInterval:UIApplicationBackgroundFetchIntervalMinimum];
    return YES;
}

- (void)applyTheme {
    UINavigationBar *bar = [UINavigationBar appearance];
    bar.barStyle = UIBarStyleDefault;
    bar.translucent = NO;
    bar.barTintColor = [UIColor whiteColor];
    bar.tintColor = [UIColor blackColor];
    bar.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor blackColor]};
    UITabBar *tabs = [UITabBar appearance];
    tabs.barStyle = UIBarStyleDefault;
    tabs.translucent = NO;
    tabs.barTintColor = [UIColor whiteColor];
    tabs.tintColor = [UIColor blackColor];
    [[UITabBarItem appearance] setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor darkGrayColor]} forState:UIControlStateNormal];
    [[UITabBarItem appearance] setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor blackColor]} forState:UIControlStateSelected];
    [[UITableView appearance] setBackgroundColor:[UIColor whiteColor]];
    [[UISwitch appearance] setOnTintColor:[UIColor blackColor]];
    [[UIToolbar appearance] setBarTintColor:[UIColor whiteColor]];
    [[UIToolbar appearance] setTintColor:[UIColor blackColor]];
}

- (void)returnToProfilePicker {
    self.tabs = nil;
    ProfilePickerViewController *picker = [[ProfilePickerViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    MDStyleNavigationBar(navigation.navigationBar);
    self.window.rootViewController = navigation;
}

- (void)appLanguageDidChange {
    if (!self.tabs) return;
    self.tabs = nil;
    [self enterApplication];
    self.tabs.selectedIndex = 4;
}

- (void)enterApplication {
    if (!self.tabs) {
        LibraryViewController *library = [[LibraryViewController alloc] init];
        library.tabBarItem.image = [MDIconImage icon:MDIconLibrary pointSize:24];
        UpdatesViewController *updates = [[UpdatesViewController alloc] init];
        updates.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.updates") image:[MDIconImage icon:MDIconUpdates pointSize:24] tag:1];
        HistoryViewController *history = [[HistoryViewController alloc] init];
        history.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.history") image:[MDIconImage icon:MDIconHistory pointSize:24] tag:2];
        SearchViewController *search = [[SearchViewController alloc] init];
        search.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.search") image:[MDIconImage icon:MDIconSearch pointSize:24] tag:3];
        SettingsViewController *settings = [[SettingsViewController alloc] init];
        settings.tabBarItem = [[UITabBarItem alloc] initWithTitle:MDText(@"tab.more") image:[MDIconImage icon:MDIconSettings pointSize:24] tag:4];
        UINavigationController *libraryNav = [[UINavigationController alloc] initWithRootViewController:library];
        UINavigationController *updatesNav = [[UINavigationController alloc] initWithRootViewController:updates];
        UINavigationController *historyNav = [[UINavigationController alloc] initWithRootViewController:history];
        UINavigationController *searchNav = [[UINavigationController alloc] initWithRootViewController:search];
        UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:settings];
        for (UINavigationController *navigation in @[libraryNav, updatesNav, historyNav, searchNav, settingsNav]) {
            MDStyleNavigationBar(navigation.navigationBar);
        }
        self.tabs = [[UITabBarController alloc] init];
        self.tabs.viewControllers = @[libraryNav, updatesNav, historyNav, searchNav, settingsNav];
        self.tabs.tabBar.barStyle = UIBarStyleDefault;
    }
    self.window.rootViewController = self.tabs;
    NSDictionary *profile = [[LibraryStore sharedStore] currentProfile];
    if (!MDBool(profile[@"localOnly"]) && MDBool(profile[@"syncEnabled"]) && [[APIClient sharedClient] hasServer]) {
        [[LibraryStore sharedStore] synchronizeWithCompletion:nil];
    }
    if (![[APIClient sharedClient] password].length || ![[APIClient sharedClient] hasServer]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self presentServerSetup];
        });
    }
}

- (void)presentServerSetup {
    UIViewController *top = self.window.rootViewController;
    if (!top) return;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:[UINavigationController class]]) {
        UIViewController *visible = [(UINavigationController *)top visibleViewController];
        if ([visible isKindOfClass:[ServerSetupViewController class]]) {
            return;
        }
    }
    ServerSetupViewController *setup = [[ServerSetupViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:setup];
    MDStyleNavigationBar(navigation.navigationBar);
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [top presentViewController:navigation animated:YES completion:nil];
}

- (void)application:(UIApplication *)application performFetchWithCompletionHandler:(void (^)(UIBackgroundFetchResult))completionHandler {
    [[DownloadManager sharedManager] enqueueSavedIfNeeded];
    completionHandler(UIBackgroundFetchResultNewData);
}

- (void)applicationDidReceiveMemoryWarning:(UIApplication *)application {
    [[ImageLoader sharedLoader] purge];
}

@end
