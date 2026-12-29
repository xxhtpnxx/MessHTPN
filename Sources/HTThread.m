// Nhận diện đoạn chat đang mở mà không hook Messenger.
//
// Màn hình chat là MSGThreadViewController, giữ một MSGModel tên _threadViewContext. Messenger đổi tên trường
// theo phiên bản nên ở đây dò theo tên lúc chạy, và mọi thứ không chắc chắn thì trả về rỗng.
#import "HTThread.h"
#import "HTUI.h"
#import <mach/mach.h>
#import <objc/runtime.h>

static BOOL HTMatch(NSString *s, NSString *pattern) {
    return [s rangeOfString:pattern options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].location != NSNotFound;
}

#pragma mark - Đọc đối tượng

static BOOL HTRead(const void *from, void *to, size_t size) {
    vm_size_t got = 0;
    return from && vm_read_overwrite(mach_task_self(), (vm_address_t)from, size, (vm_address_t)to, &got) == KERN_SUCCESS && got == size;
}

static BOOL HTIsModel(id obj) {
    Class model = NSClassFromString(@"MSGModel");
    return model && [obj isKindOfClass:model];
}

/// Tên các trường của một MSGModel. Bố cục struct lấy từ mã nguồn mở SNMessenger; đọc qua vm_read nên
/// nếu bố cục đổi thì chỉ nhận về danh sách rỗng, không làm văng app.
static NSArray<NSString *> *HTModelFields(id model) {
    NSMutableArray *out = [NSMutableArray array];
    Ivar iv = class_getInstanceVariable(object_getClass(model), "_modelInfo");
    if (!iv) return out;
    const void *info = NULL;
    if (!HTRead((const char *)(__bridge const void *)model + ivar_getOffset(iv), &info, sizeof info)) return out;
    struct { const char *name; NSUInteger count; const void *fields; } head;
    if (!HTRead(info, &head, sizeof head) || head.count > 200) return out;
    for (NSUInteger i = 0; i < head.count; i++) {
        const void *str = NULL;
        // Mỗi trường: NSString *name, const char *encoding, size, type. Tên là chuỗi hằng của trình biên dịch.
        if (!HTRead((const char *)head.fields + i * 4 * sizeof(void *), &str, sizeof str)) break;
        struct { const void *isa; uint64_t flags; const char *chars; uint64_t length; } cf;
        char buf[65] = {0};
        if (!HTRead(str, &cf, sizeof cf) || cf.length == 0 || cf.length > 64 || !HTRead(cf.chars, buf, cf.length)) break;
        NSString *name = @(buf);
        if (!name || !HTMatch(name, @"^[A-Za-z_][A-Za-z0-9_]*$")) break;
        [out addObject:name];
    }
    return out;
}

/// Gọi getter không tham số của một MSGModel. Số nguyên trả về dạng NSNumber.
static id HTGet(id model, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    @try {
        if (![model respondsToSelector:sel]) return nil;
        NSMethodSignature *sig = [model methodSignatureForSelector:sel];
        if (!sig || sig.numberOfArguments != 2) return nil;
        char type = sig.methodReturnType[0];
        if (type != '@' && type != 'q' && type != 'Q') return nil;
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        inv.selector = sel;
        [inv invokeWithTarget:model];
        if (type == '@') {
            __unsafe_unretained id value = nil;
            [inv getReturnValue:&value];
            return value;
        }
        long long number = 0;
        [inv getReturnValue:&number];
        return @(number);
    } @catch (NSException *e) {
        return nil;
    }
}

/// Các ivar kiểu đối tượng, từ lớp của obj lên tới lớp hệ thống.
static void HTEachObjectIvar(id obj, void (^block)(NSString *name, NSString *type, Ivar ivar)) {
    for (Class c = object_getClass(obj); c && c != UIViewController.class && c != NSObject.class; c = class_getSuperclass(c)) {
        unsigned count = 0;
        Ivar *list = class_copyIvarList(c, &count);
        for (unsigned i = 0; i < count; i++) {
            const char *name = ivar_getName(list[i]), *type = ivar_getTypeEncoding(list[i]);
            if (name && type && type[0] == '@' && type[1] != '?') block(@(name), @(type), list[i]);
        }
        free(list);
    }
}

#pragma mark - Mã đoạn chat

static NSString *const kNotKey = @"session|lifecycle|account|viewer|self|entry|time|type|version|message|folder|community|mailbox";

