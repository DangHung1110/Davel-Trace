> Sao chép bằng chứng lịch sử từ `C:/Users/ADMIN/Documents/code/davel_distill_data/eval/BASELINE_ARMS_20261208.md`. Source SHA256 `84790f5d85f44375260fa0fce425caaeaf4cd91ecd315a827be6fbbc5c2d53dd`. Evidence commit `3ae02cc` trên feat/pointer-align, fingerprint `8d283d7974d85b19ba22519796f930004b072dcf99b8430c0e60e91458811f7e` (khác origin/main). Source: DATA/eval/baseline_arms_20261208/run_baselines.py, BE/app/services/plan_pipeline.py và paired eval script trên nhánh đó. Không coi số này là benchmark lại sau review fixes.
> Không sửa raw/labels/eval outputs; chỉ đưa Markdown vào repo.

# E4 baseline arms — 08/12/2026

Trạng thái: **complete**. Hai arm song song, một process/arm, solver workers=1; không pointer/filter.
Commit `3ae02cc`, source `8d283d7974d85b19ba22519796f930004b072dcf99b8430c0e60e91458811f7e`, objective SHA `5024eeeda634179f9c0ad0be8330d5d2335b41b617ba68f0e359b25460370f3b`.

Cùng 200 ID phân tầng held-out, seed20261201; E4/HYBRID/weather cố định/pool wall cap0/wall60. Không sửa hoặc resume kết quả pointer_e2e_20261208 cũ.

| Arm | Đã chạy | No-plan | Request complete | Hard gate pass | Wall p50/p95/max (s) | J mean/p5 (n) |
|---|---:|---:|---:|---:|---|---|
| reference_det5 | 200/200 | 0 | 143 | 199/200 plan | 24.9875/96.5580/249.8990 | -20.8947/-124.1251 (199) |
| control_det2p5 | 200/200 | 0 | 142 | 199/200 plan | 19.1110/53.6940/147.5010 | -21.9334/-131.0658 (199) |

| Arm | Solver status mix |
|---|---|
| reference_det5 | `{"optimal": 122, "feasible-timeout": 78}` |
| control_det2p5 | `{"optimal": 92, "feasible-timeout": 108}` |

| Control so với reference | Giá trị |
|---|---|
| Cặp J có plan cả hai | 199 |
| Raw J ratio mean / p5 | -0.0281 / 0.3240 |
| Signed retention mean / p5 | -0.0973 / 0.3187 |
| J đạt ngưỡng 99% (signed-safe) | 134/199 (67.3367%) |
| Extra no-plan | 0 |
| Request complete chênh tổng | -1 |
| Complete → partial/no-plan | 1 |
| Partial → complete | 0 |
| J thắng/hòa/thua | 5/119/75 |

J ratio chỉ lấy cặp có J và có plan, bỏ mẫu số gần0; có 54 reference J âm. Raw ratio có thể đảo nghĩa khi J âm. Signed retention = 1+(Jcontrol-Jref)/abs(Jref); ngưỡng đạt99% dùng Jcontrol >= Jref - .01*abs(Jref), tolerance1e-8. Jref=0 được xét bằng bất đẳng thức, không chia. No-plan/missing J không được gán điểm. J mean từng arm không thay thế so sánh paired.

Status là status feasible/optimal cuối được wrapper ghi nhận, không chứng minh toàn bộ trip hoặc yêu cầu ban đầu tối ưu/khả thi. Hard gate pass không đồng nghĩa request_complete.

Split tính lại bằng code notebook mới: 1320 IDs; giống split cũ: True; tái dùng 200 ID cũ: True. Mẫu: `{"gold_variant": 74, "multiday": 32, "random": 53, "conflict": 41}`. Danh sách full test và sample được đóng băng trong manifest/JSON.

Pointer OFF score calls: 0; errors: 0. Plan giống hệt có J lệch: 0/120.

Keep-awake của Windows được giữ suốt lượt chạy và nhả trong finally; guard RAM<500MB dừng cả hai worker, không loop-restart. Wall-time là đo offline khi hai arm chạy đồng thời; không phải API SLA. Modern Standby do người dùng/lid/power vẫn có thể vượt keep-awake; xem power audit nếu có trước khi dùng các số latency.

