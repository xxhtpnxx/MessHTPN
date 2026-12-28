#import <UIKit/UIKit.h>
#import "HTStore.h"

NS_ASSUME_NONNULL_BEGIN

UIColor *HTLabelColor(HTLabel label);
void HTShowError(UIViewController *from, NSString *title, NSError *_Nullable error);
BOOL HTLockEnabled(void);
void HTSetLockEnabled(BOOL enabled);

@interface HTListViewController : UITableViewController
@end

@interface HTEditViewController : UITableViewController
- (instancetype)initWithCustomer:(HTCustomer *)customer;
/// Điền các ô còn trống từ nội dung tin nhắn.
- (void)fillFromMessage:(NSString *)text;
@end

/// Cửa sổ riêng nằm trên Messenger, chứa nút nổi và màn hình khách hàng.
@interface HTOverlayWindow : UIWindow
+ (void)install;
@end

NS_ASSUME_NONNULL_END
