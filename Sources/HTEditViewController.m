#import "HTUI.h"
#import "HTParser.h"

@implementation HTEditViewController {
    HTCustomer *_customer;
    HTLabel _label;
    UITextField *_name;
    UITextField *_phone;
    UITextView *_address;
    UITextView *_note;
    UIButton *_labelButton;
    NSArray<NSArray<UITableViewCell *> *> *_sections;
    UITableViewCell *_callCell, *_copyCell, *_pasteCell, *_deleteCell;
}

- (instancetype)initWithCustomer:(HTCustomer *)customer {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _customer = customer;
        _label = customer.label;
        self.title = customer.rowID ? @"Thẻ khách" : @"Khách mới";
        [self buildFields];
    }
    return self;
}

- (UITableViewCell *)cellWithView:(UIView *)view height:(CGFloat)height {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:view];
    UIView *c = cell.contentView;
    NSLayoutConstraint *h = [view.heightAnchor constraintGreaterThanOrEqualToConstant:height];
    h.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [view.topAnchor constraintEqualToAnchor:c.topAnchor],
        [view.bottomAnchor constraintEqualToAnchor:c.bottomAnchor],
        [view.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:16],
        [view.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-16],
        h,
    ]];
    return cell;
}

- (UITableViewCell *)actionCell:(NSString *)title symbol:(NSString *)symbol color:(UIColor *)color {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration *cfg = UIListContentConfiguration.cellConfiguration;
    cfg.text = title;
    cfg.textProperties.color = color;
    cfg.image = [UIImage systemImageNamed:symbol];
    cfg.imageProperties.tintColor = color;
    cell.contentConfiguration = cfg;
    return cell;
}

- (UITextField *)field:(NSString *)placeholder text:(NSString *)text {
    UITextField *f = [UITextField new];
    f.placeholder = placeholder;
    f.text = text;
    f.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    f.clearButtonMode = UITextFieldViewModeWhileEditing;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    return f;
}

- (UITextView *)textView:(NSString *)text label:(NSString *)label {
    UITextView *v = [UITextView new];
    v.text = text;
    v.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    v.backgroundColor = UIColor.clearColor;
    v.textContainer.lineFragmentPadding = 0;
    v.accessibilityLabel = label;
    return v;
}

- (void)buildFields {
    _name = [self field:@"Tên khách" text:_customer.name];
    _name.autocapitalizationType = UITextAutocapitalizationTypeWords;
    _phone = [self field:@"Số điện thoại" text:_customer.phone];
    _phone.keyboardType = UIKeyboardTypePhonePad;
    _address = [self textView:_customer.address label:@"Địa chỉ"];
    _note = [self textView:_customer.note label:@"Ghi chú"];

    _labelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _labelButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    _labelButton.showsMenuAsPrimaryAction = YES;
    [self updateLabelButton];

    UIColor *tint = UIColor.systemBlueColor;
    _pasteCell = [self actionCell:@"Điền từ tin nhắn đã copy" symbol:@"doc.on.clipboard" color:tint];
    _callCell = [self actionCell:@"Gọi điện" symbol:@"phone" color:tint];
    _copyCell = [self actionCell:@"Copy thông tin giao hàng" symbol:@"doc.on.doc" color:tint];
    _deleteCell = [self actionCell:@"Xóa khách này" symbol:@"trash" color:UIColor.systemRedColor];

    NSMutableArray *sections = [@[
        @[[self cellWithView:_name height:44], [self cellWithView:_phone height:44], [self cellWithView:_labelButton height:44]],
        @[[self cellWithView:_address height:76]],
        @[[self cellWithView:_note height:120]],
        @[_pasteCell, _copyCell, _callCell],
    ] mutableCopy];
    if (_customer.rowID) [sections addObject:@[_deleteCell]];
    _sections = sections;
}

- (void)updateLabelButton {
    __weak typeof(self) weakSelf = self;
    NSMutableArray *items = [NSMutableArray array];
    for (NSInteger i = 0; i < HTLabelCount; i++) {
        UIImage *dot = [[UIImage systemImageNamed:@"circle.fill"] imageWithTintColor:HTLabelColor(i)
                                                                      renderingMode:UIImageRenderingModeAlwaysOriginal];
        UIAction *a = [UIAction actionWithTitle:HTLabelTitle(i) image:dot identifier:nil
                                        handler:^(__kindof UIAction *x) { [weakSelf pickLabel:i]; }];
        a.state = i == _label ? UIMenuElementStateOn : UIMenuElementStateOff;
        [items addObject:a];
    }
    _labelButton.menu = [UIMenu menuWithTitle:@"Nhãn" children:items];
    UIButtonConfiguration *cfg = UIButtonConfiguration.plainButtonConfiguration;
    cfg.title = HTLabelTitle(_label);
    cfg.image = [UIImage systemImageNamed:@"circle.fill"];
    cfg.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:12];
    cfg.imagePadding = 8;
    cfg.baseForegroundColor = HTLabelColor(_label);
    cfg.contentInsets = NSDirectionalEdgeInsetsZero;
    _labelButton.configuration = cfg;
    _labelButton.accessibilityLabel = [@"Nhãn: " stringByAppendingString:HTLabelTitle(_label)];
}