static NSString *HTKeyFrom(id value, int depth) {
    if ([value isKindOfClass:NSNumber.class]) {
        long long n = [value longLongValue];
        return n > 99999 || n < -99999 ? [value stringValue] : nil;
    }
    if ([value isKindOfClass:NSString.class])
        return [value length] <= 200 && HTMatch(value, @"[0-9]{6,}") ? [value copy] : nil;
    if (depth <= 0 || !HTIsModel(value)) return nil;

    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSetWithArray:
        @[@"threadKey", @"threadPK", @"threadPk", @"threadId", @"threadID", @"threadIdentifier", @"threadFbid", @"threadFBID"]];
    for (NSString *f in HTModelFields(value))
        if (HTMatch(f, @"(key|id|pk|jid|identifier)$") && !HTMatch(f, kNotKey)) [names addObject:f];
    for (NSString *n in names) {
        NSString *key = HTKeyFrom(HTGet(value, n), depth - 1);
        if (key) return key;
    }
    return nil;
}

#pragma mark - Tên đoạn chat

static NSString *HTCleanTitle(NSString *s) {
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!s.length || s.length > 100 || HTMatch(s, @"^[0-9+ ]{1,4}$")) return nil;
    if (HTMatch(s, @"^(back|quay lại|trở lại|messenger|chats?|đoạn chat)$")) return nil;
    return s;
}

static void HTCollectText(UIView *view, UIWindow *window, CGFloat bottom, NSMutableArray *out, int *budget) {
    if (view.hidden || view.alpha < 0.05 || --*budget < 0) return;
    CGRect r = [view convertRect:view.bounds toView:window];
    if (CGRectGetMinY(r) > bottom) return;
    // Không lấy chữ trong danh sách tin nhắn chạy phía dưới thanh tiêu đề.
    if ([view isKindOfClass:UIScrollView.class]) return;
    NSString *text = nil;
    if ([view isKindOfClass:UILabel.class]) text = ((UILabel *)view).text;
    else if (!view.subviews.count && ![view isKindOfClass:UIControl.class]) text = view.accessibilityLabel;
    text = HTCleanTitle(text ?: @"");
    if (text && CGRectGetMaxY(r) <= bottom + 4 && CGRectGetWidth(r) > 0 && CGRectGetMinX(r) >= 0)
        [out addObject:@[text, @(CGRectGetMinY(r)), @(CGRectGetMinX(r))]];
    for (UIView *sub in view.subviews) HTCollectText(sub, window, bottom, out, budget);
}

static NSString *HTTitleFrom(UIViewController *vc) {
    __block NSString *found = nil;
    HTEachObjectIvar(vc, ^(NSString *name, NSString *type, Ivar iv) {
        if (found || !HTMatch(name, @"navigationData")) return;
        id data = object_getIvar(vc, iv);
        if (!HTIsModel(data)) return;
        for (NSString *n in @[@"threadName", @"threadTitle", @"displayName", @"title", @"name"]) {
            id v = HTGet(data, n);
            if ([v isKindOfClass:NSString.class] && (found = HTCleanTitle(v))) return;
        }
    });
    if (found) return found;
    if ((found = HTCleanTitle(vc.navigationItem.title ?: @""))) return found;

    // Chữ nằm cao nhất trên thanh tiêu đề là tên; dòng dưới thường là "Đang hoạt động".
    UIWindow *w = vc.view.window;
    NSMutableArray *texts = [NSMutableArray array];
    int budget = 1500;
    HTCollectText(vc.navigationController.view ?: vc.view, w, w.safeAreaInsets.top + 56, texts, &budget);
    [texts sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        double dy = [a[1] doubleValue] - [b[1] doubleValue];
        if (fabs(dy) > 3) return dy < 0 ? NSOrderedAscending : NSOrderedDescending;
        return [a[2] compare:b[2]];
    }];
    return texts.firstObject[0] ?: @"";
}

#pragma mark - Tìm màn hình chat

static void HTCollectControllers(UIViewController *vc, NSMutableArray *out, int depth) {
    if (!vc || depth > 20) return;
    if (vc.viewIfLoaded.window && !vc.view.hidden) [out addObject:vc];
    for (UIViewController *child in vc.childViewControllers) HTCollectControllers(child, out, depth + 1);
    if (vc.presentedViewController.presentingViewController == vc) HTCollectControllers(vc.presentedViewController, out, depth + 1);
}

