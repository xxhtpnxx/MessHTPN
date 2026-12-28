#import "HTStore.h"
#import <sqlite3.h>

NSString *HTLabelTitle(HTLabel label) {
    switch (label) {
        case HTLabelConsulting: return @"Đang tư vấn";
        case HTLabelClosed: return @"Đã chốt";
        case HTLabelDelivered: return @"Đã giao";
        case HTLabelBoom: return @"Bom hàng";
        default: return @"Mới";
    }
}

@implementation HTCustomer
- (instancetype)init {
    if ((self = [super init])) {
        _name = @""; _phone = @""; _address = @""; _note = @"";
        _createdAt = [NSDate date];
        _updatedAt = _createdAt;
    }
    return self;
}
@end

@implementation HTStore {
    sqlite3 *_db;
}

+ (instancetype)shared {
    static HTStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ store = [HTStore new]; });
    return store;
}

- (BOOL)fail:(NSError **)error {
    if (error) {
        NSString *msg = _db ? @(sqlite3_errmsg(_db)) : @"Không mở được dữ liệu";
        *error = [NSError errorWithDomain:@"MessHTPN" code:1
                                 userInfo:@{NSLocalizedDescriptionKey: msg}];
    }
    return NO;
}

- (BOOL)open:(NSError **)error {
    if (_db) return YES;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *dir = [fm URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask
                   appropriateForURL:nil create:YES error:error];
    if (!dir) return NO;
    dir = [dir URLByAppendingPathComponent:@"MessHTPN" isDirectory:YES];
    if (![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:error]) return NO;

    NSString *path = [dir URLByAppendingPathComponent:@"customers.sqlite"].path;
    int flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX |
                SQLITE_OPEN_FILEPROTECTION_COMPLETEUNTILFIRSTUSERAUTHENTICATION;
    const char *schema =
        "CREATE TABLE IF NOT EXISTS customers ("
        "id INTEGER PRIMARY KEY AUTOINCREMENT,"
        "name TEXT NOT NULL, phone TEXT NOT NULL, address TEXT NOT NULL, note TEXT NOT NULL,"
        "label INTEGER NOT NULL, created REAL NOT NULL, updated REAL NOT NULL);";
    if (sqlite3_open_v2(path.fileSystemRepresentation, &_db, flags, NULL) != SQLITE_OK ||
        sqlite3_exec(_db, schema, NULL, NULL, NULL) != SQLITE_OK) {
        [self fail:error];
        sqlite3_close(_db);
        _db = NULL;
        return NO;
    }
    return YES;
}

static void HTBind(sqlite3_stmt *st, int i, NSString *s) {
    sqlite3_bind_text(st, i, (s ?: @"").UTF8String, -1, SQLITE_TRANSIENT);
}

static NSString *HTColumn(sqlite3_stmt *st, int i) {
    const char *c = (const char *)sqlite3_column_text(st, i);
    return (c ? [NSString stringWithUTF8String:c] : nil) ?: @"";
}

- (NSArray<HTCustomer *> *)allCustomers:(NSError **)error {
    if (![self open:error]) return nil;
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(_db, "SELECT id,name,phone,address,note,label,created,updated "
                                "FROM customers ORDER BY updated DESC", -1, &st, NULL) != SQLITE_OK) {
        [self fail:error];
        return nil;
    }
    NSMutableArray *out = [NSMutableArray array];
    int rc;
    while ((rc = sqlite3_step(st)) == SQLITE_ROW) {
        HTCustomer *c = [HTCustomer new];
        c.rowID = sqlite3_column_int64(st, 0);
        c.name = HTColumn(st, 1);
        c.phone = HTColumn(st, 2);
        c.address = HTColumn(st, 3);
        c.note = HTColumn(st, 4);
        c.label = sqlite3_column_int(st, 5);
        c.createdAt = [NSDate dateWithTimeIntervalSince1970:sqlite3_column_double(st, 6)];
        c.updatedAt = [NSDate dateWithTimeIntervalSince1970:sqlite3_column_double(st, 7)];
        [out addObject:c];
    }
    if (rc != SQLITE_DONE) {
        [self fail:error];
        out = nil;
    }
    sqlite3_finalize(st);
    return out;
}

