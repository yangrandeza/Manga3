#import "MDLocale.h"
#import "ReaderViewController.h"
#import "ChapterPickerViewController.h"
#import "APIClient.h"
#import "ImageLoader.h"
#import "LibraryStore.h"
#import "MDUI.h"

@class MDPageViewController;

@protocol MDPageDelegate <NSObject>
- (void)pageController:(MDPageViewController *)page didTapFraction:(CGFloat)fraction;
@end

@interface MDPageViewController : UIViewController <UIScrollViewDelegate>
@property (nonatomic) NSInteger pageIndex;
@property (copy, nonatomic) NSString *imagePath;
@property (copy, nonatomic) NSString *secondPath;
@property (nonatomic) BOOL nextOnLeft;
@property (weak, nonatomic) id<MDPageDelegate> pageDelegate;
@property (strong, nonatomic) UIScrollView *scrollView;
@property (strong, nonatomic) UIView *canvas;
@property (strong, nonatomic) UIImageView *imageView;
@property (strong, nonatomic) UIImageView *secondImageView;
@property (strong, nonatomic) UIActivityIndicatorView *indicator;
@property (strong, nonatomic) UILabel *messageLabel;
@property (strong, nonatomic) UIButton *retryButton;
@property (strong, nonatomic) NSURLSessionTask *task;
@property (nonatomic) NSInteger generation;
@property (nonatomic) BOOL loaded;
@property (nonatomic) CGSize fittedBounds;
- (void)releaseImageIfOffscreen;
@end

@implementation MDPageViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.automaticallyAdjustsScrollViewInsets = NO;
    self.scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scrollView.delegate = self;
    self.scrollView.minimumZoomScale = 1.0;
    self.scrollView.maximumZoomScale = 3.0;
    self.scrollView.bouncesZoom = YES;
    self.scrollView.backgroundColor = [UIColor blackColor];
    self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scrollView];
    self.canvas = [[UIView alloc] init];
    [self.scrollView addSubview:self.canvas];
    self.imageView = [[UIImageView alloc] init];
    self.imageView.contentMode = UIViewContentModeScaleAspectFit;
    [self.canvas addSubview:self.imageView];
    self.secondImageView = [[UIImageView alloc] init];
    self.secondImageView.contentMode = UIViewContentModeScaleAspectFit;
    self.secondImageView.hidden = YES;
    [self.canvas addSubview:self.secondImageView];
    self.indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.indicator.hidesWhenStopped = YES;
    [self.view addSubview:self.indicator];
    self.messageLabel = [[UILabel alloc] init];
    self.messageLabel.textColor = [UIColor whiteColor];
    self.messageLabel.textAlignment = NSTextAlignmentCenter;
    self.messageLabel.numberOfLines = 0;
    self.messageLabel.hidden = YES;
    [self.view addSubview:self.messageLabel];
    self.retryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.retryButton setTitle:MDText(@"common.retry") forState:UIControlStateNormal];
    [self.retryButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.retryButton.hidden = YES;
    [self.retryButton addTarget:self action:@selector(retry) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.retryButton];
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
    doubleTap.numberOfTapsRequired = 2;
    UITapGestureRecognizer *singleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    [singleTap requireGestureRecognizerToFail:doubleTap];
    [self.scrollView addGestureRecognizer:doubleTap];
    [self.scrollView addGestureRecognizer:singleTap];
    [self loadImage];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scrollView.frame = self.view.bounds;
    self.indicator.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
    self.messageLabel.frame = CGRectMake(24, CGRectGetMidY(self.view.bounds) - 36, self.view.bounds.size.width - 48, 48);
    self.retryButton.frame = CGRectMake((self.view.bounds.size.width - 200) / 2.0, CGRectGetMaxY(self.messageLabel.frame) + 4, 200, 36);
    if (self.scrollView.zoomScale <= 1.01 && !CGSizeEqualToSize(self.scrollView.bounds.size, self.fittedBounds)) [self fitImage];
    else if (self.scrollView.zoomScale > 1.01) [self centerImage];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.loaded) [self loadImage];
}

- (void)loadImage {
    if (self.loaded || self.imagePath.length == 0) return;
    self.messageLabel.hidden = YES;
    self.retryButton.hidden = YES;
    [self.indicator startAnimating];
    [self.task cancel];
    NSInteger generation = ++self.generation;
    __weak MDPageViewController *weakSelf = self;
    self.task = [[ImageLoader sharedLoader] loadPath:self.imagePath page:YES completion:^(UIImage *image) {
        MDPageViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.generation != generation) return;
        [strongSelf.indicator stopAnimating];
        if (!image) {
            strongSelf.messageLabel.text = MDText(@"reader.pageFailed");
            strongSelf.messageLabel.hidden = NO;
            strongSelf.retryButton.hidden = NO;
            return;
        }
        strongSelf.imageView.image = image;
        strongSelf.loaded = YES;
        strongSelf.fittedBounds = CGSizeZero;
        if (strongSelf.secondPath.length) {
            [[ImageLoader sharedLoader] loadPath:strongSelf.secondPath page:YES completion:^(UIImage *second) {
                strongSelf.secondImageView.image = second;
                strongSelf.secondImageView.hidden = second == nil;
                strongSelf.fittedBounds = CGSizeZero;
                [strongSelf.view setNeedsLayout];
            }];
        }
        [strongSelf.view setNeedsLayout];
    }];
}