static NSArray<UIViewController *> *HTVisibleControllers(UIWindowScene *scene) {
    NSMutableArray *out = [NSMutableArray array];
    for (UIWindow *w in scene.windows)
        if (!w.hidden && ![w isKindOfClass:HTOverlayWindow.class]) HTCollectControllers(w.rootViewController, out, 0);
    return out;
}

static UIViewController *HTChatController(UIWindowScene *scene) {
    Class known = NSClassFromString(@"MSGThreadViewController");
    for (UIViewController *vc in HTVisibleControllers(scene).reverseObjectEnumerator)
        if ((known && [vc isKindOfClass:known]) || HTMatch(NSStringFromClass(vc.class), @"ThreadView(Container)?Controller$")) return vc;
    return nil;
}

@implementation HTThread

/// Messenger 590: MSGThreadViewController._threadViewContext có sẵn threadKey, threadFbId, threadType.
static id HTContextOf(UIViewController *vc) {
    __block id found = nil;
    HTEachObjectIvar(vc, ^(NSString *name, NSString *type, Ivar iv) {
        if (found || ![name isEqualToString:@"_threadViewContext"]) return;
        id value = object_getIvar(vc, iv);
        if (HTIsModel(value)) found = value;
    });
    return found;
}

static NSString *HTPositiveID(id value) {
    return [value isKindOfClass:NSNumber.class] && [value longLongValue] > 99999 ? [value stringValue] : nil;
}

/// Mã tài khoản của người bên kia trong chat 1-1, nil nếu không chắc chắn đúng một người.
static NSString *HTOtherUser(UIViewController *vc, id context) {
    __block NSString *me = nil;
    HTEachObjectIvar(vc, ^(NSString *name, NSString *type, Ivar iv) {
        if (me || ![name isEqualToString:@"_actorId"]) return;
        id value = object_getIvar(vc, iv);
        if ([value isKindOfClass:NSString.class]) me = [value copy];
    });
    id people = HTGet(context, @"participants");
    if (!me.length || ![people isKindOfClass:NSArray.class] || [people count] > 2) return nil;
    NSMutableSet *others = [NSMutableSet set];
    for (id person in [people copy])
        for (NSString *n in @[@"contactId", @"participantId", @"userId", @"contactFbid", @"fbid", @"id"]) {
            id v = HTGet(person, n);
            NSString *found = HTPositiveID(v) ?: ([v isKindOfClass:NSString.class] && HTMatch(v, @"^[0-9]{6,}$") ? v : nil);
            if (!found) continue;
            if (![found isEqualToString:me]) [others addObject:found];
            break;
        }
    return others.count == 1 ? others.anyObject : nil;
}

+ (UIViewController *)chatControllerInScene:(UIWindowScene *)scene { return HTChatController(scene); }

+ (UIScrollView *)inboxListInScene:(UIWindowScene *)scene {
    for (UIViewController *vc in HTVisibleControllers(scene)) {
        if (!HTMatch(NSStringFromClass(vc.class), @"ThreadListViewController$")) continue;
        NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:vc.view];
        for (NSUInteger i = 0; i < queue.count && i < 400; i++) {
            UIView *v = queue[i];
            if (([v isKindOfClass:UITableView.class] || [v isKindOfClass:UICollectionView.class]) &&
                v.bounds.size.height > 300) return (UIScrollView *)v;
            [queue addObjectsFromArray:v.subviews];
        }
    }
    return nil;
}

+ (instancetype)currentInScene:(UIWindowScene *)scene {
    UIViewController *vc = HTChatController(scene);
    if (!vc) return nil;
    HTThread *t = [HTThread new];
    t.link = @"";
    id context = HTContextOf(vc);
    NSString *key = context ? HTPositiveID(HTGet(context, @"threadKey")) : nil;
    if (key) {
        NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
        NSString *other = HTOtherUser(vc, context);
        if (other) [ids addObject:other];
        [ids addObject:key];
        NSString *fbid = HTPositiveID(HTGet(context, @"threadFbId"));
        if (fbid) [ids addObject:fbid];
        id type = HTGet(context, @"threadType");
        t.link = [NSString stringWithFormat:@"%lld:%@", [type isKindOfClass:NSNumber.class] ? [type longLongValue] : 0,
                  [ids.array componentsJoinedByString:@","]];
    } else {
        // Phiên bản khác: dò theo tên trường.
        __block NSString *guess = nil;
        HTEachObjectIvar(vc, ^(NSString *name, NSString *type, Ivar iv) {
            if (!guess && HTMatch(name, @"thread(Query)?(Key|Id|PK|Identifier)$") && !HTMatch(name, kNotKey))
                guess = HTKeyFrom(object_getIvar(vc, iv), 3);
        });
        key = guess;
    }
    t.key = key ?: @"";
    t.title = HTTitleFrom(vc) ?: @"";
    return t.key.length || t.title.length ? t : nil;
}

