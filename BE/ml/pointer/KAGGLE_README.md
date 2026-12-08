# Train lại pointer schema 2 trên Kaggle

Giữ nguyên **davel-teacher-shared-data** (10k E4); không sinh lại teacher, không train filter.

1. Upload `davel_teacher_bundle.zip` trong thư mục này thành dataset code **MỚI**,
   tên `davel-pointer-align-bundle`. Tên ZIP giữ nguyên để tương thích bộ tìm bundle.
2. Import `davel_pointer_v1.ipynb`, Add Input code mới và data cũ. Gỡ code bundle cũ;
   chọn GPU T4, Internet On. Không cần đổi dataset data.
3. Giữ `DRY_RUN=True`, chạy hết: A CPU/200 train records, B GPU/1 epoch.
   Kiểm tra `feature_schema=2`, replay audit và NumPy/Torch parity <=1e-4.
4. Tạo phiên **mới**, đặt `DRY_RUN=False`, Save Version → Save & Run All (8 epoch).
   Không dùng checkpoint dry-run cho full run. Tải `pointer_schema2_out.zip`.
5. Gửi lại deploy_a/deploy_b, metrics.json và test_ids.json. Split seed20261201
   giữ cùng request-level split filter v4. Chưa bật model hoặc chạy E2E ở notebook này.

Train/runtime dùng chung `candidate_group` và vòng replay `_greedy_hint`:
clock, opening/rest/transfer, END, windows và pool_position đều theo runtime.
Target teacher ngoài hint mask sẽ cắt prefix và được đếm trong replay audit,
không tạo nhãn giả. Teacher cũ không lưu rung ladder đã chọn: replay dùng E4
hard limits cơ sở trên pool đã lưu; top1/sequence chỉ đo trên group replay được.

Allow-list teacher source `2814191b982bfe611172b1d7207232ca5fd7fe7e94ebe9126067003934c6c492`
đi cùng E4 weights `a97b05ceebdafd9bb59a9e49b0a618bb45b76a3249c59b1159a4f354d562920f`.
Fingerprint mới khác do optimizer/pointer_hint đổi; objective, snapshot, PATM
và các hàm runtime khác giữ nguyên. Walk khi pointer OFF được so với bundle cũ.
Notebook vẫn kiểm tra chính xác code bundle hiện tại, source/weights theo cặp,
10k ID không trùng/thiếu, cùng version/HYBRID/weather/PATM/pool cap0.
Không bỏ assert hoặc chấp nhận source tùy ý; không trộn provenance.

Runtime mặc định v1, filter/pointer vẫn OFF. Artifact schema cũ bị từ chối.
