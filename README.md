# MessHTPN

Tweak iOS rootless (arm64, iOS 15 trở lên) giúp quản lý thông tin khách hàng ngay trong app Messenger.

## Có gì ở v0.9

- Nút nổi nhỏ nằm ngang chữ "messenger", tự dời xuống dưới thanh tiêu đề khi vào chat; kéo đi đâu cũng được
- Tự nhận SĐT khách gửi trong đoạn chat, quét được cả tin cũ
- Sao lưu và khôi phục trọn bộ khách, nhãn, ảnh bằng một file (mục ⋯)
- Mở đoạn chat rồi bấm nút nổi: ra đúng thẻ khách đã gắn, hoặc tạo thẻ mới cho chat đó
- Tự lấy tên và ảnh đại diện từ chat đang mở
- Công tắc sáng tối, chọn màu nền (có bảng màu đầy đủ); danh sách hiện ngày giờ lưu, SĐT (chạm để gọi) và ghi chú của từng khách, kèm nút **Mở chat**; nhãn xếp 2 dòng
- Nút đổi sang màu nhãn khi chat đang mở đã có thẻ
- Chạm vào đoạn chat trong thẻ (hoặc biểu tượng chat ở danh sách) để mở thẳng cuộc trò chuyện
- Ảnh khách: chụp, chọn từ thư viện, hoặc chạm vào khung ảnh để dán (dùng được với CopyHTPN); hiển thị lớn, chạm để xem toàn màn hình và phóng to
- Tự thêm, sửa, xóa nhãn (nhấn giữ nhãn để sửa hoặc xóa)
- Copy tin nhắn để tự tách tên, SĐT, địa chỉ
- Tìm kiếm không cần gõ dấu, lọc theo nhãn, khóa Face ID, xuất CSV

## Cài đặt

Thêm `xxhtpnxx/MessHTPN` vào DebHTPN, hoặc tải file `.deb` ở mục **Releases**, cài rồi mở lại Messenger.

Để ra bản mới: đổi `Version` trong file `control` rồi push lên `main`, GitHub sẽ tự build và tạo Release.

## Build

Linux, cần `clang`, `lld`, `dpkg-deb`, `git`, `python3` (không cần Theos):

```sh
./build.sh                    # ra file trong packages/
python3 tests/test_parser.py  # kiểm tra phần tách tin nhắn
python3 tests/test_schema.py  # kiểm tra nâng cấp dữ liệu cũ
```

## Dữ liệu

Dữ liệu chỉ lưu trong máy, ở vùng riêng của Messenger, không gửi đi đâu.
**Xóa app Messenger là mất dữ liệu**, nên hãy sao lưu thường xuyên và cất file ngoài Messenger (Tệp, iCloud Drive…).
File sao lưu (`.messhtpn`, thực chất là SQLite) không có mật khẩu: ai cầm file cũng đọc được thông tin khách.
Khôi phục là gộp: thêm khách thiếu, khách trùng giữ bản sửa gần nhất, không xóa khách nào.
File cơ sở dữ liệu không được mã hóa riêng: Face ID khóa màn hình xem, không chặn được người có quyền root trên máy.

## Nhận diện đoạn chat

