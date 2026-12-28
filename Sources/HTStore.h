#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, HTLabel) {
    HTLabelNew = 0,
    HTLabelConsulting,
    HTLabelClosed,
    HTLabelDelivered,
    HTLabelBoom,
    HTLabelCount
};

NSString *HTLabelTitle(HTLabel label);

@interface HTCustomer : NSObject
@property (nonatomic) int64_t rowID; // 0 = chưa lưu
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *phone;
@property (nonatomic, copy) NSString *address;
@property (nonatomic, copy) NSString *note;
@property (nonatomic) HTLabel label;
@property (nonatomic, strong) NSDate *createdAt;
@property (nonatomic, strong) NSDate *updatedAt;
@end

/// Chỉ dùng trên main thread.
@interface HTStore : NSObject
+ (instancetype)shared;
/// Mới sửa lên đầu. nil nếu lỗi.
- (nullable NSArray<HTCustomer *> *)allCustomers:(NSError **)error;
- (BOOL)save:(HTCustomer *)customer error:(NSError **)error;
- (BOOL)remove:(HTCustomer *)customer error:(NSError **)error;
/// Ghi CSV ra file tạm, trả về đường dẫn.
- (nullable NSURL *)exportCSV:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
