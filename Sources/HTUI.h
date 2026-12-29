#import <UIKit/UIKit.h>
#import "HTStore.h"
#import "HTThread.h"

NS_ASSUME_NONNULL_BEGIN

UIColor *HTColor(uint32_t rgb);
UIImage *HTDot(uint32_t rgb);
void HTShowError(UIViewController *from, NSString *title, NSError *_Nullable error);
BOOL HTLockEnabled(void);
void HTSetLockEnabled(BOOL enabled);

#pragma mark - Ảnh

/// Thu nhỏ, lưu thành JPEG (bỏ GPS), trả về tên file. Gọi được từ mọi thread.
NSString *_Nullable HTPhotoImport(NSData *data);
/// Đọc ảnh ở nền, cạnh dài tối đa `pixels`, trả về trên main thread.
void HTPhotoLoad(NSString *file, CGFloat pixels, void (^done)(UIImage *_Nullable image));

/// Hàng ảnh lớn vuốt ngang.
@interface HTPhotoPager : UIView
@property (nonatomic, copy) NSArray<NSString *> *photos;
@property (nonatomic, copy, nullable) void (^onTap)(NSInteger index);
- (void)scrollTo:(NSInteger)index;
@end

/// Xem ảnh toàn màn hình, chụm để phóng to.
@interface HTPhotoViewer : UIViewController
- (instancetype)initWithPhotos:(NSArray<NSString *> *)photos index:(NSInteger)index;
@property (nonatomic, copy, nullable) void (^onDelete)(NSString *file);
@end

#pragma mark - Nhãn

/// Hàng nhãn bấm chọn được, cuối hàng là nút thêm. Nhấn giữ một nhãn để sửa hoặc xóa.
@interface HTChipBar : UIView
@property (nonatomic, weak) UIViewController *host;
@property (nonatomic) BOOL showsAll;       // thêm "Tất cả" (id -1) ở đầu
@property (nonatomic) int64_t selectedID;
@property (nonatomic, copy, nullable) void (^onPick)(int64_t labelID);
/// Nhãn vừa được thêm, sửa hoặc xóa.
@property (nonatomic, copy, nullable) void (^onChange)(void);
- (void)reload;
@end

@interface HTLabelEditViewController : UIViewController
- (instancetype)initWithLabel:(nullable HTLabel *)label done:(void (^)(HTLabel *label))done;
@end

#pragma mark - Màn hình

@interface HTListViewController : UITableViewController
/// Nếu có, bấm một khách sẽ gọi block này thay vì mở thẻ.
@property (nonatomic, copy, nullable) void (^onPick)(HTCustomer *customer);
@end

@interface HTEditViewController : UITableViewController
- (instancetype)initWithCustomer:(HTCustomer *)customer;
/// Đoạn chat sẽ gắn vào thẻ khi bấm Lưu.
@property (nonatomic, strong, nullable) HTThread *thread;
/// Dòng nhắc hiện ở đầu thẻ.
@property (nonatomic, copy, nullable) NSString *notice;
- (void)fillName:(NSString *)name;
/// Điền các ô còn trống từ nội dung tin nhắn.
- (void)fillFromMessage:(NSString *)text;
@end

/// Cửa sổ riêng nằm trên Messenger, chứa nút nổi và màn hình khách hàng.
@interface HTOverlayWindow : UIWindow
+ (void)install;
@end

NS_ASSUME_NONNULL_END