- (void)retry { self.loaded = NO; [self loadImage]; }

- (void)fitImage {
    UIImage *image = self.imageView.image;
    CGSize bounds = self.scrollView.bounds.size;
    if (!image || bounds.width < 1 || bounds.height < 1 || image.size.width < 1) return;
    if (fabs(self.scrollView.zoomScale - 1.0) > 0.01) self.scrollView.zoomScale = 1.0;
    CGFloat scale = MIN(bounds.width / image.size.width, bounds.height / image.size.height);
    CGSize size = CGSizeMake(floor(image.size.width * scale), floor(image.size.height * scale));
    self.canvas.transform = CGAffineTransformIdentity;
    if (self.secondImageView.image) {
        CGFloat half = floor(bounds.width / 2.0);
        CGFloat height = bounds.height;
        self.canvas.frame = CGRectMake(0, 0, bounds.width, height);
        self.secondImageView.hidden = NO;
        if (self.nextOnLeft) {
            self.secondImageView.frame = CGRectMake(0, 0, half, height);
            self.imageView.frame = CGRectMake(half, 0, bounds.width - half, height);
        } else {
            self.imageView.frame = CGRectMake(0, 0, half, height);
            self.secondImageView.frame = CGRectMake(half, 0, bounds.width - half, height);
        }
        self.scrollView.contentSize = bounds;
        self.fittedBounds = bounds;
        return;
    }
    self.secondImageView.hidden = YES;
    self.canvas.frame = CGRectMake(0, 0, size.width, size.height);
    self.imageView.frame = self.canvas.bounds;
    self.scrollView.contentSize = size;
    [self centerImage];
    self.fittedBounds = bounds;
}

- (void)centerImage {
    CGSize bounds = self.scrollView.bounds.size;
    CGSize size = self.canvas.frame.size;
    CGFloat x = size.width < bounds.width ? (bounds.width - size.width) * 0.5 : 0;
    CGFloat y = size.height < bounds.height ? (bounds.height - size.height) * 0.5 : 0;
    self.canvas.center = CGPointMake(size.width * 0.5 + x, size.height * 0.5 + y);
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView { return self.canvas; }
- (void)scrollViewDidZoom:(UIScrollView *)scrollView { [self centerImage]; }

- (void)handleTap:(UITapGestureRecognizer *)tap {
    if (tap.state != UIGestureRecognizerStateEnded) return;
    CGFloat width = MAX(self.view.bounds.size.width, 1);
    [self.pageDelegate pageController:self didTapFraction:[tap locationInView:self.view].x / width];
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)tap {
    if (tap.state != UIGestureRecognizerStateEnded || !self.imageView.image) return;
    if (self.scrollView.zoomScale > 1.05) {
        [self.scrollView setZoomScale:1 animated:YES];
        return;
    }
    CGPoint point = [tap locationInView:self.imageView];
    CGFloat width = self.scrollView.bounds.size.width / 2.0;
    CGFloat height = self.scrollView.bounds.size.height / 2.0;
    [self.scrollView zoomToRect:CGRectMake(point.x - width / 2.0, point.y - height / 2.0, width, height) animated:YES];
}

- (void)releaseImageIfOffscreen {
    if (self.isViewLoaded && self.view.window) {
        CGRect frame = [self.view convertRect:self.view.bounds toView:nil];
        if (CGRectIntersectsRect(frame, [UIScreen mainScreen].bounds)) return;
    }
    self.generation += 1;
    [self.task cancel];
    self.task = nil;
    self.imageView.image = nil;
    self.loaded = NO;
    self.scrollView.zoomScale = 1;
    self.fittedBounds = CGSizeZero;
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    [self releaseImageIfOffscreen];
}

@end

@interface MDStripCell : UITableViewCell <UIScrollViewDelegate>
@property (strong, nonatomic) UIScrollView *zoomView;
@property (strong, nonatomic) UIImageView *pageView;
@property (strong, nonatomic) UIActivityIndicatorView *spinner;
@property (strong, nonatomic) NSURLSessionTask *task;
@property (nonatomic) NSInteger generation;
- (void)showPath:(NSString *)path;
@end

@implementation MDStripCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor blackColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _zoomView = [[UIScrollView alloc] init];
        _zoomView.delegate = self;
        _zoomView.minimumZoomScale = 1;
        _zoomView.maximumZoomScale = 3;
        _zoomView.bouncesZoom = YES;
        [self.contentView addSubview:_zoomView];
        _pageView = [[UIImageView alloc] init];
        _pageView.contentMode = UIViewContentModeScaleAspectFit;
        [_zoomView addSubview:_pageView];
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        [self.contentView addSubview:_spinner];
        UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(zoomDoubleTap)];
        doubleTap.numberOfTapsRequired = 2;
        [_zoomView addGestureRecognizer:doubleTap];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.zoomView.frame = self.contentView.bounds;
    self.pageView.frame = self.zoomView.bounds;
    self.zoomView.contentSize = self.zoomView.bounds.size;
    self.spinner.center = CGPointMake(CGRectGetMidX(self.contentView.bounds), CGRectGetMidY(self.contentView.bounds));
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView { return self.pageView; }

