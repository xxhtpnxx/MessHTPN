#import "HTUI.h"
#import <ImageIO/ImageIO.h>

static UIImage *HTDownsample(CGImageSourceRef src, CGFloat pixels) {
    NSDictionary *opt = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES, // xoay đúng chiều theo EXIF
        (id)kCGImageSourceShouldCacheImmediately: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(pixels),
    };
    CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opt);
    if (!cg) return nil;
    UIImage *image = [UIImage imageWithCGImage:cg];
    CGImageRelease(cg);
    return image;
}

NSString *HTPhotoImport(NSData *data) {
    CGImageSourceRef src = data.length ? CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL) : NULL;
    if (!src) return nil;
    UIImage *image = HTDownsample(src, 2560);
    CFRelease(src);
    NSData *jpeg = image ? UIImageJPEGRepresentation(image, 0.85) : nil;
    if (!jpeg) return nil;
    NSString *file = [NSUUID.UUID.UUIDString stringByAppendingString:@".jpg"];
    NSURL *url = [HTStore.photoDirectory URLByAppendingPathComponent:file];
    NSDataWritingOptions opt = NSDataWritingAtomic | NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication;
    return [jpeg writeToURL:url options:opt error:nil] ? file : nil;
}

void HTPhotoLoad(NSString *file, CGFloat pixels, void (^done)(UIImage *)) {
    static NSCache *cache;
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.totalCostLimit = 80 * 1024 * 1024;
        queue = dispatch_queue_create("messhtpn.photos", dispatch_queue_attr_make_with_qos_class(NULL, QOS_CLASS_USER_INITIATED, 0));
    });
    NSString *key = [NSString stringWithFormat:@"%@@%d", file, (int)pixels];
    UIImage *hit = [cache objectForKey:key];
    if (hit) { done(hit); return; }
    dispatch_async(queue, ^{
        UIImage *image = nil;
        CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[HTStore.photoDirectory URLByAppendingPathComponent:file], NULL);
        if (src) {
            image = HTDownsample(src, pixels);
            CFRelease(src);
        }
        if (image) [cache setObject:image forKey:key cost:(NSUInteger)(image.size.width * image.size.height * 4)];
        dispatch_async(dispatch_get_main_queue(), ^{ done(image); });
    });
}

#pragma mark - Ô ảnh

@interface HTPhotoCell : UICollectionViewCell <UIScrollViewDelegate>
@property (nonatomic) BOOL zoomable;
- (void)show:(NSString *)file pixels:(CGFloat)pixels;
- (void)toggleZoomAt:(UITapGestureRecognizer *)tap;
@end

@implementation HTPhotoCell {
    UIScrollView *_scroll;
    UIImageView *_image;
    NSString *_file;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _scroll = [UIScrollView new];
        _scroll.delegate = self;
        _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _scroll.showsVerticalScrollIndicator = _scroll.showsHorizontalScrollIndicator = NO;
        _scroll.userInteractionEnabled = NO;
        _image = [UIImageView new];
        _image.contentMode = UIViewContentModeScaleAspectFit;
        [_scroll addSubview:_image];
        [self.contentView addSubview:_scroll];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitImage | UIAccessibilityTraitButton;
        self.accessibilityLabel = @"Ảnh khách hàng";
    }
    return self;
}

- (void)setZoomable:(BOOL)zoomable {
    _zoomable = zoomable;
    _scroll.userInteractionEnabled = zoomable;
    _scroll.maximumZoomScale = zoomable ? 5 : 1;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGSizeEqualToSize(_scroll.frame.size, self.bounds.size)) return;
    _scroll.zoomScale = 1;
    _scroll.frame = self.contentView.bounds;
    _image.frame = _scroll.bounds;
    _scroll.contentSize = _scroll.bounds.size;
}