- (BOOL)save:(HTCustomer *)c error:(NSError **)error {
    if (![self open:error]) return NO;
    BOOL insert = c.rowID == 0;
    const char *sql = insert
        ? "INSERT INTO customers(name,phone,address,note,label,updated,created) VALUES(?1,?2,?3,?4,?5,?6,?7)"
        : "UPDATE customers SET name=?1,phone=?2,address=?3,note=?4,label=?5,updated=?6 WHERE id=?7";
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(_db, sql, -1, &st, NULL) != SQLITE_OK) return [self fail:error];
    NSDate *now = [NSDate date];
    HTBind(st, 1, c.name);
    HTBind(st, 2, c.phone);
    HTBind(st, 3, c.address);
    HTBind(st, 4, c.note);
    sqlite3_bind_int(st, 5, (int)c.label);
    sqlite3_bind_double(st, 6, now.timeIntervalSince1970);
    if (insert) sqlite3_bind_double(st, 7, c.createdAt.timeIntervalSince1970);
    else sqlite3_bind_int64(st, 7, c.rowID);
    BOOL ok = sqlite3_step(st) == SQLITE_DONE;
    if (!ok) [self fail:error];
    sqlite3_finalize(st);
    if (ok) {
        if (insert) c.rowID = sqlite3_last_insert_rowid(_db);
        c.updatedAt = now;
    }
    return ok;
}

- (BOOL)remove:(HTCustomer *)c error:(NSError **)error {
    if (![self open:error]) return NO;
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(_db, "DELETE FROM customers WHERE id=?1", -1, &st, NULL) != SQLITE_OK)
        return [self fail:error];
    sqlite3_bind_int64(st, 1, c.rowID);
    BOOL ok = sqlite3_step(st) == SQLITE_DONE;
    if (!ok) [self fail:error];
    sqlite3_finalize(st);
    return ok;
}

static NSString *HTCSVField(NSString *s) {
    // Excel coi ô bắt đầu bằng các ký tự này là công thức, nên thêm ' để giữ nguyên chữ.
    if (s.length && [@"=+-@\t\r" rangeOfString:[s substringToIndex:1]].location != NSNotFound)
        s = [@"'" stringByAppendingString:s];
    return [NSString stringWithFormat:@"\"%@\"", [s stringByReplacingOccurrencesOfString:@"\"" withString:@"\"\""]];
}

static NSString *HTCSVPhone(NSString *s) {
    // ="0912..." để Excel không cắt mất số 0 đầu. Chỉ áp dụng khi toàn chữ số.
    NSCharacterSet *notDigit = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet;
    if (s.length && [s rangeOfCharacterFromSet:notDigit].location == NSNotFound)
        return [NSString stringWithFormat:@"\"=\"\"%@\"\"\"", s];
    return HTCSVField(s);
}

- (NSURL *)exportCSV:(NSError **)error {
    NSArray<HTCustomer *> *all = [self allCustomers:error];
    if (!all) return nil;
    NSDateFormatter *df = [NSDateFormatter new];
    df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    df.dateFormat = @"yyyy-MM-dd HH:mm";
    // BOM để Excel hiển thị đúng tiếng Việt.
    NSMutableString *csv = [NSMutableString stringWithString:@"\uFEFFTên,SĐT,Địa chỉ,Nhãn,Ghi chú,Ngày tạo,Cập nhật\r\n"];
    for (HTCustomer *c in all) {
        [csv appendFormat:@"%@,%@,%@,%@,%@,%@,%@\r\n",
            HTCSVField(c.name), HTCSVPhone(c.phone), HTCSVField(c.address), HTCSVField(HTLabelTitle(c.label)),
            HTCSVField(c.note), HTCSVField([df stringFromDate:c.createdAt]), HTCSVField([df stringFromDate:c.updatedAt])];
    }
    df.dateFormat = @"yyyyMMdd-HHmm";
    NSString *file = [NSString stringWithFormat:@"khach-hang-%@.csv", [df stringFromDate:[NSDate date]]];
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:file];
    NSData *data = [csv dataUsingEncoding:NSUTF8StringEncoding];
    return [data writeToURL:url options:NSDataWritingAtomic | NSDataWritingFileProtectionComplete error:error] ? url : nil;
}

@end
