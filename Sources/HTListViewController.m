#import "HTUI.h"
#import "HTParser.h"

static NSString *const kLockOffKey = @"MessHTPN.lockOff";

UIColor *HTLabelColor(HTLabel label) {
    switch (label) {
        case HTLabelConsulting: return UIColor.systemOrangeColor;
        case HTLabelClosed: return UIColor.systemGreenColor;
        case HTLabelDelivered: return UIColor.systemGrayColor;
        case HTLabelBoom: return UIColor.systemRedColor;
        default: return UIColor.systemBlueColor;
    }
}

void HTShowError(UIViewController *from, NSString *title, NSError *error) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:error.localizedDescription
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [from presentViewController:a animated:YES completion:nil];
}

BOOL HTLockEnabled(void) { return ![NSUserDefaults.standardUserDefaults boolForKey:kLockOffKey]; }
void HTSetLockEnabled(BOOL enabled) { [NSUserDefaults.standardUserDefaults setBool:!enabled forKey:kLockOffKey]; }

@interface HTListViewController () <UISearchResultsUpdating>
@end

@implementation HTListViewController {
    NSArray<HTCustomer *> *_all;
    NSArray<HTCustomer *> *_shown;
    NSInteger _filter; // -1 = tất cả
    UISearchController *_search;
    UIBarButtonItem *_filterItem;
    UIBarButtonItem *_moreItem;
    UILabel *_empty;
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) _filter = -1;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Khách hàng";

    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.searchResultsUpdater = self;
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchBar.placeholder = @"Tên, SĐT, địa chỉ, ghi chú";
    self.navigationItem.searchController = _search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    __weak typeof(self) weakSelf = self;
    UIAction *blank = [UIAction actionWithTitle:@"Thêm khách mới" image:[UIImage systemImageNamed:@"person.badge.plus"]
                                     identifier:nil handler:^(__kindof UIAction *a) { [weakSelf addFromClipboard:NO]; }];
    UIAction *paste = [UIAction actionWithTitle:@"Thêm từ tin nhắn đã copy" image:[UIImage systemImageNamed:@"doc.on.clipboard"]
                                     identifier:nil handler:^(__kindof UIAction *a) { [weakSelf addFromClipboard:YES]; }];
    UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"]
                                                             menu:[UIMenu menuWithChildren:@[paste, blank]]];
    add.accessibilityLabel = @"Thêm khách";
    _filterItem = [[UIBarButtonItem alloc] initWithImage:nil menu:nil];
    _filterItem.accessibilityLabel = @"Lọc theo nhãn";
    _moreItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] menu:nil];
    _moreItem.accessibilityLabel = @"Tùy chọn";
    self.navigationItem.rightBarButtonItems = @[add, _filterItem, _moreItem];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Đóng" style:UIBarButtonItemStylePlain
                                                                            target:self action:@selector(close)];
    [self rebuildMenus];

    _empty = [UILabel new];
    _empty.numberOfLines = 0;
    _empty.textAlignment = NSTextAlignmentCenter;
    _empty.textColor = UIColor.secondaryLabelColor;
    _empty.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)close { [self.navigationController dismissViewControllerAnimated:YES completion:nil]; }

- (void)rebuildMenus {
    __weak typeof(self) weakSelf = self;
    NSMutableArray *filters = [NSMutableArray array];
    for (NSInteger i = -1; i < HTLabelCount; i++) {
        UIImage *dot = i < 0 ? nil : [[UIImage systemImageNamed:@"circle.fill"]
            imageWithTintColor:HTLabelColor(i) renderingMode:UIImageRenderingModeAlwaysOriginal];
        UIAction *a = [UIAction actionWithTitle:i < 0 ? @"Tất cả" : HTLabelTitle(i) image:dot identifier:nil
                                        handler:^(__kindof UIAction *x) { [weakSelf applyFilter:i]; }];
        a.state = i == _filter ? UIMenuElementStateOn : UIMenuElementStateOff;
        [filters addObject:a];
    }
    _filterItem.menu = [UIMenu menuWithTitle:@"Lọc theo nhãn" children:filters];
    _filterItem.image = [UIImage systemImageNamed:_filter < 0 ? @"line.3.horizontal.decrease.circle"
                                                              : @"line.3.horizontal.decrease.circle.fill"];

    UIAction *csv = [UIAction actionWithTitle:@"Xuất CSV (Excel)" image:[UIImage systemImageNamed:@"square.and.arrow.up"]
                                   identifier:nil handler:^(__kindof UIAction *a) { [weakSelf exportCSV]; }];
    UIAction *lock = [UIAction actionWithTitle:@"Khóa bằng Face ID" image:[UIImage systemImageNamed:@"faceid"]
                                    identifier:nil handler:^(__kindof UIAction *a) {
        HTSetLockEnabled(!HTLockEnabled());
        [weakSelf rebuildMenus];
    }];
    lock.state = HTLockEnabled() ? UIMenuElementStateOn : UIMenuElementStateOff;
    _moreItem.menu = [UIMenu menuWithChildren:@[csv, lock]];
}

