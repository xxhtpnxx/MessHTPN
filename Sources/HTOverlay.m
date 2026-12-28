#import "HTUI.h"
#import <LocalAuthentication/LocalAuthentication.h>

static const CGFloat kSize = 48;
static NSString *const kSideKey = @"MessHTPN.buttonLeft";
static NSString *const kYKey = @"MessHTPN.buttonY";

@interface HTNavigationController : UINavigationController
@property (nonatomic, copy) void (^onClose)(void);
@end

@implementation HTNavigationController
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.beingDismissed && self.onClose) self.onClose();
}
@end

@interface HTRootViewController : UIViewController
- (void)enteredBackground;
- (void)resignedActive;
- (void)enteringForeground;
- (void)becameActive;
@end

@implementation HTRootViewController {
    UIButton *_button;
    UIView *_cover;
    __weak UIWindow *_previousKey;
    BOOL _authenticating;
    BOOL _needsUnlock;   // vừa rời app, phải mở khóa lại
    BOOL _autoPrompt;    // chỉ tự hỏi Face ID một lần mỗi lần quay lại
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    _button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *cfg = UIButtonConfiguration.filledButtonConfiguration;
    cfg.image = [UIImage systemImageNamed:@"person.text.rectangle"];
    cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    cfg.contentInsets = NSDirectionalEdgeInsetsZero;
    _button.configuration = cfg;
    _button.alpha = 0.85;
    _button.accessibilityLabel = @"Khách hàng";
    [_button addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    [_button addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
    [self.view addSubview:_button];
}

- (CGRect)area {
    return CGRectInset(UIEdgeInsetsInsetRect(self.view.bounds, self.view.safeAreaInsets), 8, 8);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect a = [self area];
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    CGFloat ratio = [d objectForKey:kYKey] ? MIN(MAX([d doubleForKey:kYKey], 0), 1) : 0.6;
    CGFloat x = [d boolForKey:kSideKey] ? CGRectGetMinX(a) : CGRectGetMaxX(a) - kSize;
    _button.frame = CGRectMake(x, CGRectGetMinY(a) + ratio * (CGRectGetHeight(a) - kSize), kSize, kSize);
}

- (void)drag:(UIPanGestureRecognizer *)pan {
    CGPoint t = [pan translationInView:self.view];
    [pan setTranslation:CGPointZero inView:self.view];
    _button.center = CGPointMake(_button.center.x + t.x, _button.center.y + t.y);
    if (pan.state != UIGestureRecognizerStateEnded && pan.state != UIGestureRecognizerStateCancelled) return;
    CGRect a = [self area];
    CGFloat span = CGRectGetHeight(a) - kSize;
    CGFloat ratio = span > 0 ? (CGRectGetMinY(_button.frame) - CGRectGetMinY(a)) / span : 0.5;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setBool:_button.center.x < CGRectGetMidX(self.view.bounds) forKey:kSideKey];
    [d setDouble:MIN(MAX(ratio, 0), 1) forKey:kYKey];
    [UIView animateWithDuration:0.2 animations:^{
        [self.view setNeedsLayout];
        [self.view layoutIfNeeded];
    }];
}

#pragma mark - Khóa

- (void)authenticate:(void (^)(BOOL ok))done {
    if (!HTLockEnabled()) { done(YES); return; }
    if (_authenticating) return;
    LAContext *ctx = [LAContext new];
    NSError *error;
    if (![ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error]) {
        // Máy không đặt mật mã thì không có gì để khóa; mọi lỗi khác thì từ chối.
        done(error.code == LAErrorPasscodeNotSet);
        return;
    }
    _authenticating = YES;
    [ctx evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:@"Mở thông tin khách hàng"
                  reply:^(BOOL ok, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_authenticating = NO;
            done(ok);
        });
    }];
}

- (void)open {
    if (self.presentedViewController) return;
    [self authenticate:^(BOOL ok) {
        if (ok && !self.presentedViewController) [self showList];
    }];
}

- (void)showList {
    HTNavigationController *nav = [[HTNavigationController alloc] initWithRootViewController:[HTListViewController new]];
    __weak typeof(self) weakSelf = self;
    nav.onClose = ^{ [weakSelf closed]; };
    for (UIWindow *w in self.view.window.windowScene.windows)
        if (w.isKeyWindow && w != self.view.window) _previousKey = w;
    _needsUnlock = NO;
    [self presentViewController:nav animated:YES completion:nil];
    [self.view.window makeKeyWindow]; // cần để bàn phím nhập vào cửa sổ này
}

