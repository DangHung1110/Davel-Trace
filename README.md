# Davel Trace

Ứng dụng lập lịch du lịch Đà Nẵng cho cá nhân và nhóm. Người dùng nhập ngày đi,
ngân sách và sở thích; hệ thống đưa ra ba phương án (Tiết kiệm, Cân bằng, Trải nghiệm),
hiển thị trên bản đồ, theo dõi chi tiêu và xếp lại lịch khi có thay đổi.

- **App:** Flutter (`FE/`)
- **API và bộ lập lịch:** FastAPI, OR-Tools CP-SAT, LightGBM (`BE/`)
- **Cơ sở dữ liệu:** PostgreSQL 16
- **LLM (tùy chọn):** đọc câu tiếng Việt và giải thích kết quả, không tự lập lịch

## Cấu trúc thư mục

```text
BE/                  Backend
  app/modules/       Nghiệp vụ: tài khoản, chuyến đi, nhóm, chi tiêu, vòng đời lịch
  app/routers/       API của bộ lập lịch
  app/services/      Thuật toán lập lịch, kiểm tra lịch, thời tiết, LLM
  data/              Dữ liệu địa điểm (snapshots/danang-v2 đang dùng) và nguồn
  ml/                Mã huấn luyện và mô hình: patm (chuyển tiếp), pas (thu hẹp tìm kiếm)
  eval/              Bộ yêu cầu chuẩn và cách chấm
  migrations/        Phiên bản cơ sở dữ liệu (Alembic)
  scripts/           Vận hành: seed, sao lưu, dọn dữ liệu
  tools/             Đo độ trễ, kiểm tra lịch, dựng ma trận đường đi
  tests/             Kiểm thử unit, contract, integration, data, architecture
FE/                  App Flutter
  lib/features/      Màn hình theo tính năng
  lib/shared/, theme/  Thành phần dùng chung và màu sắc
  web/, test/        Bản web và kiểm thử
data/                Bản đồ nền PMTiles, bộ 7 địa điểm mẫu cho test
docs/                Tài liệu (mục lục: docs/README.md)
reports/             Kết quả đo và bằng chứng dữ liệu (mục lục: reports/README.md)
specs/               Đặc tả từng tính năng
index.html, server.py  Demo bản đồ tĩnh, không cần backend
compose.yaml         PostgreSQL cho máy phát triển
```

## Chạy app trên máy

Cần Python 3.10, Docker và Flutter 3.47.5. Chạy từ thư mục gốc (PowerShell).

**1. Chuẩn bị (lần đầu)**

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r BE\requirements.txt
if (!(Test-Path BE\.env)) { Copy-Item BE\.env.example BE\.env }
```

Mở `BE/.env`, đổi `POSTGRES_PASSWORD` và mật khẩu tương ứng trong `DATABASE_URL`.

**2. Backend**

```powershell
docker compose --env-file BE/.env up -d postgres
.\.venv\Scripts\python.exe -m alembic -c BE\alembic.ini upgrade head
.\.venv\Scripts\python.exe -m uvicorn BE.app.main:app --host 127.0.0.1 --port 8000
```

Kiểm tra: `http://127.0.0.1:8000/v1/health`.

**3. App (terminal thứ hai)**

```powershell
cd FE
flutter pub get
flutter run -d chrome --web-port 5501 --web-hostname 127.0.0.1 --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

Nếu backend chưa chạy, app vẫn mở dữ liệu demo và ghi rõ lựa chọn chưa được lưu.
Cấu hình LLM, email, sao lưu: [`BE/README.md`](BE/README.md). Chi tiết app: [`FE/README.md`](FE/README.md).

## Kiểm thử

```powershell
.\.venv\Scripts\python.exe -m pytest BE\tests -q
cd FE; flutter analyze; flutter test
```

## Demo bản đồ tĩnh

```powershell
python server.py
```

Mở `http://localhost:5500`: bản đồ Đà Nẵng 3D, tìm địa điểm, vẽ đường A–B và mô phỏng xe chạy.
Không dùng `python -m http.server` vì nó không hỗ trợ đọc từng phần file PMTiles.
Ô API key của VietMap có thể để trống; khi đó tìm kiếm dùng Photon và chỉ đường dùng OSRM.
Đường màu cam chỉ là đường nối tạm khi cả hai dịch vụ chỉ đường đều lỗi.

## Cắt lại bản đồ nền

`data/danang.pmtiles` và `FE/web/data/danang.pmtiles` là hai bản giống nhau, cắt từ bản đồ
Protomaps/OpenStreetMap ngày 2026-08-23. Khi cần cắt lại, tải công cụ `pmtiles` từ
[go-pmtiles releases](https://github.com/protomaps/go-pmtiles/releases) (nhóm đã dùng bản 1.31.2):

```powershell
pmtiles extract "https://build.protomaps.com/20260823.pmtiles" ".\data\danang.pmtiles" `
  --bbox=107.75,15.80,108.55,16.35 --maxzoom=15
```

Font và biểu tượng bản đồ vẫn tải từ mạng.
