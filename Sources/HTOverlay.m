#import "HTUI.h"
#import "HTParser.h"
#import "HTPhoneScan.h"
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
- (void)refreshButton;
- (void)enteredBackground;
- (void)resignedActive;
- (void)enteringForeground;
- (void)becameActive;
@end

@implementation HTRootViewController {
    UIButton *_button;
    UIView *_cover;
    __weak UIWindow *_previousKey;
    NSString *_buttonState;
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
    HTThread *thread = [HTThread currentInScene:self.view.window.windowScene];
    [thread loadAvatarInScene:self.view.window.windowScene]; // lấy trước khi màn hình bị Face ID che
    [HTPhoneScan scanVisible:thread scene:self.view.window.windowScene];
    [self authenticate:^(BOOL ok) {
        if (ok && !self.presentedViewController) [self openThread:thread];
    }];
}

#pragma mark - Đoạn chat → thẻ khách

static BOOL HTSameTitle(NSString *a, NSString *b) { return [HTFold(a) isEqualToString:HTFold(b)]; }

/// Khách gắn với đoạn chat: đúng mã, và tên không mâu thuẫn. Nếu Messenger đổi cách lưu làm
/// mã đọc sai, tên sẽ lệch, nên không bao giờ tự mở nhầm thẻ của người khác.
static HTCustomer *HTExactMatch(HTThread *t, NSArray<HTCustomer *> *all) {
    if (!t.key.length) {
        // Không đọc được mã: dùng tên, chỉ khi đúng một khách từng gắn với tên đó.
        HTCustomer *only = nil;
        for (HTCustomer *c in all) {
            if (!t.title.length || !c.threadTitle.length || !HTSameTitle(c.threadTitle, t.title)) continue;
            if (only) return nil;
            only = c;
        }
        return only;
    }
    for (HTCustomer *c in all)
        if ([c.threadKey isEqualToString:t.key])
            return !t.title.length || !c.threadTitle.length || HTSameTitle(t.title, c.threadTitle) ? c : nil;
    return nil;
}

/// Khách có thể là người này, cần người dùng xác nhận.
static NSArray<HTCustomer *> *HTPossibleMatches(HTThread *t, NSArray<HTCustomer *> *all) {
    NSMutableArray *out = [NSMutableArray array];
    for (HTCustomer *c in all) {
        BOOL sameKey = t.key.length && [c.threadKey isEqualToString:t.key];
        BOOL sameName = t.title.length && (HTSameTitle(c.threadTitle, t.title) || HTSameTitle(c.name, t.title));
        if (sameKey || sameName) [out addObject:c];
    }
    return out;
}

