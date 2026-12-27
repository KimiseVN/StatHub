# Bảng thông tin trên máy đọc sách (KOReader)

Plugin vẽ toàn màn hình: giờ, thời tiết, CPU/RAM/ổ đĩa, hạn mức AI, máy chủ, lịch hôm nay, nhắc việc và đếm ngược. Trang tự đọc lại mỗi 60 giây và chỉ để xem.

Cần: StatHub bản Windows có plugin này, KOReader trên máy đọc, và máy đọc cùng mạng nội bộ với PC.

## Cài đặt

1. Cắm máy đọc vào PC bằng USB, chọn chế độ kết nối máy tính.
2. Trong thư mục mã nguồn, chạy:

   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/install-koreader.ps1
   ```

3. Thoát StatHub rồi mở lại.
4. Rút máy đọc, thoát hẳn KOReader rồi mở lại, bật Wi-Fi.
5. Trang tự mở vài giây sau khi KOReader khởi động. Chạm vào màn hình hoặc bấm một phím để thoát.

Mở lại bằng **Công cụ → StatHub → Hiện bảng thông tin**, nơi cũng tắt được **Tự mở cùng KOReader**. Với giao diện ZenOS, menu này không hiện: thêm nút StatHub trong tab **Launcher** (thêm mục kiểu plugin).

Khi trang đang mở, KOReader không tự ngủ, nên hãy cắm sạc nếu để lâu.

## Chọn nội dung và bố cục

Trong **Công cụ → StatHub** (hoặc giữ ngón tay trên trang để mở danh sách mục):

- **Mục hiển thị và thứ tự**: chạm ô vuông để bật/tắt; chạm tên mục rồi dùng mũi tên ở dưới để chuyển chỗ; bấm ✓ để lưu. Giờ và ngày luôn ở trên cùng.
- **Mức chi tiết**: âm lịch, thời tiết, máy tính, token AI, máy chủ.
- **Bố cục**: 1 hoặc 2 cột, cỡ chữ, xoay ngang, đọc lại mỗi 1, 2 hoặc 5 phút.

Nội dung không vừa một màn hình được chia trang: chạm bên trái/phải hoặc bấm phím lật trang, chạm giữa để thoát.

## Khi không kết nối được

- IP của PC đã đổi: chạy lại script, hoặc sửa trong **StatHub → Địa chỉ máy tính**. Địa chỉ nhập trong menu được ưu tiên hơn script; để trống ô đó để dùng lại địa chỉ của script. Nên đặt IP cố định cho PC trong router.
- Windows hỏi quyền mạng cho StatHub: cho phép **mạng riêng**.
- Chế độ HTTPS của StatHub chưa được plugin hỗ trợ.

## Bảo mật

Script tạo một khoá trong `%APPDATA%\StatHub\ereader.key` và chép khoá đó sang máy đọc. Khoá chỉ đọc được dữ liệu của trang này, không gõ chữ, không điều khiển PC, không nhận tệp. Dữ liệu đi qua HTTP trong mạng nội bộ, nên chỉ dùng trên mạng bạn tin.

Để thu hồi, xoá file khoá hoặc chọn **Thu hồi mọi thiết bị** trong StatHub. Muốn dùng lại thì chạy script lần nữa. Lựa chọn **Ẩn thông tin cá nhân trên điện thoại** cũng ẩn tên máy và tiêu đề lịch trên máy đọc.

## Giữ máy luôn thức

Khi trang StatHub đang mở, máy không tự ngủ và không tự tắt nguồn (**Tools → StatHub → Giữ máy luôn thức khi đang xem**, mặc định bật). Đóng trang thì máy ngủ như bình thường. Nút nguồn vẫn khoá máy được. Luôn thức và giữ Wi-Fi làm pin tụt nhanh, nên cắm sạc nếu để máy một chỗ.

## Mở từ Ứng dụng của PocketBook

Biểu tượng **StatHub** trong Ứng dụng là của app riêng trên PocketBook, không cần KOReader. Cài app và biểu tượng bằng `scripts/install-pocketbook.ps1` khi máy đang cắm vào PC. Script sửa cài đặt màn hình của máy để gắn biểu tượng và giữ bản cũ trong `%APPDATA%\StatHub\reader-backup`. Plugin KOReader vẫn mở được ở **Tools → StatHub**.