- (void)zoomDoubleTap {
    [self.zoomView setZoomScale:self.zoomView.zoomScale > 1.05 ? 1 : 2 animated:YES];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.task cancel];
    self.task = nil;
    self.generation += 1;
    self.pageView.image = nil;
    self.zoomView.zoomScale = 1;
}

- (void)showPath:(NSString *)path {
    [self.task cancel];
    self.task = nil;
    NSInteger generation = ++self.generation;
    [self.spinner startAnimating];
    __weak MDStripCell *weakSelf = self;
    self.task = [[ImageLoader sharedLoader] loadPath:path page:YES completion:^(UIImage *image) {
        MDStripCell *cell = weakSelf;
        if (!cell || cell.generation != generation) return;
        [cell.spinner stopAnimating];
        cell.pageView.image = image;
    }];
}

@end

@interface ReaderViewController () <UIPageViewControllerDataSource, UIPageViewControllerDelegate, MDPageDelegate, UITableViewDataSource, UITableViewDelegate>
@property (copy, nonatomic) NSString *chapterID;
@property (copy, nonatomic) NSString *chapterTitle;
@property (copy, nonatomic) NSString *mangaID;
@property (copy, nonatomic) NSString *mangaTitle;
@property (copy, nonatomic) NSString *mode;
@property (nonatomic) NSInteger startPage;
@property (strong, nonatomic) NSMutableArray *paths;
@property (strong, nonatomic) NSMutableDictionary *heights;
@property (strong, nonatomic) UIPageViewController *pageController;
@property (strong, nonatomic) UITableView *strip;
@property (strong, nonatomic) UIActivityIndicatorView *indicator;
@property (strong, nonatomic) UILabel *messageLabel;
@property (nonatomic) NSInteger currentIndex;
@property (nonatomic) BOOL turning;
@property (nonatomic) BOOL chromeHidden;
@property (nonatomic) BOOL spread;
@property (strong, nonatomic) UISlider *pageSlider;
@property (strong, nonatomic) UIView *bottomBar;
@property (strong, nonatomic) UILabel *pageLabel;
@property (strong, nonatomic) UIButton *titleButton;
@property (strong, nonatomic) NSTimer *chromeTimer;
@property (strong, nonatomic) UIView *nightOverlay;
@end

@implementation ReaderViewController