- (void)closed {
    [self hideCover];
    _needsUnlock = NO;
    [_previousKey makeKeyWindow];
}

#pragma mark - Che nội dung

- (void)showCover {
    UIWindow *w = self.view.window;
    if (!self.presentedViewController || !w) return;
    if (!_cover) {
        _cover = [[UIView alloc] initWithFrame:w.bounds];
        _cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _cover.backgroundColor = UIColor.systemBackgroundColor;
        _cover.accessibilityViewIsModal = YES;
        UIButton *unlock = [UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration *cfg = UIButtonConfiguration.tintedButtonConfiguration;
        cfg.title = @"Mở khóa";
        cfg.image = [UIImage systemImageNamed:@"lock.fill"];
        cfg.imagePadding = 8;
        unlock.configuration = cfg;
        [unlock addTarget:self action:@selector(unlock) forControlEvents:UIControlEventTouchUpInside];
        unlock.translatesAutoresizingMaskIntoConstraints = NO;
        [_cover addSubview:unlock];
        [NSLayoutConstraint activateConstraints:@[
            [unlock.centerXAnchor constraintEqualToAnchor:_cover.centerXAnchor],
            [unlock.centerYAnchor constraintEqualToAnchor:_cover.centerYAnchor],
        ]];
    }
    _cover.frame = w.bounds;
    [w endEditing:YES];
    [w addSubview:_cover];
}

- (void)hideCover { [_cover removeFromSuperview]; }

- (void)unlock {
    [self authenticate:^(BOOL ok) {
        if (!ok) return;
        self->_needsUnlock = NO;
        [self hideCover];
    }];
}

- (void)resignedActive { [self showCover]; }

- (void)enteredBackground {
    if (self.presentedViewController && HTLockEnabled()) _needsUnlock = YES;
}

- (void)enteringForeground { _autoPrompt = _needsUnlock; }

- (void)becameActive {
    if (!_needsUnlock) { [self hideCover]; return; }
    if (!_autoPrompt) return;
    _autoPrompt = NO;
    [self unlock];
}

@end

@implementation HTOverlayWindow

static HTOverlayWindow *gWindow;

+ (void)install {
    UIWindowScene *scene;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.session.role != UIWindowSceneSessionRoleApplication) continue;
        scene = (UIWindowScene *)s;
        if (s.activationState == UISceneActivationStateForegroundActive) break;
    }
    if (!scene) return;
    if (gWindow) {
        if (gWindow.windowScene != scene && gWindow.windowScene.activationState != UISceneActivationStateForegroundActive)
            gWindow.windowScene = scene;
        return;
    }
    gWindow = [[HTOverlayWindow alloc] initWithWindowScene:scene];
    gWindow.windowLevel = UIWindowLevelNormal + 1;
    gWindow.backgroundColor = UIColor.clearColor;
    gWindow.rootViewController = [HTRootViewController new];
    gWindow.hidden = NO;
}

// Chạm ngoài nút nổi thì trả về cho Messenger.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (self.rootViewController.presentedViewController) return hit;
    return [hit isDescendantOfView:self.rootViewController.view] && hit != self.rootViewController.view ? hit : nil;
}

- (BOOL)canBecomeKeyWindow { return self.rootViewController.presentedViewController != nil; }

// Phương thức riêng của UIKit: để Messenger tự quyết định thanh trạng thái.
- (BOOL)_canAffectStatusBarAppearance { return NO; }

@end

__attribute__((constructor)) static void HTInit(void) {
    @autoreleasepool {
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        NSOperationQueue *main = NSOperationQueue.mainQueue;
        HTRootViewController * (^root)(void) = ^{ return (HTRootViewController *)gWindow.rootViewController; };
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:main usingBlock:^(NSNotification *n) {
            [HTOverlayWindow install];
            [root() becameActive];
        }];
        [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:main usingBlock:^(NSNotification *n) {
            [root() resignedActive];
        }];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:main usingBlock:^(NSNotification *n) {
            [root() enteredBackground];
        }];
        [nc addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:main usingBlock:^(NSNotification *n) {
            [root() enteringForeground];
        }];
    }
}
