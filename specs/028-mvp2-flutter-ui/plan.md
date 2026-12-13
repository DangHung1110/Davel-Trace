# Kế hoạch triển khai

Áp dụng màu và thành phần tương tác MVP 2 trong Flutter theme. Mỗi màn dùng dữ liệu và xử lý nghiệp vụ hiện hành cho phần trình bày mới. Dùng MapLibre và PMTiles để chỉnh kiểu hiển thị của bản đồ vector. Giữ bản đồ dự phòng nếu renderer vector không khởi động được.

Nếu cần trên Android/iOS, dùng plugin WebView do Flutter duy trì để tái sử dụng renderer MapLibre. JavaScript của bản đồ nhận các thông điệp đã có về tuyến, GPS và điều khiển. Cấu hình chỉ áp dụng cho địa chỉ API triển khai của app.

Kiểm tra Flutter analyze, Flutter test, cầu nối bản đồ, bản đồ trên Chromium và màn hình demo. Kiểm tra thêm các thay đổi trên thiết bị native nếu có thiết bị kết nối.
