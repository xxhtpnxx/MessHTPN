#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Đoạn chat đang mở trong Messenger.
/// Bỏ chấm xanh "đang hoạt động" dính ở góc ảnh đại diện; ảnh không có chấm thì trả về nguyên vẹn. pair: ảnh ghép của nhóm.
UIImage *_Nullable HTWithoutDot(UIImage *_Nullable image, BOOL pair);
/// Link này là của nhóm chat.
BOOL HTIsGroupLink(NSString *link);

@interface HTThread : NSObject
@property (nonatomic, copy) NSString *key;   // "" nếu không đọc được
/// Để dựng link mở lại chat: "loại:mã1,mã2". "" nếu không đọc được.
@property (nonatomic, copy) NSString *link;
@property (nonatomic, copy) NSString *title; // "" nếu không đọc được
/// Mã của người hoặc nhóm này, để tìm trong kho tin nhắn.
@property (nonatomic, readonly) NSArray<NSString *> *ids;
/// Mã tài khoản đang đăng nhập.
@property (nonatomic, copy, nullable) NSString *myID;
@property (nonatomic, readonly) BOOL isGroup;
/// Ảnh đại diện trên thanh tiêu đề; chỉ có khi gọi loadAvatarInScene: và ảnh đã tải xong.
@property (nonatomic, strong, nullable) UIImage *avatar;
- (void)loadAvatarInScene:(nullable UIWindowScene *)scene;
/// nil nếu không ở trong đoạn chat nào.
+ (nullable instancetype)currentInScene:(nullable UIWindowScene *)scene;
/// Danh sách chat trong hộp thư (UITableView hoặc UICollectionView), nil nếu không thấy.
+ (nullable UIScrollView *)inboxListInScene:(nullable UIWindowScene *)scene;
/// Màn hình chat đang mở.
+ (nullable UIViewController *)chatControllerInScene:(nullable UIWindowScene *)scene;
/// Cấu trúc màn hình hiện tại để sửa lỗi. Không chứa tên, mã chat hay tin nhắn.
+ (NSString *)diagnosticsInScene:(nullable UIWindowScene *)scene;
@end

NS_ASSUME_NONNULL_END
