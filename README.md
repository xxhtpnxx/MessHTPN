# MessHTPN

Tweak iOS rootless (arm64, iOS 15 trở lên) giúp quản lý thông tin khách hàng ngay trong app Messenger.

## Có gì ở v0.1

- Nút nổi trong Messenger, kéo được, tự dính vào cạnh màn hình
- Thẻ khách: tên, SĐT, địa chỉ, ghi chú, nhãn màu
- Copy tin nhắn rồi bấm **+** để tự tách tên, SĐT, địa chỉ
- Tìm kiếm không cần gõ dấu, lọc theo nhãn
- Khóa bằng Face ID, che nội dung khi rời app
- Xuất CSV mở bằng Excel

## Cài đặt

Tải file `.deb` ở tab **Actions** (mục Artifacts của lần build mới nhất), giải nén, mở bằng Sileo hoặc Zebra rồi mở lại Messenger.

## Build

Linux, cần `clang`, `lld`, `dpkg-deb`, `git`, `python3` (không cần Theos):

```sh
./build.sh                    # ra file trong packages/
python3 tests/test_parser.py  # kiểm tra phần tách tin nhắn
```

## Dữ liệu

Dữ liệu chỉ lưu trong máy, ở vùng riêng của Messenger, không gửi đi đâu.
**Xóa app Messenger là mất dữ liệu**, nên hãy xuất CSV thường xuyên. Bản này chưa nhập lại được từ CSV.
File cơ sở dữ liệu không được mã hóa riêng: Face ID khóa màn hình xem, không chặn được người có quyền root trên máy.