Các ID regression, raw hashes và đầy đủ metrics có trong `baseline_arms_20261208/metrics.json`. Raw JSONL append-only; request chưa chạy không được tính là no-plan. Đây là mốc det2.5 mà pointer phải vượt bằng cùng ID/contract, không chỉ vượt det5 trên vài trường hợp. Không chạy pointer A/B vì chưa có model Kaggle mới.

Kết luận control: 134/199 cặp đạt99%; 0 extra no-plan; 1 request-complete regressions. Pointer A/B sau này cần cải thiện mốc này và giữ coverage/hard gate, chưa có verdict cho pointer.


## Kiểm tra cuối và các ca cần giữ nguyên

- Lượt chạy hoàn thành trong **105.63 phút**, RAM trống thấp nhất **6922.6 MB**.
  Windows event log không có event sleep/Modern Standby (42/107/506/507) trong khoảng chạy,
  truy vấn không lỗi. Hai worker exit0, keep-awake đã nhả. `powercfg /requests` cần quyền admin
  nên không dùng được; native keep-awake API đã trả thành công và được giữ đến cuối.
- `final_audit.json` PASS: đủ200ID duy nhất/arm, đúng sample/arm/det; 400row không exception,
  pointer score calls0, mọi elapsed/J hữu hạn (trừ J=None được giữ nguyên); metrics paired tái tính khớp;
  source/commit/runner/notebook/test-IDs/teacher ZIP hashes khớp. Raw 2row và manifest E2E cũ không đổi.
- `requests_sha256` trong manifest là hash UTF-8 text canonical LF. Windows lưu file thành CRLF;
  final audit ghi cả hash byte thực và hash canonical, không sửa file để ép hash khớp.
- Pipeline inputs det5/det2.5 đi qua E4 `search_scale=1.2`, tương ứng ngân sách solver6/3;
  giống đường teacher, không phải hai cấu hình solver trực tiếp5/2.5. Các nhãn arm là ngân sách input pipeline.
- Hai arm bắt đầu đồng thời; control xong trước nên đoạn cuối reference chạy một mình.
  Last-row finish UTC: control **2026-12-08T07:27:49.272361+00:00**, reference **2026-12-08T08:00:01.742002+00:00**.
  Đây là điều kiện đo thực tế theo yêu cầu max2process, không phải latency cố định dưới cùng tải mỗi thời điểm.

**Lỗi gate chung và J thiếu:** `gv4-309770` cả hai arm chỉ xếp được1/2ngày, thiếu điểm
bắt buộc Chợ Đêm Sơn Trà nên fail HCS, J=None. Không thay J=None bằng0, không xóa row,
không gộp ca partial này vào no-plan0. Vì vậy 0no-plan không có nghĩa200/200plan hợp lệ;
199/200hardgate và199cặp J mới là các mẫu số đúng. Chưa xác định root cause toàn cục ở task đo mốc này.

**Coverage regression:** `gv4-305111` reference đáp ứng tắm biển+spa+mua sắm, còn control
chỉ đáp ứng mua sắm. J lại tăng **-97.5821 → +3.7187**. Do đó J tăng không thay thế điều kiện
đáp ứng yêu cầu; pointer phải giữ request_complete theo ID, không chỉ tăng J trung bình.

**Ratio outlier:** `gv4-309075` reference J=0.345895, control=-47.072328, signed retention=-136.0885;
`gv4-305277`: 2.081304→-97.814391. Mẫu số nhỏ làm mean ratio/signed retention bị kéo mạnh.
Không cắt hoặc winsorize outlier; đọc cùng ngưỡng99% (**134/199**), thắng/hòa/thua và deltaJ.
Mean paired deltaJ control-reference = **-1.038710** trên199cặp.
Mẫu là held-out của dữ liệu teacher đủ điều kiện training, không đại diện mọi request trong10k.

Mốc đã đủ để so sánh pointer A/B sau Kaggle: cùng200IDs/source/weights và det input2.5,
vượt control về chất lượng/tốc độ, không thêm no-plan/hard-gate failure hoặc mất coverage.
Chưa chạy pointer, chưa có kết luận model nào vượt mốc hoặc đạt API latency.
