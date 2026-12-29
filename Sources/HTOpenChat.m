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

static NSString *gLog = @"chưa thử";
NSString *HTOpenChatLog(void) { return gLog; }

/// Sau khi mở bằng đúng mã, tên trùng là đủ: chat mã hóa có thể mang mã khác với chat thường của cùng người.
static BOOL HTOpened(HTThread *t, HTCustomer *c) {
    if (!t) return NO;
    if (HTIsChatOf(t, c)) return YES;
    return t.title.length && c.threadTitle.length && [HTFold(t.title) isEqualToString:HTFold(c.threadTitle)];
}

/// Chờ tối đa vài giây cho đúng chat hiện ra; hết giờ thì thử link kế tiếp.
static void HTTry(NSArray<NSURL *> *urls, HTCustomer *c, UIWindowScene *scene) {
    if (!urls.count) {
        HTThread *now = [HTThread currentInScene:scene];
        if (now) HTAlert(scene, @"Kiểm tra lại người nhận",
                         [NSString stringWithFormat:@"Chat vừa mở có thể không phải của %@. Xem kỹ tên trước khi nhắn.",
                          c.name.length ? c.name : c.phone]);
        else HTAlert(scene, @"Không mở được cuộc trò chuyện",
                     @"Messenger không nhận link của chat này. Vào danh sách khách → ⋯ → Copy thông tin chẩn đoán để sửa tiếp.");
        return;
    }
    NSURL *url = urls.firstObject;
    NSArray *rest = [urls subarrayWithRange:NSMakeRange(1, urls.count - 1)];
    void (^log)(NSString *) = ^(NSString *result) { gLog = [gLog stringByAppendingFormat:@"%@: %@; ", url.host, result]; };
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL ok) {
        if (!ok) { log(@"iOS từ chối"); HTTry(rest, c, scene); return; }
        __block int ticks = 0;
        [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
            HTThread *now = [HTThread currentInScene:scene];
            if (HTOpened(now, c)) { [timer invalidate]; log(@"đúng chat"); return; }
            if (++ticks < 8) return;
            [timer invalidate];
            log(now ? @"ra chat khác" : @"không mở chat");
            HTTry(rest, c, scene);
        }];
    }];
}

/// Link theo thứ tự dễ đúng nhất. Loại 2 và 16 là nhóm (thường và mã hóa).
static NSArray<NSURL *> *HTLinks(HTCustomer *c) {
    NSArray *parts = [c.threadLink componentsSeparatedByString:@":"];
    NSArray *ids = nil;
    BOOL group = NO;
    if (parts.count == 2) {
        ids = [parts[1] componentsSeparatedByString:@","];
        group = [parts[0] integerValue] == 2 || [parts[0] integerValue] == 16;
    } else {
        NSRange r = [c.threadKey rangeOfString:@"[0-9]{6,}" options:NSRegularExpressionSearch];
        if (r.location == NSNotFound) return @[];
        ids = @[[c.threadKey substringWithRange:r]];
    }
    NSMutableArray *urls = [NSMutableArray array];
    for (NSString *kind in group ? @[@"groupthreadfbid", @"thread"] : @[@"user-thread", @"user", @"thread"])
        for (NSString *i in ids) {
            NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"fb-messenger://%@/%@", kind, i]];
            if (url) [urls addObject:url];
        }
    return urls;
}

void HTOpenChat(HTCustomer *c, UIViewController *from) {
    UIWindowScene *scene = from.view.window.windowScene;
    BOOL here = HTIsChatOf([HTThread currentInScene:scene], c);
    NSArray *urls = here ? @[] : HTLinks(c);
    if (!here && !urls.count) {
        HTShowError(from, @"Thẻ này gắn từ bản cũ nên chưa có mã chat. Bạn mở chat đó trong Messenger, bấm nút nổi rồi bấm Lưu một lần là được.", nil);
        return;
    }
    [from.navigationController dismissViewControllerAnimated:YES completion:^{
        if (here) return;
        gLog = @"";
        HTTry(urls, c, scene);
    }];
}