- (void)openThread:(HTThread *)thread {
    NSArray<HTCustomer *> *all = thread ? [HTStore.shared allCustomers:nil] : nil;
    if (!all) { [self showCard:nil]; return; } // không ở trong chat, hoặc lỗi dữ liệu: danh sách sẽ báo
    HTCustomer *match = HTExactMatch(thread, all);
    if (match) {
        // Mở thẻ từ đúng chat thì cập nhật luôn ảnh đại diện mới nhất.
        NSString *file = thread.avatar && thread.key.length ? HTPhotoImport(thread.avatar, nil) : nil;
        if (file) [HTStore.shared setAvatar:file for:match];
        HTEditViewController *card = [[HTEditViewController alloc] initWithCustomer:match];
        card.chatAvatar = thread.avatar;
        card.phoneSource = thread;
        if (!match.threadTitle.length) card.thread = thread;
        if (!thread.key.length) card.notice = @"Nhận theo tên chat, hãy kiểm tra đúng người";
        [self showCard:card];
        return;
    }

    // Thẻ gắn từ bản cũ chỉ có tên chat: mở luôn và nhắc Lưu để bổ sung mã.
    NSMutableArray<HTCustomer *> *byName = [NSMutableArray array];
    BOOL keyTaken = NO;
    for (HTCustomer *c in all) {
        if (thread.key.length && [c.threadKey isEqualToString:thread.key]) keyTaken = YES;
        if (thread.title.length && c.threadTitle.length && HTSameTitle(c.threadTitle, thread.title)) [byName addObject:c];
    }
    if (!keyTaken && byName.count == 1 && !byName[0].threadKey.length) {
        [self attach:byName[0] to:thread];
        return;
    }

    NSString *title = thread.title.length ? thread.title : @"Đoạn chat này";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:@"Chat này chưa gắn với khách nào."
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Tạo thẻ khách mới" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        HTCustomer *c = [HTCustomer new];
        HTEditViewController *card = [[HTEditViewController alloc] initWithCustomer:c];
        card.thread = thread;
        card.chatAvatar = thread.avatar;
        card.phoneSource = thread;
        [card fillName:thread.title];
        [self showCard:card];
    }]];
    NSArray<HTCustomer *> *possible = HTPossibleMatches(thread, all);
    for (HTCustomer *c in [possible subarrayWithRange:NSMakeRange(0, MIN(possible.count, 3u))]) {
        NSString *who = [NSString stringWithFormat:@"Có phải %@%@?", c.name.length ? c.name : c.phone,
                         c.name.length && c.phone.length ? [@" · " stringByAppendingString:c.phone] : @""];
        [a addAction:[UIAlertAction actionWithTitle:who style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [self attach:c to:thread];
        }]];
    }
    if (all.count) [a addAction:[UIAlertAction actionWithTitle:@"Gắn với khách đã có" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [self pickCustomerFor:thread];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xem danh sách khách" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [self showCard:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = _button;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)attach:(HTCustomer *)customer to:(HTThread *)thread {
    HTEditViewController *card = [[HTEditViewController alloc] initWithCustomer:customer];
    card.thread = thread;
    card.chatAvatar = thread.avatar;
    card.phoneSource = thread;
    card.notice = @"Kiểm tra đúng khách rồi bấm Lưu để gắn với đoạn chat này";
    [self showCard:card];
}

- (void)pickCustomerFor:(HTThread *)thread {
    HTListViewController *list = [HTListViewController new];
    __weak HTListViewController *weakList = list;
    list.onPick = ^(HTCustomer *c) {
        HTEditViewController *card = [[HTEditViewController alloc] initWithCustomer:c];
        card.thread = thread;
        card.chatAvatar = thread.avatar;
        card.phoneSource = thread;
        card.notice = @"Kiểm tra đúng khách rồi bấm Lưu để gắn với đoạn chat này";
        UINavigationController *nav = weakList.navigationController;
        // Thay danh sách chọn bằng danh sách thường, để bấm Lưu xong quay về đúng chỗ.
        [nav setViewControllers:@[[HTListViewController new], card] animated:YES];
    };
    [self present:@[list]];
}

/// Nút đổi sang màu nhãn khi chat đang mở đã có thẻ.
- (void)refreshButton {
    if (self.presentedViewController || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    HTThread *t = [HTThread currentInScene:self.view.window.windowScene];
    [HTPhoneScan scanVisible:t scene:self.view.window.windowScene]; // cộng dồn khi người dùng cuộn chat
    BOOL phone = [HTPhoneScan phonesIn:t].firstObject.sender == HTSenderCustomer;
    NSString *state = [NSString stringWithFormat:@"%d|%lu|%@|%@|%@", phone, (unsigned long)HTStore.shared.revision, t.key ?: @"-", t.title ?: @"-", t.link ?: @"-"];
    if ([state isEqualToString:_buttonState]) return;
    _buttonState = state;
    HTCustomer *c = t ? HTExactMatch(t, [HTStore.shared allCustomers:nil] ?: @[]) : nil;
    if (c && t.link.length && ![t.link isEqualToString:c.threadLink]) [HTStore.shared setThreadLink:t.link for:c];
    UIButtonConfiguration *cfg = _button.configuration;
    // Khách vừa cho số mà thẻ chưa có số: đổi biểu tượng để nhắc.
    BOOL remind = phone && !c.phone.length;
    cfg.image = [UIImage systemImageNamed:remind ? @"phone.fill.badge.plus" : c ? @"person.crop.circle.badge.checkmark" : t ? @"person.crop.circle.badge.plus" : @"person.text.rectangle"];
    cfg.baseBackgroundColor = c ? HTColor([HTStore.shared labelWithID:c.labelID].rgb) : UIColor.systemBlueColor;
    _button.configuration = cfg;
    _button.accessibilityLabel = remind ? @"Đã thấy số điện thoại khách gửi, mở thẻ" : c ? @"Mở thẻ khách của chat này" : t ? @"Thêm khách từ chat này" : @"Khách hàng";
}

- (void)showCard:(HTEditViewController *)card {
    HTListViewController *list = [HTListViewController new];
    [self present:card ? @[list, card] : @[list]];
}

- (void)present:(NSArray<UIViewController *> *)stack {
    HTNavigationController *nav = [HTNavigationController new];
    nav.viewControllers = stack;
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
    [self refreshButton];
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
    gWindow.overrideUserInterfaceStyle = HTStyle();
    gWindow.rootViewController = [HTRootViewController new];
    gWindow.hidden = NO;
    NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) {
        [(HTRootViewController *)gWindow.rootViewController refreshButton];
    }];
    timer.tolerance = 0.3;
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