- (void)show:(NSString *)file pixels:(CGFloat)pixels {
    _file = file;
    _image.image = nil;
    _scroll.zoomScale = 1;
    __weak typeof(self) weakSelf = self;
    HTPhotoLoad(file, pixels, ^(UIImage *image) {
        typeof(self) me = weakSelf;
        if (me && [me->_file isEqualToString:file]) me->_image.image = image;
    });
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView { return _zoomable ? _image : nil; }

- (void)toggleZoomAt:(UITapGestureRecognizer *)tap {
    if (_scroll.zoomScale > 1.01) { [_scroll setZoomScale:1 animated:YES]; return; }
    CGPoint p = [tap locationInView:_image];
    CGSize s = CGSizeMake(_scroll.bounds.size.width / 2.5, _scroll.bounds.size.height / 2.5);
    [_scroll zoomToRect:CGRectMake(p.x - s.width / 2, p.y - s.height / 2, s.width, s.height) animated:YES];
}

@end

static UICollectionView *HTPagingCollection(id owner) {
    UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
    layout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    layout.minimumLineSpacing = layout.minimumInteritemSpacing = 0;
    UICollectionView *cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    cv.pagingEnabled = YES;
    cv.showsHorizontalScrollIndicator = NO;
    cv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    cv.dataSource = owner;
    cv.delegate = owner;
    [cv registerClass:HTPhotoCell.class forCellWithReuseIdentifier:@"p"];
    return cv;
}

static UILabel *HTCounter(void) {
    UILabel *l = [UILabel new];
    l.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    l.textColor = UIColor.whiteColor;
    l.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    l.textAlignment = NSTextAlignmentCenter;
    l.layer.cornerRadius = 12;
    l.clipsToBounds = YES;
    return l;
}

#pragma mark - Hàng ảnh trong thẻ

@interface HTPhotoPager () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@end

@implementation HTPhotoPager {
    UICollectionView *_cv;
    UILabel *_counter;
    UILabel *_empty;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _photos = @[];
        self.backgroundColor = UIColor.tertiarySystemFillColor;
        _cv = HTPagingCollection(self);
        _cv.backgroundColor = UIColor.clearColor;
        [self addSubview:_cv];
        _counter = HTCounter();
        [self addSubview:_counter];
        _empty = [UILabel new];
        _empty.text = @"Chưa có ảnh";
        _empty.textAlignment = NSTextAlignmentCenter;
        _empty.textColor = UIColor.secondaryLabelColor;
        [self addSubview:_empty];
    }
    return self;
}

- (NSInteger)page { return _cv.bounds.size.width > 0 ? (NSInteger)round(_cv.contentOffset.x / _cv.bounds.size.width) : 0; }

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGSizeEqualToSize(_cv.frame.size, self.bounds.size)) {
        NSInteger page = [self page];
        _cv.frame = self.bounds;
        [_cv.collectionViewLayout invalidateLayout];
        _cv.contentOffset = CGPointMake(page * self.bounds.size.width, 0);
    }
    _empty.frame = self.bounds;
    _counter.frame = CGRectMake(self.bounds.size.width - 64, self.bounds.size.height - 36, 52, 24);
}

- (void)setPhotos:(NSArray<NSString *> *)photos {
    _photos = [photos copy];
    _empty.hidden = photos.count > 0;
    [_cv reloadData];
    [self updateCounter];
}

- (void)updateCounter {
    _counter.hidden = _photos.count < 2;
    _counter.text = [NSString stringWithFormat:@"%ld/%lu", (long)MIN([self page] + 1, (NSInteger)_photos.count), (unsigned long)_photos.count];
}

- (void)scrollTo:(NSInteger)index {
    [self layoutIfNeeded];
    if (index < 0 || index >= (NSInteger)_photos.count) return;
    [_cv layoutIfNeeded];
    _cv.contentOffset = CGPointMake(index * _cv.bounds.size.width, 0);
    [self updateCounter];
}

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)section { return _photos.count; }
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip { return cv.bounds.size; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    HTPhotoCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"p" forIndexPath:ip];
    [cell show:_photos[ip.item] pixels:1400];
    return cell;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip { if (self.onTap) self.onTap(ip.item); }
- (void)scrollViewDidScroll:(UIScrollView *)scrollView { [self updateCounter]; }

@end

#pragma mark - Toàn màn hình

@interface HTPhotoViewer () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@end

@implementation HTPhotoViewer {
    NSMutableArray<NSString *> *_photos;
    NSInteger _index;
    UICollectionView *_cv;
    UILabel *_counter;
    UIButton *_share;
}