+ (NSString *)diagnosticsInScene:(UIWindowScene *)scene {
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"MessHTPN " HT_VERSION @"\nMessenger %@\niOS %@\n\nMàn hình đang hiện:\n",
        NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"], UIDevice.currentDevice.systemVersion];
    for (UIViewController *vc in HTVisibleControllers(scene)) [s appendFormat:@"- %@\n", NSStringFromClass(vc.class)];
    HTThread *t = [self currentInScene:scene];
    [s appendFormat:@"\nMã chat: %@\nTên chat: %@\n", t.key.length ? @"đọc được" : @"KHÔNG", t.title.length ? @"đọc được" : @"KHÔNG"];
    if (t.link.length) {
        NSArray *parts = [t.link componentsSeparatedByString:@":"];
        [s appendFormat:@"Loại chat: %@, số mã: %lu\n", parts[0], (unsigned long)[parts[1] componentsSeparatedByString:@","].count];
    }
    [s appendFormat:@"App delegate: %@\nScene delegate: %@\n", NSStringFromClass([(id)UIApplication.sharedApplication.delegate class]),
        NSStringFromClass([(id)scene.delegate class])];
    UIScrollView *list = [self inboxListInScene:scene];
    if (list) {
        [s appendFormat:@"Hộp thư: %@, delegate %@\n", NSStringFromClass(list.class), NSStringFromClass([(id)list.delegate class])];
        NSMutableOrderedSet *cells = [NSMutableOrderedSet orderedSet];
        for (id cell in [(UITableView *)list visibleCells]) [cells addObject:NSStringFromClass([cell class])];
        [s appendFormat:@"Dòng: %@\n", [cells.array componentsJoinedByString:@", "]];
    }
    [s appendFormat:@"Lần mở chat gần nhất: %@\n", HTOpenChatLog()];
    UIViewController *vc = HTChatController(scene);
    if (!vc) return s;
    id context = HTContextOf(vc);
    id people = context ? HTGet(context, @"participants") : nil;
    if ([people isKindOfClass:NSArray.class] && [people count]) {
        id person = [people firstObject];
        [s appendFormat:@"Người trong chat: %lu, tìm được người kia: %@, %@\n", (unsigned long)[people count], HTOtherUser(vc, context) ? @"có" : @"KHÔNG",
            NSStringFromClass([person class])];
        if (HTIsModel(person)) [s appendFormat:@"  {%@}\n", [HTModelFields(person) componentsJoinedByString:@", "]];
        unsigned count = 0;
        Method *methods = class_copyMethodList([person class], &count);
        for (unsigned i = 0; i < count && i < 80; i++) {
            NSString *n = NSStringFromSelector(method_getName(methods[i]));
            if (HTMatch(n, @"id$")) [s appendFormat:@"  -%@\n", n];
        }
        free(methods);
    }
    [s appendFormat:@"\n%@:\n", NSStringFromClass(vc.class)];
    HTEachObjectIvar(vc, ^(NSString *name, NSString *type, Ivar iv) {
        [s appendFormat:@"  %@ %@\n", name, type];
        if (!HTMatch(name, @"key|navigationData|thread")) return;
        id value = object_getIvar(vc, iv);
        if (!HTIsModel(value)) return;
        [s appendFormat:@"    %@\n", NSStringFromClass([value class])];
        for (NSString *f in HTModelFields(value)) {
            id v = HTGet(value, f);
            [s appendFormat:@"    .%@ = %@\n", f, v ? NSStringFromClass([v class]) : @"?"];
            if (HTIsModel(v)) [s appendFormat:@"        {%@}\n", [HTModelFields(v) componentsJoinedByString:@", "]];
        }
    });
    return s;
}

@end