- (void)pickLabel:(HTLabel)label {
    _label = label;
    [self updateLabelButton];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Hủy" style:UIBarButtonItemStylePlain
                                                                            target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Lưu" style:UIBarButtonItemStyleDone
                                                                             target:self action:@selector(save)];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Không cho vuốt đóng khi đang sửa, tránh mất nội dung chưa lưu.
    self.navigationController.modalInPresentation = YES;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    self.navigationController.modalInPresentation = NO;
}

static NSString *HTClean(NSString *s) {
    return [s ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (BOOL)dirty {
    return ![HTClean(_name.text) isEqualToString:_customer.name] || ![HTClean(_phone.text) isEqualToString:_customer.phone] ||
           ![HTClean(_address.text) isEqualToString:_customer.address] || ![HTClean(_note.text) isEqualToString:_customer.note] ||
           _label != _customer.label;
}

- (void)cancel {
    if (![self dirty]) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Bỏ thay đổi chưa lưu?" message:nil
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Sửa tiếp" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Bỏ" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [self.navigationController popViewControllerAnimated:YES];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)save {
    NSString *name = HTClean(_name.text), *phone = HTClean(_phone.text);
    if (!name.length && !phone.length) {
        HTShowError(self, @"Nhập ít nhất tên hoặc SĐT", nil);
        return;
    }
    HTCustomer *c = [HTCustomer new];
    c.rowID = _customer.rowID;
    c.createdAt = _customer.createdAt;
    c.name = name;
    c.phone = phone;
    c.address = HTClean(_address.text);
    c.note = HTClean(_note.text);
    c.label = _label;
    NSError *error;
    if ([HTStore.shared save:c error:&error]) [self.navigationController popViewControllerAnimated:YES];
    else HTShowError(self, @"Không lưu được", error);
}

- (void)fillFromMessage:(NSString *)text {
    HTParsed *p = HTParseMessage(text);
    if (!HTClean(_name.text).length && p.name) _name.text = p.name;
    if (!HTClean(_address.text).length && p.address) _address.text = p.address;
    NSMutableArray *extra = [p.phones mutableCopy];
    if (!HTClean(_phone.text).length && extra.count) {
        _phone.text = extra.firstObject;
        [extra removeObjectAtIndex:0];
    }
    [extra removeObject:HTClean(_phone.text)];
    if (extra.count) {
        NSString *line = [@"SĐT khác: " stringByAppendingString:[extra componentsJoinedByString:@", "]];
        NSString *note = HTClean(_note.text);
        if (![note containsString:line]) _note.text = note.length ? [NSString stringWithFormat:@"%@\n%@", note, line] : line;
    }
}

#pragma mark - Bảng

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return _sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _sections[section].count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    return _sections[indexPath.section][indexPath.row];
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"Địa chỉ" : section == 2 ? @"Ghi chú" : nil;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    UITableViewCell *cell = _sections[indexPath.section][indexPath.row];
    if (cell == _pasteCell) {
        NSString *text = UIPasteboard.generalPasteboard.string;
        if (text.length) [self fillFromMessage:text];
        else HTShowError(self, @"Chưa có tin nhắn nào được copy, hoặc bạn chưa cho phép dán.", nil);
    } else if (cell == _copyCell) {
        NSMutableArray *lines = [NSMutableArray array];
        for (NSString *s in @[HTClean(_name.text), HTClean(_phone.text), HTClean(_address.text)])
            if (s.length) [lines addObject:s];
        if (!lines.count) return;
        UIPasteboard.generalPasteboard.string = [lines componentsJoinedByString:@"\n"];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    } else if (cell == _callCell) {
        NSCharacterSet *drop = [NSCharacterSet characterSetWithCharactersInString:@"+0123456789"].invertedSet;
        NSString *num = [[_phone.text ?: @"" componentsSeparatedByCharactersInSet:drop] componentsJoinedByString:@""];
        if (!num.length) return;
        NSURL *url = [NSURL URLWithString:[@"tel:" stringByAppendingString:num]];
        if (url) [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
    } else if (cell == _deleteCell) {
        [self confirmDelete];
    }
}

- (void)confirmDelete {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Xóa khách này?" message:@"Không khôi phục lại được."
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Giữ lại" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xóa" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        NSError *error;
        if ([HTStore.shared remove:self->_customer error:&error]) [self.navigationController popViewControllerAnimated:YES];
        else HTShowError(self, @"Không xóa được", error);
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