- (void)applyFilter:(NSInteger)filter {
    _filter = filter;
    [self rebuildMenus];
    [self refresh];
}

- (void)reload {
    NSError *error;
    NSArray *all = [HTStore.shared allCustomers:&error];
    if (all) _all = all;
    else HTShowError(self, @"Không đọc được danh sách khách", error);
    [self refresh];
}

- (void)refresh {
    NSString *query = HTFold([_search.searchBar.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]);
    NSInteger filter = _filter;
    _shown = [_all filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(HTCustomer *c, NSDictionary *b) {
        if (filter >= 0 && c.label != filter) return NO;
        if (!query.length) return YES;
        NSString *hay = HTFold([@[c.name, c.phone, c.address, c.note] componentsJoinedByString:@"\n"]);
        return [hay containsString:query];
    }]];
    _empty.text = _all.count ? @"Không có khách nào khớp" : @"Chưa có khách nào.\nCopy tin nhắn có SĐT, địa chỉ rồi bấm + để thêm.";
    self.tableView.backgroundView = _shown.count ? nil : _empty;
    [self.tableView reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController { [self refresh]; }

- (void)addFromClipboard:(BOOL)clipboard {
    HTEditViewController *edit = [[HTEditViewController alloc] initWithCustomer:[HTCustomer new]];
    if (clipboard) {
        NSString *text = UIPasteboard.generalPasteboard.string;
        if (!text.length) {
            HTShowError(self, @"Chưa có tin nhắn nào được copy, hoặc bạn chưa cho phép dán.", nil);
            return;
        }
        [edit fillFromMessage:text];
    }
    [self.navigationController pushViewController:edit animated:YES];
}

- (void)exportCSV {
    NSError *error;
    NSURL *url = [HTStore.shared exportCSV:&error];
    if (!url) {
        HTShowError(self, @"Không xuất được file", error);
        return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    share.popoverPresentationController.barButtonItem = _moreItem;
    share.completionWithItemsHandler = ^(UIActivityType type, BOOL done, NSArray *items, NSError *e) {
        // type == nil nghĩa là bảng chia sẻ đã đóng hẳn; nếu không thì chờ tác vụ xong.
        if (done || !type) [NSFileManager.defaultManager removeItemAtURL:url error:nil];
    };
    [self presentViewController:share animated:YES completion:nil];
}

#pragma mark - Bảng

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _shown.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"c"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"c"];
    HTCustomer *c = _shown[indexPath.row];
    UIListContentConfiguration *cfg = UIListContentConfiguration.subtitleCellConfiguration;
    cfg.text = c.name.length ? c.name : (c.phone.length ? c.phone : @"(Chưa có tên)");
    NSMutableArray *sub = [NSMutableArray arrayWithObject:HTLabelTitle(c.label)];
    if (c.name.length && c.phone.length) [sub addObject:c.phone];
    if (c.address.length) [sub addObject:c.address];
    cfg.secondaryText = [sub componentsJoinedByString:@" · "];
    cfg.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    cfg.secondaryTextProperties.numberOfLines = 2;
    cfg.image = [UIImage systemImageNamed:@"circle.fill"];
    cfg.imageProperties.tintColor = HTLabelColor(c.label);
    cfg.imageProperties.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:12];
    cell.contentConfiguration = cfg;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.navigationController pushViewController:[[HTEditViewController alloc] initWithCustomer:_shown[indexPath.row]]
                                         animated:YES];
}

@end
