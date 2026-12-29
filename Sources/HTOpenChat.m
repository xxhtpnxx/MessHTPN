// Mở cuộc trò chuyện rồi kiểm tra lại có đúng chat không. Các cách, theo thứ tự:
//   1. Dòng chat đang hiện sẵn trong hộp thư: chọn nó như khi chạm tay.
//   2. Link messenger.com/t/… và m.me/…, đưa thẳng cho Messenger. (Messenger 590 bỏ qua fb-messenger://user-thread.)
//   3. Cuộn hộp thư để tìm dòng chat.
#import "HTUI.h"
#import "HTParser.h"

static void HTAlert(UIWindowScene *scene, NSString *title, NSString *message) {
    for (UIWindow *w in scene.windows) {
        if (![w isKindOfClass:HTOverlayWindow.class]) continue;
        UIViewController *root = w.rootViewController;
        if (root.presentedViewController) return;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [root presentViewController:a animated:YES completion:nil];
        return;
    }
}

static BOOL HTIsChatOf(HTThread *t, HTCustomer *c) {
    if (!t) return NO;
    BOOL bothTitles = t.title.length && c.threadTitle.length;
    BOOL sameTitle = bothTitles && [HTFold(t.title) isEqualToString:HTFold(c.threadTitle)];
    // Có mã thì mã phải khớp: hai người có thể trùng tên.
    if (t.key.length && c.threadKey.length) return [t.key isEqualToString:c.threadKey] && (!bothTitles || sameTitle);
    return sameTitle;
}

static NSString *gLog = @"chưa thử";
NSString *HTOpenChatLog(void) { return gLog; }

/// Gọi started(YES) nếu đã yêu cầu Messenger mở chat, NO nếu cách này không dùng được.
typedef void (^HTStep)(void (^started)(BOOL ok));

static void HTRun(NSArray<NSArray *> *steps, HTCustomer *c, UIWindowScene *scene) {
    if (!steps.count) {
        HTThread *now = [HTThread currentInScene:scene];
        if (now) HTAlert(scene, @"Kiểm tra lại người nhận",
                         [NSString stringWithFormat:@"Chat vừa mở có thể không phải của %@. Xem kỹ tên trước khi nhắn.",
                          c.name.length ? c.name : c.phone]);
        else HTAlert(scene, @"Không mở được cuộc trò chuyện",
                     @"Vào danh sách khách → ⋯ → Copy thông tin chẩn đoán rồi gửi lại để sửa tiếp.");
        return;
    }
    NSArray *rest = [steps subarrayWithRange:NSMakeRange(1, steps.count - 1)];
    NSString *label = steps[0][0];
    HTStep step = steps[0][1];
    void (^log)(NSString *) = ^(NSString *result) { gLog = [gLog stringByAppendingFormat:@"\n  %@: %@", label, result]; };
    step(^(BOOL ok) {
        if (!ok) { log(@"không dùng được"); HTRun(rest, c, scene); return; }
        __block int ticks = 0;
        [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) {
            HTThread *now = [HTThread currentInScene:scene];
            if (HTIsChatOf(now, c)) { [timer invalidate]; log(@"đúng chat"); return; }
            if (++ticks < 12) return;
            [timer invalidate];
            log(now ? @"ra chat khác" : @"không mở chat");
            if (now && rest.count) // rời chat sai trước khi thử cách kế, còn cách cuối thì giữ lại và cảnh báo
                [[HTThread chatControllerInScene:scene].navigationController popToRootViewControllerAnimated:NO];
            HTRun(rest, c, scene);
        }];
    });
}

#pragma mark - Link

/// Đưa link cho Messenger như khi người dùng bấm link đó ở app khác. Gọi openURL: thì iOS sẽ mở Safari.
static BOOL HTDeliver(NSURL *url, UIWindowScene *scene) {
    NSUserActivity *activity = [[NSUserActivity alloc] initWithActivityType:NSUserActivityTypeBrowsingWeb];
    activity.webpageURL = url;
    id<UIWindowSceneDelegate> sd = (id)scene.delegate;
    if ([sd respondsToSelector:@selector(scene:continueUserActivity:)]) {
        [sd scene:scene continueUserActivity:activity];
        return YES;
    }
    UIApplication *app = UIApplication.sharedApplication;
    if ([app.delegate respondsToSelector:@selector(application:continueUserActivity:restorationHandler:)])
        return [app.delegate application:app continueUserActivity:activity restorationHandler:^(NSArray *objects) {}];
    return NO;
}

static NSArray<NSArray *> *HTLinkSteps(HTCustomer *c, UIWindowScene *scene) {
    NSArray *parts = [c.threadLink componentsSeparatedByString:@":"], *ids = @[];
    if (parts.count == 2) ids = [parts[1] componentsSeparatedByString:@","];
    else {
        NSRange r = [c.threadKey rangeOfString:@"[0-9]{6,}" options:NSRegularExpressionSearch];
        if (r.location != NSNotFound) ids = @[[c.threadKey substringWithRange:r]];
    }
    NSMutableArray *steps = [NSMutableArray array];
    for (NSString *base in @[@"https://www.messenger.com/t/", @"https://m.me/"]) {
        NSInteger n = 0;
        for (NSString *i in ids) {
            NSURL *url = [NSURL URLWithString:[base stringByAppendingString:i]];
            HTStep step = ^(void (^started)(BOOL)) { started(HTDeliver(url, scene)); };
            [steps addObject:@[[NSString stringWithFormat:@"%@ mã %ld", url.host, (long)++n], step]];
        }
    }
    return steps;
}

