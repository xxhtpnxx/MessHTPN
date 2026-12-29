// Mở cuộc trò chuyện bằng chính link fb-messenger:// của Messenger, rồi kiểm tra lại có đúng chat không.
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

/// Chờ tối đa vài giây cho đúng chat hiện ra; hết giờ thì thử link kế tiếp.
static void HTTry(NSArray<NSURL *> *urls, HTCustomer *c, UIWindowScene *scene) {
    if (!urls.count) {
        HTThread *now = [HTThread currentInScene:scene];
        if (now) HTAlert(scene, @"Kiểm tra lại người nhận",
                         [NSString stringWithFormat:@"Chat vừa mở có thể không phải của %@. Xem kỹ tên trước khi nhắn.",
                          c.name.length ? c.name : c.phone]);
        else HTAlert(scene, @"Không mở được cuộc trò chuyện", @"Messenger không nhận link của chat này. Bạn tìm theo tên trong Messenger giúp nhé.");
        return;
    }
    NSArray *rest = [urls subarrayWithRange:NSMakeRange(1, urls.count - 1)];
    [UIApplication.sharedApplication openURL:urls.firstObject options:@{} completionHandler:^(BOOL ok) {
        if (!ok) { HTTry(rest, c, scene); return; }
        __block int ticks = 0;
        [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
            if (HTIsChatOf([HTThread currentInScene:scene], c)) { [timer invalidate]; return; }
            if (++ticks < 8) return;
            [timer invalidate];
            HTTry(rest, c, scene);
        }];
    }];
}

void HTOpenChat(HTCustomer *c, UIViewController *from) {
    UIWindowScene *scene = from.view.window.windowScene;
    NSRange r = [c.threadKey rangeOfString:@"[0-9]{6,}" options:NSRegularExpressionSearch];
    BOOL here = HTIsChatOf([HTThread currentInScene:scene], c);
    if (!here && r.location == NSNotFound) {
        HTShowError(from, @"Thẻ này chưa có mã cuộc trò chuyện. Bạn mở chat đó trong Messenger, bấm nút nổi rồi Lưu lại thẻ. "
                          @"Nếu vẫn báo vậy, gửi mình thông tin chẩn đoán trong mục ⋯ của danh sách khách.", nil);
        return;
    }
    NSMutableArray *urls = [NSMutableArray array];
    if (!here) {
        NSString *digits = [c.threadKey substringWithRange:r];
        for (NSString *kind in @[@"user-thread", @"thread", @"groupthreadfbid"])
            [urls addObject:[NSURL URLWithString:[NSString stringWithFormat:@"fb-messenger://%@/%@", kind, digits]]];
    }
    [from.navigationController dismissViewControllerAnimated:YES completion:^{
        if (!here) HTTry(urls, c, scene);
    }];
}