- (instancetype)initWithPhotos:(NSArray<NSString *> *)photos index:(NSInteger)index {
    if ((self = [super init])) {
        _photos = [photos mutableCopy];
        _index = index;
        self.modalPresentationStyle = UIModalPresentationFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (UIButton *)button:(NSString *)symbol label:(NSString *)label action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *cfg = UIButtonConfiguration.filledButtonConfiguration;
    cfg.image = [UIImage systemImageNamed:symbol];
    cfg.baseBackgroundColor = [UIColor colorWithWhite:0.15 alpha:0.9];
    cfg.baseForegroundColor = UIColor.whiteColor;
    cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    b.configuration = cfg;
    b.accessibilityLabel = label;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    [NSLayoutConstraint activateConstraints:@[[b.widthAnchor constraintEqualToConstant:44], [b.heightAnchor constraintEqualToConstant:44]]];
    return b;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    _cv = HTPagingCollection(self);
    _cv.backgroundColor = UIColor.blackColor;
    [self.view addSubview:_cv];
    UITapGestureRecognizer *twice = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTap:)];
    twice.numberOfTapsRequired = 2;
    [_cv addGestureRecognizer:twice];

    UIButton *close = [self button:@"xmark" label:@"Đóng" action:@selector(close)];
    _share = [self button:@"square.and.arrow.up" label:@"Chia sẻ" action:@selector(share)];
    UIButton *trash = [self button:@"trash" label:@"Xóa ảnh" action:@selector(confirmDelete)];
    _counter = HTCounter();
    _counter.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_counter];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [close.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [close.topAnchor constraintEqualToAnchor:g.topAnchor constant:8],
        [_counter.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [_counter.centerYAnchor constraintEqualToAnchor:close.centerYAnchor],
        [_counter.widthAnchor constraintEqualToConstant:64],
        [_counter.heightAnchor constraintEqualToConstant:24],
        [_share.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [_share.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-8],
        [trash.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [trash.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-8],
    ]];
    [self updateCounter];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (CGSizeEqualToSize(_cv.frame.size, self.view.bounds.size)) return;
    NSInteger index = _index;
    _cv.frame = self.view.bounds;
    [_cv.collectionViewLayout invalidateLayout];
    [_cv layoutIfNeeded];
    _cv.contentOffset = CGPointMake(index * _cv.bounds.size.width, 0);
    _index = index;
    [self updateCounter];
}

- (void)updateCounter { _counter.text = [NSString stringWithFormat:@"%ld/%lu", (long)_index + 1, (unsigned long)_photos.count]; }

- (void)scrollViewDidScroll:(UIScrollView *)s {
    if (!(s.tracking || s.decelerating || s.dragging) || s.bounds.size.width <= 0) return;
    _index = MIN(MAX((NSInteger)round(s.contentOffset.x / s.bounds.size.width), 0), (NSInteger)_photos.count - 1);
    [self updateCounter];
}

- (void)doubleTap:(UITapGestureRecognizer *)tap {
    [(HTPhotoCell *)[_cv cellForItemAtIndexPath:[NSIndexPath indexPathForItem:_index inSection:0]] toggleZoomAt:tap];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)share {
    NSURL *url = [HTStore.photoDirectory URLByAppendingPathComponent:_photos[_index]];
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    a.popoverPresentationController.sourceView = _share;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)confirmDelete {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Xóa ảnh này?" message:@"Ảnh mất hẳn sau khi bạn bấm Lưu thẻ."
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Giữ lại" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Xóa" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        NSString *file = self->_photos[self->_index];
        [self->_photos removeObjectAtIndex:self->_index];
        if (self.onDelete) self.onDelete(file);
        if (!self->_photos.count) { [self close]; return; }
        self->_index = MIN(self->_index, (NSInteger)self->_photos.count - 1);
        [self->_cv reloadData];
        [self->_cv layoutIfNeeded];
        self->_cv.contentOffset = CGPointMake(self->_index * self->_cv.bounds.size.width, 0);
        [self updateCounter];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)section { return _photos.count; }
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip { return cv.bounds.size; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    HTPhotoCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"p" forIndexPath:ip];
    cell.zoomable = YES;
    [cell show:_photos[ip.item] pixels:2560];
    return cell;
}

@end