- (instancetype)initWithChapterID:(NSString *)chapterID title:(NSString *)title mangaID:(NSString *)mangaID mangaTitle:(NSString *)mangaTitle startPage:(NSInteger)startPage {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _chapterID = [chapterID copy];
        _chapterTitle = [title copy];
        _mangaID = [mangaID copy];
        _mangaTitle = [mangaTitle copy];
        _startPage = startPage;
        _paths = [NSMutableArray array];
        _heights = [NSMutableDictionary dictionary];
        _mode = [[[LibraryStore sharedStore] readingModeForManga:mangaID] copy];
        if (!_mode.length) _mode = @"rtl";
        _spread = [[LibraryStore sharedStore] spreadEnabled];
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.automaticallyAdjustsScrollViewInsets = NO;
    self.edgesForExtendedLayout = UIRectEdgeAll;
    self.titleButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.titleButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.titleButton.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.titleButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [self.titleButton addTarget:self action:@selector(openChapterList) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = self.titleButton;
    self.indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.indicator.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
    self.indicator.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [self.indicator startAnimating];
    [self.view addSubview:self.indicator];
    self.messageLabel = [[UILabel alloc] initWithFrame:CGRectMake(24, 0, self.view.bounds.size.width - 48, 80)];
    self.messageLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    self.messageLabel.center = self.view.center;
    self.messageLabel.textColor = [UIColor whiteColor];
    self.messageLabel.textAlignment = NSTextAlignmentCenter;
    self.messageLabel.numberOfLines = 0;
    self.messageLabel.hidden = YES;
    [self.view addSubview:self.messageLabel];
    CGFloat width = self.view.bounds.size.width;
    self.bottomBar = [[UIView alloc] initWithFrame:CGRectMake(0, self.view.bounds.size.height - 72, width, 72)];
    self.bottomBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.bottomBar.backgroundColor = [UIColor colorWithWhite:0 alpha:0.88];
    [self.view addSubview:self.bottomBar];
    self.pageLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 6, width - 120, 22)];
    self.pageLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.pageLabel.textColor = [UIColor whiteColor];
    self.pageLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.pageLabel.text = [NSString stringWithFormat:MDText(@"reader.page"), (long)1, (long)1];
    [self.bottomBar addSubview:self.pageLabel];
    UIButton *settings = [UIButton buttonWithType:UIButtonTypeSystem];
    settings.frame = CGRectMake(width - 96, 4, 80, 26);
    settings.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [settings setTitle:MDText(@"reader.settings") forState:UIControlStateNormal];
    [settings setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [settings addTarget:self action:@selector(showReaderTools) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:settings];
    self.pageSlider = [[UISlider alloc] initWithFrame:CGRectMake(16, 34, width - 32, 31)];
    self.pageSlider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.pageSlider.minimumTrackTintColor = [UIColor whiteColor];
    [self.pageSlider addTarget:self action:@selector(scheduleChromeHide) forControlEvents:UIControlEventTouchDown];
    [self.pageSlider addTarget:self action:@selector(sliderMoved) forControlEvents:UIControlEventValueChanged];
    [self.pageSlider addTarget:self action:@selector(sliderFinished) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [self.bottomBar addSubview:self.pageSlider];
    self.nightOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    self.nightOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.nightOverlay.backgroundColor = [UIColor blackColor];
    self.nightOverlay.alpha = 0;
    self.nightOverlay.userInteractionEnabled = NO;
    [self.view addSubview:self.nightOverlay];
    if (MDBool([[LibraryStore sharedStore] preferencesForProfile:nil][@"night"])) self.nightOverlay.alpha = 0.45;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(imageQualityDidChange) name:MDImageQualityDidChangeNotification object:nil];
    [self.view bringSubviewToFront:self.bottomBar];
    if ([[LibraryStore sharedStore] useDownloadedChapter:self.chapterID]) {
        NSInteger count = 0;
        while ([[NSFileManager defaultManager] fileExistsAtPath:[[LibraryStore sharedStore] fileForChapter:self.chapterID page:count]]) {
            [self.paths addObject:[[LibraryStore sharedStore] fileForChapter:self.chapterID page:count]];
            count++;
        }
        [self.indicator stopAnimating];
        [self showPages];
    } else {
        [self loadRemotePages];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self.chromeTimer invalidate];
}

- (void)imageQualityDidChange {
    [[ImageLoader sharedLoader] purgePages];
    if ([[LibraryStore sharedStore] useDownloadedChapter:self.chapterID]) return;
    [self.paths removeAllObjects];
    [self.heights removeAllObjects];
    self.messageLabel.hidden = YES;
    [self.indicator startAnimating];
    [self loadRemotePages];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationController.navigationBar.barStyle = UIBarStyleBlack;
    self.navigationController.navigationBar.translucent = YES;
    [self.navigationController setNavigationBarHidden:self.chromeHidden animated:animated];
    [self scheduleChromeHide];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.chromeTimer invalidate];
    self.chromeTimer = nil;
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    self.navigationController.navigationBar.translucent = NO;
    [self rememberPage:self.currentIndex];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (BOOL)prefersStatusBarHidden { return self.chromeHidden; }
- (UIStatusBarAnimation)preferredStatusBarUpdateAnimation { return UIStatusBarAnimationFade; }

- (BOOL)vertical { return [self.mode isEqualToString:@"vertical"]; }
- (BOOL)rightToLeft { return ![self.mode isEqualToString:@"ltr"] && !self.vertical; }

- (void)loadRemotePages {
    [[APIClient sharedClient] fetchPagesForChapter:self.chapterID completion:^(NSDictionary *result, NSError *error) {
        [self.indicator stopAnimating];
        if (error) {
            self.messageLabel.text = error.localizedDescription;
            self.messageLabel.hidden = NO;
            return;
        }
        for (id page in [result[@"pages"] isKindOfClass:[NSArray class]] ? result[@"pages"] : nil) {
            if ([page isKindOfClass:[NSDictionary class]] && MDString(page[@"url"]).length) [self.paths addObject:MDString(page[@"url"])];
        }
        [self showPages];
    }];
}

- (void)showPages {
    if (self.paths.count == 0) {
        self.messageLabel.text = MDText(@"reader.noPages");
        self.messageLabel.hidden = NO;
        return;
    }
    self.currentIndex = MIN(MAX(self.startPage, 0), (NSInteger)self.paths.count - 1);
    [self installSurface];
    [self updateTitle];
    [self rememberPage:self.currentIndex];
}