#pragma mark - Dòng chat trong hộp thư

static BOOL HTShowsTitle(UIView *view, NSString *folded, int *budget) {
    if (view.hidden || --*budget < 0) return NO;
    NSString *text = [view isKindOfClass:UILabel.class] ? ((UILabel *)view).text : view.subviews.count ? nil : view.accessibilityLabel;
    NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    if (text.length && [HTFold([text stringByTrimmingCharactersInSet:space]) isEqualToString:folded]) return YES;
    for (UIView *sub in view.subviews) if (HTShowsTitle(sub, folded, budget)) return YES;
    return NO;
}

static BOOL HTHasNestedList(UIView *view) {
    for (UIView *sub in view.subviews)
        if ([sub isKindOfClass:UICollectionView.class] || HTHasNestedList(sub)) return YES;
    return NO;
}

/// Chọn dòng đang hiện có đúng tên chat. Hai dòng trùng tên thì không chọn dòng nào.
static BOOL HTSelectVisible(UIScrollView *list, NSString *title) {
    NSString *folded = HTFold([title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]);
    if (!list || !folded.length) return NO;
    UIView *hit = nil;
    for (UIView *cell in [(UITableView *)list visibleCells]) {
        int budget = 400;
        // Hàng tin nằm ngang ở đầu hộp thư cũng có tên người, chạm vào sẽ ra tin chứ không ra chat.
        if (HTHasNestedList(cell) || !HTShowsTitle(cell, folded, &budget)) continue;
        if (hit) return NO;
        hit = cell;
    }
    if (!hit) return NO;
    id delegate = list.delegate;
    if ([list isKindOfClass:UITableView.class]) {
        NSIndexPath *ip = [(UITableView *)list indexPathForCell:(UITableViewCell *)hit];
        if (!ip || ![delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) return NO;
        [delegate tableView:(UITableView *)list didSelectRowAtIndexPath:ip];
    } else {
        NSIndexPath *ip = [(UICollectionView *)list indexPathForCell:(UICollectionViewCell *)hit];
        if (!ip || ![delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) return NO;
        [delegate collectionView:(UICollectionView *)list didSelectItemAtIndexPath:ip];
    }
    return YES;
}

static HTStep HTScrollStep(HTCustomer *c, UIWindowScene *scene) {
    return ^(void (^started)(BOOL)) {
        UIScrollView *list = [HTThread inboxListInScene:scene];
        if (!list) { started(NO); return; }
        CGPoint origin = list.contentOffset;
        [list setContentOffset:CGPointMake(origin.x, -list.adjustedContentInset.top) animated:NO];
        __block int pages = 0;
        [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:YES block:^(NSTimer *timer) {
            [list layoutIfNeeded];
            if (HTSelectVisible(list, c.threadTitle)) { [timer invalidate]; started(YES); return; }
            CGFloat end = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.size.height;
            CGFloat next = MIN(list.contentOffset.y + list.bounds.size.height * 0.7, end);
            if (++pages > 25 || next <= list.contentOffset.y + 1 || !list.window) {
                [timer invalidate];
                [list setContentOffset:origin animated:NO];
                started(NO);
                return;
            }
            [list setContentOffset:CGPointMake(origin.x, next) animated:NO];
        }];
    };
}

#pragma mark -

void HTOpenChatInScene(HTCustomer *c, UIWindowScene *scene) {
    if (HTIsChatOf([HTThread currentInScene:scene], c)) return;
    gLog = @"";
    // Đang ở chat khác thì về hộp thư trước, để không nhầm chat cũ với chat vừa mở.
    UINavigationController *nav = [HTThread chatControllerInScene:scene].navigationController;
    [nav popToRootViewControllerAnimated:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((nav ? 0.5 : 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        HTStep visible = ^(void (^started)(BOOL)) { started(HTSelectVisible([HTThread inboxListInScene:scene], c.threadTitle)); };
        NSMutableArray *steps = [NSMutableArray arrayWithObject:@[@"dòng đang hiện", visible]];
        [steps addObjectsFromArray:HTLinkSteps(c, scene)];
        [steps addObject:@[@"cuộn hộp thư", HTScrollStep(c, scene)]];
        HTRun(steps, c, scene);
    });
}

void HTOpenChat(HTCustomer *c, UIViewController *from) {
    UIWindowScene *scene = from.view.window.windowScene;
    BOOL here = HTIsChatOf([HTThread currentInScene:scene], c);
    if (!here && !c.threadKey.length && !c.threadTitle.length) {
        HTShowError(from, @"Thẻ này chưa gắn với chat nào. Bạn mở chat đó trong Messenger, bấm nút nổi rồi bấm Lưu.", nil);
        return;
    }
    [from.navigationController dismissViewControllerAnimated:YES completion:^{ HTOpenChatInScene(c, scene); }];
}
