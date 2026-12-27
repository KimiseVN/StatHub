# Dùng StatHub khi ở ngoài nhà (Tailscale)

StatHub không mở ra Internet. Tailscale tạo một mạng riêng có mã hoá giữa PC và điện thoại.

## Cài đặt một lần

1. Trên PC: cài Tailscale từ https://tailscale.com/download rồi đăng nhập.
2. Trên điện thoại: cài ứng dụng Tailscale, đăng nhập **cùng tài khoản** và bật kết nối.
3. Mở StatHub, vào **Devices**, chọn **Cả bên ngoài** dưới mục "Nơi dùng mã này".
4. Quét mã QR mới bằng điện thoại.

Nút "Nơi dùng mã này" chỉ hiện khi PC đang bật Tailscale.

## Cần biết

- Điện thoại đã ghép ở địa chỉ mạng nhà phải quét lại một lần: trình duyệt coi địa chỉ Tailscale là trang khác. Biểu tượng cũ trên màn hình chính không dùng được khi ra ngoài.
- Giữ Tailscale bật trên điện thoại khi mở trang. Địa chỉ `http://100.x` chỉ được mã hoá khi đi qua Tailscale.
- PC phải bật, không ngủ, và StatHub đang chạy. PC cũng phải đang nối một mạng nội bộ.
- Cổng Tailscale mở mỗi khi PC bật Tailscale. Ai được vào mạng Tailscale của bạn đều chạm được tới trang, nhưng vẫn phải ghép đôi mới điều khiển được.
- Không áp dụng khi bật HTTPS trong Settings.
- PocketBook (KOReader) vẫn chỉ xem trong mạng nhà.