- (void)installSurface {
    [self.pageController.view removeFromSuperview];
    [self.pageController removeFromParentViewController];
    self.pageController = nil;
    [self.strip removeFromSuperview];
    self.strip = nil;
    if (self.vertical) {
        self.strip = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
        self.strip.backgroundColor = [UIColor blackColor];
        self.strip.separatorStyle = UITableViewCellSeparatorStyleNone;
        self.strip.dataSource = self;
        self.strip.delegate = self;
        self.strip.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.strip.rowHeight = 480;
        [self.strip registerClass:[MDStripCell class] forCellReuseIdentifier:@"strip"];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(stripTapped:)];
        tap.cancelsTouchesInView = NO;
        [self.strip addGestureRecognizer:tap];
        [self.view insertSubview:self.strip belowSubview:self.indicator];
        if (self.currentIndex > 0) {
            [self.strip layoutIfNeeded];
            [self.strip scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:self.currentIndex inSection:0] atScrollPosition:UITableViewScrollPositionTop animated:NO];
        }
        return;
    }
    self.pageController = [[UIPageViewController alloc] initWithTransitionStyle:UIPageViewControllerTransitionStyleScroll navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal options:@{UIPageViewControllerOptionInterPageSpacingKey: @12}];
    self.pageController.dataSource = self;
    self.pageController.delegate = self;
    self.pageController.view.frame = self.view.bounds;
    self.pageController.view.backgroundColor = [UIColor blackColor];
    self.pageController.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addChildViewController:self.pageController];
    [self.view insertSubview:self.pageController.view belowSubview:self.indicator];
    [self.pageController didMoveToParentViewController:self];
    [self.pageController setViewControllers:@[[self pageAtIndex:self.currentIndex]] direction:UIPageViewControllerNavigationDirectionForward animated:NO completion:nil];
}

- (MDPageViewController *)pageAtIndex:(NSInteger)index {
    MDPageViewController *page = [[MDPageViewController alloc] init];
    page.pageIndex = index;
    page.imagePath = self.paths[index];
    CGSize screen = [UIScreen mainScreen].bounds.size;
    if (self.spread && !self.vertical && screen.width > screen.height && index + 1 < (NSInteger)self.paths.count) {
        page.secondPath = self.paths[index + 1];
        page.nextOnLeft = self.rightToLeft;
    }
    page.pageDelegate = self;
    return page;
}

- (void)updateTitle {
    NSString *name = self.chapterTitle.length ? self.chapterTitle : MDText(@"reader.chapter");
    [self.titleButton setTitle:name forState:UIControlStateNormal];
    [self.titleButton sizeToFit];
    CGRect frame = self.titleButton.frame;
    frame.size.width = MIN(MAX(frame.size.width + 12, 80), 460);
    frame.size.height = 32;
    self.titleButton.frame = frame;
    self.pageLabel.text = [NSString stringWithFormat:MDText(@"reader.page"), (long)(self.currentIndex + 1), (long)MAX((NSInteger)self.paths.count, 1)];
    self.pageSlider.maximumValue = MAX((float)self.paths.count - 1, 0);
    self.pageSlider.value = self.currentIndex;
}

- (void)sliderMoved {
    self.pageLabel.text = [NSString stringWithFormat:MDText(@"reader.pageDrag"), (int)self.pageSlider.value + 1, (long)MAX((NSInteger)self.paths.count, 1)];
}

- (void)sliderFinished {
    NSInteger index = (NSInteger)lroundf(self.pageSlider.value);
    index = MIN(MAX(index, 0), (NSInteger)self.paths.count - 1);
    self.currentIndex = index;
    self.startPage = index;
    [self installSurface];
    [self updateTitle];
    [self rememberPage:index];
}

- (void)brightnessChanged:(UISlider *)slider {
    if ([slider isKindOfClass:[UISlider class]]) [UIScreen mainScreen].brightness = slider.value;
}

- (void)toggleNight {
    BOOL on = self.nightOverlay.alpha < 0.1;
    self.nightOverlay.alpha = on ? 0.45 : 0;
    [[LibraryStore sharedStore] updatePreferences:@{@"night": @(on)}];
}

- (void)offerNextChapter {
    NSDictionary *next = [[LibraryStore sharedStore] nextChapterAfter:self.chapterID manga:self.mangaID];
    if (!next) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"reader.next") message:MDString(next[@"chapter"]).length ? [NSString stringWithFormat:MDText(@"updates.chapter"), MDString(next[@"chapter"])] : MDText(@"reader.nextQuestion") preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.stay") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"reader.next") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        ReaderViewController *reader = [[ReaderViewController alloc] initWithChapterID:MDString(next[@"id"]) title:MDString(next[@"title"]) mangaID:self.mangaID mangaTitle:self.mangaTitle startPage:0];
        NSMutableArray *stack = [self.navigationController.viewControllers mutableCopy];
        [stack removeLastObject];
        [stack addObject:reader];
        [self.navigationController setViewControllers:stack animated:YES];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)rememberPage:(NSInteger)index {
    if (self.paths.count == 0 || self.chapterID.length == 0) return;
    BOOL finished = index >= (NSInteger)self.paths.count - 1;
    [[LibraryStore sharedStore] saveProgressForChapter:@{@"id": self.chapterID, @"title": self.chapterTitle ?: @"", @"chapter": self.chapterTitle ?: @""}
                                              mangaID:self.mangaID
                                           mangaTitle:self.mangaTitle
                                                 page:index
                                            pageCount:self.paths.count
                                             finished:finished];
}