Tweak không hook Messenger mà tìm `MSGThreadViewController` trên màn hình rồi đọc `_threadViewContext` (đã kiểm tra cấu trúc trên Messenger 590). Tên các lớp này
lấy từ mã nguồn mở [SNMessenger](https://github.com/NguyenASang/SNMessenger). Nếu bản Messenger mới làm hỏng phần này,
mở một đoạn chat, bấm nút nổi, vào danh sách khách, chọn **⋯ → Copy thông tin chẩn đoán** rồi gửi lại.

## File sao lưu ở đâu

Mặc định lưu vào `/var/jb/var/mobile/Documents/HTPN-SaoLuu`, xem bằng Filza. Xóa app không mất, nhưng **gỡ jailbreak hoặc
restore máy thì mất**, nên thỉnh thoảng hãy gửi thêm một bản lên iCloud hay máy khác. Máy không cho ghi vào đó thì tweak hỏi chỗ lưu.

## Quét SĐT

Theo thứ tự: tin đang hiện trên màn hình, kho tin nhắn mà app đã lưu trong máy (đọc trên bản sao tạm rồi xóa ngay), cuối cùng là tự
cuộn đoạn chat phía sau thẻ. Tất cả chạy trong máy; chỉ giữ lại số điện thoại, trong bộ nhớ, cho tới khi tắt app.

## Nút mở

Chọn ở danh sách khách → **⋯ → Vị trí nút mở**:

- **Dưới đảo** (mặc định): hình tròn ngay dưới Dynamic Island, cùng một chỗ trên mọi màn hình
- **Mép phải**: thanh mảnh, kéo lên xuống được
- **Nút nổi kéo tự do**

Chạm để mở thẻ của chat đang xem, nhấn giữ (hai kiểu đầu) để vào thẳng danh sách khách.

## Chỉ để ý tới khách

- **Chat đã có thẻ**: nút sáng theo màu nhãn. Thẻ chưa có SĐT thì tweak đọc tin để nhắc khi khách gửi số.
- **Chat chưa lưu**: nút mờ, tweak không đọc tin. Bấm nút để **Lưu nhanh**, **Ghi nhu cầu**, hoặc chọn **Không là khách**.
- **Nhóm chat và chat không phải khách**: ẩn nút. Đổi lại ở danh sách khách → **⋯** (hai mục "Ẩn nút ở nhóm chat" và "Chat không phải khách").

Danh sách "Không phải khách" chỉ nằm trong máy, không đi kèm file sao lưu.

## Danh sách khách

- Mỗi khách một khung, nhãn và ngày ở góc phải, mới nhất lên đầu. Nút bảng màu đổi màu khung (11 màu, hoặc tự theo công tắc sáng tối), nền quanh khung và màu phần trên.
- Nút lịch lọc theo **Tuần 1–4** của tháng này (ngày 1–7, 8–14, 15–21, 22–hết tháng), **Tháng này**, hoặc **3, 6, 9, 12 tháng** gần đây, tính theo ngày lưu hoặc ngày sửa. Dùng chung được với lọc nhãn và ô tìm kiếm.
- Mục **Đang theo** không gồm khách mang nhãn **Đã chốt**; bấm nhãn đó để xem, tìm kiếm vẫn ra. Nhấn giữ một nhãn để bật tắt **Ẩn khỏi Đang theo**.
- Chạm nhãn ở góc khung để chuyển khách sang nhãn khác, có Hoàn tác.
- Nút bảng màu có **Bộ màu có sẵn**, đổi cả phần trên, nền và khung bằng một lần bấm. Nút ⋯ chuyển màu cam khi nên sao lưu.

## Xem chung với Zalo

Mỗi app giữ dữ liệu riêng và chép một bản danh sách (tên, SĐT, địa chỉ, ghi chú, nhãn, ảnh đại diện nhỏ) ra `/var/jb/var/mobile/Documents/HTPN-Chung`
để app kia hiện chung. Bản chép **không có mật khẩu**, app khác có quyền jailbreak cũng đọc được; tắt ở **⋯ → Xem chung với Zalo** thì bản chép bị xóa.
Khách của app kia chỉ xem, gọi và mở chat; muốn sửa thì chọn "Sửa bên…" để chuyển sang app đó.

**Khách trùng SĐT** ở hai app: đầu danh sách hiện nút nhắc, đồng ý thì hai thẻ hiện thành một, có nút chat riêng cho từng app. Dữ liệu trong hai thẻ
không đổi, tách ra lúc nào cũng được. Nhãn hiện theo thẻ được sửa gần nhất.

## Nhắc hẹn và ghim

- Vuốt thẻ sang trái hoặc nhấn giữ: **Nhắc hẹn**, **Ghim**, và **Xong** khi đang có hẹn. Trong thẻ khách cũng có hai mục này.
- Đến giờ thì iPhone báo (cần bật thông báo cho app). App đang mở thì tweak hiện dòng nhắc ở trên cùng. Đang bật khóa Face ID thì thông báo không ghi tên khách.
- Đầu danh sách có dòng **Hôm nay cần liên hệ**, chạm để chỉ xem các khách đó, gồm cả khách quá hẹn.
- Lịch hẹn và ghim đi kèm file sao lưu. Khách của app kia thì đặt bên app đó.