- (void)scheduleChromeHide {
    [self.chromeTimer invalidate];
    self.chromeTimer = nil;
    if (self.chromeHidden) return;
    self.chromeTimer = [NSTimer scheduledTimerWithTimeInterval:3 target:self selector:@selector(hideChromeFromTimer) userInfo:nil repeats:NO];
}

- (void)hideChromeFromTimer {
    [self setChromeHidden:YES animated:YES];
}

- (void)setChromeHidden:(BOOL)hidden animated:(BOOL)animated {
    self.chromeHidden = hidden;
    [self.navigationController setNavigationBarHidden:hidden animated:animated];
    self.bottomBar.hidden = hidden;
    [self setNeedsStatusBarAppearanceUpdate];
    if (hidden) {
        [self.chromeTimer invalidate];
        self.chromeTimer = nil;
    } else {
        [self scheduleChromeHide];
    }
}

- (void)pageController:(MDPageViewController *)page didTapFraction:(CGFloat)fraction {
    BOOL forwardEdge = self.rightToLeft ? fraction < 0.22 : fraction > 0.78;
    BOOL backEdge = self.rightToLeft ? fraction > 0.78 : fraction < 0.22;
    if (forwardEdge) [self turnBy:1];
    else if (backEdge) [self turnBy:-1];
    else [self setChromeHidden:!self.chromeHidden animated:YES];
}

- (void)stripTapped:(UITapGestureRecognizer *)tap {
    if (tap.state != UIGestureRecognizerStateEnded) return;
    CGPoint point = [tap locationInView:self.strip];
    CGFloat height = MAX(self.strip.bounds.size.height, 1);
    CGFloat fraction = (point.y - self.strip.contentOffset.y) / height;
    if (fraction > 0.78) [self scrollStripBy:1];
    else if (fraction < 0.22) [self scrollStripBy:-1];
    else [self setChromeHidden:!self.chromeHidden animated:YES];
}

- (void)scrollStripBy:(NSInteger)delta {
    NSInteger next = MIN(MAX(self.currentIndex + delta, 0), (NSInteger)self.paths.count - 1);
    self.currentIndex = next;
    [self.strip scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:next inSection:0] atScrollPosition:UITableViewScrollPositionTop animated:YES];
    [self updateTitle];
    [self rememberPage:next];
}

- (void)turnBy:(NSInteger)delta {
    if (self.turning || self.paths.count == 0) return;
    NSInteger next = self.currentIndex + delta;
    if (next >= (NSInteger)self.paths.count) {
        [self offerNextChapter];
        return;
    }
    if (next < 0) return;
    UIPageViewControllerNavigationDirection direction = UIPageViewControllerNavigationDirectionForward;
    if (self.rightToLeft) direction = delta > 0 ? UIPageViewControllerNavigationDirectionReverse : UIPageViewControllerNavigationDirectionForward;
    else direction = delta > 0 ? UIPageViewControllerNavigationDirectionForward : UIPageViewControllerNavigationDirectionReverse;
    self.turning = YES;
    __weak ReaderViewController *weakSelf = self;
    [self.pageController setViewControllers:@[[self pageAtIndex:next]] direction:direction animated:YES completion:^(BOOL finished) {
        weakSelf.turning = NO;
        weakSelf.currentIndex = next;
        [weakSelf updateTitle];
        [weakSelf rememberPage:next];
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        weakSelf.turning = NO;
    });
}

- (UIViewController *)pageViewController:(UIPageViewController *)pageViewController viewControllerBeforeViewController:(UIViewController *)viewController {
    NSInteger index = ((MDPageViewController *)viewController).pageIndex;
    NSInteger target = self.rightToLeft ? index + 1 : index - 1;
    if (target < 0 || target >= (NSInteger)self.paths.count) return nil;
    return [self pageAtIndex:target];
}

- (UIViewController *)pageViewController:(UIPageViewController *)pageViewController viewControllerAfterViewController:(UIViewController *)viewController {
    NSInteger index = ((MDPageViewController *)viewController).pageIndex;
    NSInteger target = self.rightToLeft ? index - 1 : index + 1;
    if (target < 0 || target >= (NSInteger)self.paths.count) return nil;
    return [self pageAtIndex:target];
}

- (void)pageViewController:(UIPageViewController *)pageViewController willTransitionToViewControllers:(NSArray *)pendingViewControllers {
    self.turning = YES;
}

- (void)pageViewController:(UIPageViewController *)pageViewController didFinishAnimating:(BOOL)finished previousViewControllers:(NSArray *)previousViewControllers transitionCompleted:(BOOL)completed {
    self.turning = NO;
    if (!completed) return;
    UIViewController *visible = pageViewController.viewControllers.firstObject;
    if ([visible isKindOfClass:[MDPageViewController class]]) {
        self.currentIndex = ((MDPageViewController *)visible).pageIndex;
        [self updateTitle];
        [self rememberPage:self.currentIndex];
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.paths.count; }

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSNumber *height = self.heights[@(indexPath.row)];
    return height ? height.doubleValue : MAX(tableView.bounds.size.width * 1.4, 320);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    MDStripCell *cell = [tableView dequeueReusableCellWithIdentifier:@"strip" forIndexPath:indexPath];
    NSString *path = self.paths[indexPath.row];
    [cell showPath:path];
    __weak ReaderViewController *weakSelf = self;
    [[ImageLoader sharedLoader] loadPath:path page:YES completion:^(UIImage *image) {
        if (!image || image.size.width < 1 || !weakSelf) return;
        CGFloat height = tableView.bounds.size.width * (image.size.height / image.size.width);
        NSNumber *known = weakSelf.heights[@(indexPath.row)];
        if (!known || fabs(known.doubleValue - height) > 2) {
            dispatch_async(dispatch_get_main_queue(), ^{
                weakSelf.heights[@(indexPath.row)] = @(height);
                [weakSelf.strip beginUpdates];
                [weakSelf.strip endUpdates];
            });
        }
    }];
    return cell;
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView != self.strip) return;
    NSIndexPath *path = [self.strip indexPathsForVisibleRows].firstObject;
    if (!path) return;
    self.currentIndex = path.row;
    [self updateTitle];
    [self rememberPage:self.currentIndex];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (!decelerate) [self scrollViewDidEndDecelerating:scrollView];
}

- (void)openChapterList {
    ChapterPickerViewController *picker = [[ChapterPickerViewController alloc] initWithMangaID:self.mangaID mangaTitle:self.mangaTitle chapterID:self.chapterID];
    __weak ReaderViewController *weakSelf = self;
    picker.onSelectChapter = ^(NSDictionary *chapter) {
        ReaderViewController *reader = [[ReaderViewController alloc] initWithChapterID:MDString(chapter[@"id"])
                                                                                 title:MDString(chapter[@"chapter"]).length ? [NSString stringWithFormat:MDText(@"history.chapter"), MDString(chapter[@"chapter"])] : MDString(chapter[@"title"])
                                                                               mangaID:weakSelf.mangaID
                                                                            mangaTitle:weakSelf.mangaTitle
                                                                             startPage:[[LibraryStore sharedStore] savedPageForChapter:MDString(chapter[@"id"])]];
        NSMutableArray *stack = [weakSelf.navigationController.viewControllers mutableCopy];
        if (stack.count) [stack removeLastObject];
        [stack addObject:reader];
        [weakSelf.navigationController setViewControllers:stack animated:NO];
    };
    picker.onOpenDetails = ^{
        [weakSelf.navigationController popViewControllerAnimated:YES];
    };
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    navigation.navigationBar.barStyle = UIBarStyleDefault;
    navigation.navigationBar.barTintColor = [UIColor whiteColor];
    navigation.navigationBar.tintColor = [UIColor blackColor];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)showReaderTools {
    [self scheduleChromeHide];
    UIViewController *tools = [[UIViewController alloc] init];
    tools.view.backgroundColor = [UIColor whiteColor];
    tools.title = MDText(@"reader.settings");
    tools.edgesForExtendedLayout = UIRectEdgeNone;
    CGFloat width = 420;
    UILabel *bright = [[UILabel alloc] initWithFrame:CGRectMake(20, 20, width - 40, 22)];
    bright.text = MDText(@"reader.brightness");
    bright.textColor = [UIColor blackColor];
    [tools.view addSubview:bright];
    UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(20, 48, width - 40, 31)];
    slider.minimumValue = 0.05f;
    slider.maximumValue = 1;
    slider.value = [UIScreen mainScreen].brightness;
    [slider addTarget:self action:@selector(brightnessChanged:) forControlEvents:UIControlEventValueChanged];
    [tools.view addSubview:slider];
    UIButton *night = [UIButton buttonWithType:UIButtonTypeSystem];
    night.frame = CGRectMake(20, 96, width - 40, 36);
    night.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [night setTitle:MDText(@"reader.night") forState:UIControlStateNormal];
    [night setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    [night addTarget:self action:@selector(toggleNight) forControlEvents:UIControlEventTouchUpInside];
    [tools.view addSubview:night];
    NSArray *modes = @[@[@"rtl", MDText(@"mode.manga")], @[@"ltr", MDText(@"mode.western")], @[@"vertical", MDText(@"mode.vertical")]];
    for (NSUInteger index = 0; index < modes.count; index++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.frame = CGRectMake(20, 144 + index * 40, width - 40, 36);
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        NSString *mark = [self.mode isEqualToString:modes[index][0]] ? MDText(@"onboard.check") : @"";
        [button setTitle:[mark stringByAppendingString:modes[index][1]] forState:UIControlStateNormal];
        [button setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
        button.tag = (NSInteger)index;
        [button addTarget:self action:@selector(pickToolMode:) forControlEvents:UIControlEventTouchUpInside];
        [tools.view addSubview:button];
    }
    UIButton *quality = [UIButton buttonWithType:UIButtonTypeSystem];
    quality.frame = CGRectMake(20, 270, width - 40, 36);
    quality.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    NSString *currentQuality = [[LibraryStore sharedStore] imageQuality];
    NSString *qualityName = [currentQuality isEqualToString:@"data"] ? MDText(@"settings.high") : MDText(@"settings.saver");
    [quality setTitle:[NSString stringWithFormat:@"%@: %@", MDText(@"settings.quality"), qualityName] forState:UIControlStateNormal];
    [quality setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    [quality addTarget:self action:@selector(toggleImageQuality) forControlEvents:UIControlEventTouchUpInside];
    [tools.view addSubview:quality];
    UIButton *spread = [UIButton buttonWithType:UIButtonTypeSystem];
    spread.frame = CGRectMake(20, 314, width - 40, 36);
    spread.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [spread setTitle:(self.spread ? MDText(@"reader.spreadOn") : MDText(@"reader.spreadOff")) forState:UIControlStateNormal];
    [spread setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    [spread addTarget:self action:@selector(toggleSpread) forControlEvents:UIControlEventTouchUpInside];
    [tools.view addSubview:spread];
    tools.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:MDText(@"common.close") style:UIBarButtonItemStyleDone target:self action:@selector(closeTools)];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:tools];
    navigation.navigationBar.barTintColor = [UIColor whiteColor];
    navigation.navigationBar.tintColor = [UIColor blackColor];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)closeTools { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)toggleImageQuality {
    NSString *next = [[[LibraryStore sharedStore] imageQuality] isEqualToString:@"data"] ? @"saver" : @"data";
    [[LibraryStore sharedStore] updatePreferences:@{@"quality": next}];
    [[ImageLoader sharedLoader] purgePages];
    [self closeTools];
}

- (void)pickToolMode:(UIButton *)button {
    NSArray *modes = @[@"rtl", @"ltr", @"vertical"];
    if (button.tag < 0 || button.tag >= (NSInteger)modes.count) return;
    [self applyMode:modes[button.tag] mangaOnly:YES];
    [self closeTools];
}

- (void)toggleSpread {
    self.spread = !self.spread;
    [[LibraryStore sharedStore] updatePreferences:@{@"spread": @(self.spread)}];
    self.startPage = self.currentIndex;
    [self installSurface];
    [self closeTools];
}

- (void)chooseMode {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:MDText(@"settings.readingMode") message:MDReadingModeTitle(self.mode) preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"mode.rtl") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self applyMode:@"rtl" mangaOnly:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"mode.ltr") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self applyMode:@"ltr" mangaOnly:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"mode.vertical") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self applyMode:@"vertical" mangaOnly:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:(self.spread ? MDText(@"reader.spreadOn") : MDText(@"reader.spreadOff")) style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        self.spread = !self.spread;
        [[LibraryStore sharedStore] updatePreferences:@{@"spread": @(self.spread)}];
        self.startPage = self.currentIndex;
        [self installSurface];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"reader.makeDefault") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [[LibraryStore sharedStore] setDefaultReadingMode:self.mode];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"reader.useDefault") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [[LibraryStore sharedStore] clearReadingModeForManga:self.mangaID];
        [self applyMode:[[LibraryStore sharedStore] readingModeForManga:self.mangaID] mangaOnly:NO];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MDText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = self.bottomBar;
    alert.popoverPresentationController.sourceRect = CGRectMake(CGRectGetWidth(self.bottomBar.bounds) - 90, 50, 80, 31);
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)applyMode:(NSString *)mode mangaOnly:(BOOL)mangaOnly {
    if (mangaOnly && self.mangaID.length) [[LibraryStore sharedStore] setReadingMode:mode forManga:self.mangaID];
    if ([self.mode isEqualToString:mode]) return;
    self.mode = mode;
    self.startPage = self.currentIndex;
    [self installSurface];
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [self.heights removeAllObjects];
    [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [self.strip reloadData];
    } completion:nil];
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    [[ImageLoader sharedLoader] purge];
    for (UIViewController *child in self.childViewControllers) {
        if ([child isKindOfClass:[MDPageViewController class]]) [(MDPageViewController *)child releaseImageIfOffscreen];
        for (UIViewController *nested in child.childViewControllers) {
            if ([nested isKindOfClass:[MDPageViewController class]]) [(MDPageViewController *)nested releaseImageIfOffscreen];
        }
    }
}

@end
