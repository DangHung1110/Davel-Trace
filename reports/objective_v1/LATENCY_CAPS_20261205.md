> Sao chép bằng chứng lịch sử từ `C:/Users/ADMIN/Documents/code/davel_distill_data/eval/LATENCY_CAPS_20261205.md`. Source SHA256 `a34b156d4de8f206cd2d1bf9c611bfff813e0ab87d98fe747ccd73b975abc321`. Evidence commit `3824a65` (exp/latency-caps). Fingerprints baseline `958855b0e999854c0ec56dfdb15dee89cf74d8514c4b36b0c1996e74dbc559a7`, capped `49fb12cbf9cf8080f20faa42b0a0aa8d4c5f3563d064298be23ea941e5fd1fbc`. Source runtime: BE/app/routers/itinerary.py + BE/app/services/optimizer.py; chi tiết harness/đầu vào ở báo cáo gốc.
> Không sửa raw/labels/eval outputs; chỉ đưa Markdown vào repo.

# LATENCY CAPS — 05/12/2026

## Kết luận

Hoàn thành Job A rồi Job B tuần tự, không sửa code, không commit/push. Worktree Davel-Trace-split, branch exp/latency-caps, HEAD 3824a65. Job A nối đúng 13 dòng E4 diverse còn thiếu (107→120); Job B tạo mới 62 dòng (30 standard + q01 diverse cho mỗi arm). Hai harness kết thúc exit 0 / API PILOT COMPLETE None; không có loop-restart hay OOM.

**Chưa cấu hình nào chứng minh đạt tất cả latency gate cho cả v1 và E4.** V1 caps30 đạt đầy đủ hai mode; caps25 đạt standard nhưng diverse chỉ đo q01. E4 caps30 standard p95 47,18 s và caps25 standard p95 44,99 s đều vượt 40 s. Caps30 diverse bị Modern Standby; không công nhận bảng thô là phép đo latency sạch và không thay thế raw bằng các dòng lọc.

**Khuyến nghị scoped default cho API v1 hiện tại: pool enumeration 25 s / per-solve 30 s.** Có đủ 30 standard + 30 diverse; v1 standard không mất score/plan. Diverse có một số regression nhỏ, không được nói “không mất chất lượng”. Chưa chọn per-solve 25 s thay 30 s làm global default: E4 standard vẫn fail, diverse chỉ n=1 và có quality tradeoff. Chưa promote E4; cần ngân sách bao trùm toàn request/đường fallback-refill và đo sạch trước khi chốt E4. Báo cáo này không triển khai thay đổi code/default.

## 1. Thiết lập và cách tính

- Real Uvicorn + PostgreSQL sẵn có; fixed weather prior 30°C/zero rain, HYBRID, candidate cap 40, 1 CP-SAT worker/solve, deterministic budget 5, learned filter/pointer tắt. Dùng nguyên harness, chỉ một benchmark/server hoạt động tại một thời điểm; không tạo thêm solver process pool. API tự chạy các profile bằng thread như code hiện có.
- Baseline: pool enumeration không wall cap theo work-budget, API per-solve wall 60 s. Caps30: pool25 / solve30. Caps25: pool25 / solve25. Các guard áp dụng mỗi enumeration/solve, **không phải hạn chót cho toàn HTTP request**; API có thể gọi nhiều rung/refill/solve.
- Latency gates: standard p95 ≤40 s; diverse p95 ≤90 s; max ≤120 s mỗi nhóm. p50=median; **p95 nearest-rank=sorted[ceil(0.95*n)-1]**, khớp handoff. Harness summary dùng floor(0.95*(n-1)), có thể cho p95 thấp hơn; bảng này tính lại từ raw, không sửa summary. n=1 chỉ mô tả q01, không đủ kiểm định p95 suite.
- Request gate_pass đọc theo harness: có plans và mọi passed=true; không đồng nghĩa mọi wish đều met. Q11 fail sẵn (HCS=0, must_visit warning) ở mọi nhóm đủ 30, không xuất hiện id fail hard gate mới.
- Ghép request theo (arm,mode,id), plan theo (profile,ordinal trong profile), không ghép theo index response, không ghi đè profile lặp. E4 diverse q27 có hai savings + một balanced ở cả baseline và caps30. Missing/added instance báo riêng, không gán score=0 hoặc lặng lẽ loại.
- Distinct = số tập POI khác nhau của plan có activities; ba plan rỗng không được coi là ba lựa chọn khả dụng. Giảm stops là mô tả, không tự động đồng nghĩa vi phạm yêu cầu.
- Δ=cap−baseline trong cùng arm/mode/id/profile. Mean chỉ các cặp đủ trường; cell [P/Q] = số cặp plan xấu hơn / số request có ít nhất một cặp xấu hơn, epsilon 1e-9. Utility/profit/preference/gate/met/HCS giảm là xấu hơn; unmet/warnings/excluded tăng là xấu hơn. Không trộn objective giữa hai arm.

| Config | Rows | Standard ids/arm | Diverse ids/arm | Source fingerprint |
|---|---|---|---|---|
| baseline | 120 | 30 | 30 | 958855b0e999854c0ec56dfdb15dee89cf74d8514c4b36b0c1996e74dbc559a7 |
| caps30 | 120 | 30 | 30 | 49fb12cbf9cf8080f20faa42b0a0aa8d4c5f3563d064298be23ea941e5fd1fbc |
| caps25 | 62 | 30 | 1 | 49fb12cbf9cf8080f20faa42b0a0aa8d4c5f3563d064298be23ea941e5fd1fbc |

Baseline source fingerprint khác hai cấu hình có cap hook/schema guard; caps30/caps25 cùng fingerprint. Không gọi đây là ba bộ dữ liệu cùng fingerprint. Không có sửa code trong lần thực thi này.

## 2. Latency — tất cả raw rows

| Config | Arm | Mode | n | p50 s | p95 s | max s | HTTP200 | gate_pass | Latency |
|---|---|---|---|---|---|---|---|---|---|
| baseline | v1 | standard | 30 | 27.38 | 33.88 | 34.57 | 30 | 29 | ĐẠT |
| baseline | v1 | diverse | 30 | 80.85 | 98.02 | 99.02 | 30 | 29 | FAIL |
| baseline | e4 | standard | 30 | 33.46 | 52.00 | 52.19 | 30 | 29 | FAIL |
| baseline | e4 | diverse | 30 | 99.70 | 127.37 | 188.56 | 30 | 29 | FAIL |
| caps30 | v1 | standard | 30 | 25.01 | 29.90 | 31.47 | 30 | 29 | ĐẠT |
| caps30 | v1 | diverse | 30 | 47.81 | 52.83 | 55.41 | 30 | 29 | ĐẠT |
| caps30 | e4 | standard | 30 | 31.95 | 47.18 | 50.02 | 30 | 29 | FAIL |
| caps30 | e4 | diverse | 30 | 56.61 | 190.53 | 3955.22 | 30 | 29 | FAIL |
| caps25 | v1 | standard | 30 | 26.54 | 27.74 | 30.04 | 30 | 29 | ĐẠT |
| caps25 | v1 | diverse | 1 | 50.89 | 50.89 | 50.89 | 1 | 1 | q01 đạt, chưa đủ suite |
| caps25 | e4 | standard | 30 | 27.25 | 44.99 | 48.11 | 30 | 29 | FAIL |
| caps25 | e4 | diverse | 1 | 43.78 | 43.78 | 43.78 | 1 | 1 | q01 đạt, chưa đủ suite |

HTTP200: 302/302. Baseline có sẵn schema_equal_v1=false tại E4 standard q03 (HTTP200); giữ nguyên, không sửa raw và không suy diễn là cap regression. Hai bộ capped đều schema_equal_v1=true (182/182: 120+62). Schema guard loại optional solution_pool; đây không phải semantic validation.

### Modern Standby: giữ raw, sensitivity tách riêng

| Giờ Asia/Saigon | Kernel-Power event | Nội dung |
|---|---|---|
| 18:58:39 | 506 | Enter Modern Standby — Idle Timeout |
| 19:01:06 | 507 rồi 506 | Exit/enter — Austerity Battery Drain Budget Exceeded |
| 20:05:39 | 507 | Exit — Input Mouse |
| 20:10:47 | 506 | Enter — Idle Timeout |
| 20:12:03 | 507 | Exit — Input Mouse |

Đối chiếu chuỗi response tuần tự và plans[].created_at: caps30/E4/diverse q20–q21 giao khoảng đầu; q25–q26 giao khoảng sau. Q25 loại bảo thủ (savings tạo 20:10:55, sau enter standby); không khẳng định mọi giây standby đều là CPU dừng. Không trừ sleep ước đoán khỏi elapsed, không chạy lại để thay dòng cũ. Không có standby event mới trong Job B (20:16–20:44).

| ID | elapsed s | Lưu ý |
|---|---|---|
| q20 | 190.5253 | giao Modern Standby; quality có thể nhiễu |
| q21 | 3955.2214 | giao Modern Standby; quality có thể nhiễu |
| q25 | 58.3425 | giao Modern Standby; quality có thể nhiễu |
| q26 | 92.9199 | giao Modern Standby; quality có thể nhiễu |

| Sensitivity only | n | p50 s | p95 s | max s | HTTP200 | gate_pass |
|---|---|---|---|---|---|---|
| caps30 E4 diverse bỏ 4 ca giao standby | 26 | 55.76 | 58.81 | 76.71 | 26 | 25 |

Sensitivity đạt latency nhưng chỉ còn 26 ca chọn sau quan sát, **không công nhận full-suite gate**. Bảng thô vẫn fail. E4 standard fail ở cả caps30/caps25 không do các khoảng standby trên. Job B không thay thế số đo Job A.

## 3. Quality paired theo request

Dùng đầy đủ raw pairs, kể cả ca standby. Cell = mean Δ [số request xấu hơn]. Complete = số plan passed và mọi activity_match met. Warnings_request gồm must-visit/hoạt động/thứ tự/thiếu lựa chọn; không tính cảnh báo thời tiết/chi phí thông thường.

| Config | Arm | Mode | N requests | Δ gate | Δ #plans | Δ #distinct | Δ #complete | Δ request warnings |
|---|---|---|---|---|---|---|---|---|
| caps30 | v1 | standard | 30 | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] |
| caps30 | v1 | diverse | 30 | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] |
| caps30 | e4 | standard | 30 | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] |
| caps30 | e4 | diverse | 30 | +0.0000 [0] | -0.0667 [1] | -0.0667 [1] | +0.0000 [0] | -0.2333 [0] |
| caps25 | v1 | standard | 30 | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] |
| caps25 | v1 | diverse | 1 | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] |
| caps25 | e4 | standard | 30 | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] |
| caps25 | e4 | diverse | 1 | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] | +0.0000 [0] |

Ít warnings có thể do ít plans hơn, phải đọc cùng missing instances. Q11 có ba plans rỗng passed=false trong mọi cấu hình, không phải ba lịch khả dụng.

### Missing/added profile instances

| Config | Arm | Mode | ID | Missing (profile,ordinal) | Added |
|---|---|---|---|---|---|
| caps30 | e4 | diverse | q21 | [('balanced', 1), ('experience', 1)] | [] |

E4 diverse q21 caps30 trả 1 thay vì 3, nhưng savings chuyển từ 0/2 sang 1/2 yêu cầu met. Đây là lựa chọn có tradeoff, lại giao standby; không quy toàn bộ thay đổi cho cap và không nói mọi khía cạnh đều kém hơn.

## 4. Quality paired theo từng profile

N là cặp plan instance. Cell = mean Δ [P/Q]. Activities_count là số stops; requested_met/unmet là số mong muốn. Scores.gate/excluded, cảnh báo toàn bộ và tổng số cặp/request regression có bảng tổng hợp bên dưới.

### caps30

| Arm | Mode | Profile | N | scores.utility | scores.profit | preference | activities_count | requested_met | requested_unmet | gate_pass | must_visit_HCS | warnings_request |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| v1 | standard | savings | 30 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | standard | balanced | 30 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | standard | experience | 30 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | diverse | savings | 30 | +0.001383 [2/2] | +0.034367 [2/2] | +0.009167 [2/2] | -0.066667 [2/2] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | diverse | balanced | 30 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | diverse | experience | 30 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | standard | savings | 29 | -0.001507 [4/4] | -0.012517 [3/3] | -0.012379 [3/3] | -0.034483 [1/1] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | standard | balanced | 30 | -0.000553 [1/1] | -0.020390 [1/1] | -0.004300 [1/1] | -0.033333 [1/1] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | standard | experience | 29 | +0.000017 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | diverse | savings | 30 | -0.001800 [6/6] | +0.031717 [3/3] | -0.014867 [5/5] | -0.033333 [2/2] | +0.033333 [0/0] | -0.033333 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | -0.033333 [0/0] |
| e4 | diverse | balanced | 27 | -0.001644 [2/2] | -0.081315 [2/2] | -0.006185 [2/2] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | diverse | experience | 26 | +0.000012 [1/1] | +0.000665 [0/0] | +0.001462 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |

### caps25

| Arm | Mode | Profile | N | scores.utility | scores.profit | preference | activities_count | requested_met | requested_unmet | gate_pass | must_visit_HCS | warnings_request |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| v1 | standard | savings | 30 | +0.000480 [0/0] | +0.002153 [0/0] | +0.002367 [0/0] | -0.033333 [1/1] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | standard | balanced | 30 | -0.000033 [1/1] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | standard | experience | 30 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | diverse | savings | 1 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | diverse | balanced | 1 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| v1 | diverse | experience | 1 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | standard | savings | 29 | -0.000838 [6/6] | -0.025697 [4/4] | -0.007241 [3/3] | -0.068966 [2/2] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | standard | balanced | 30 | -0.001503 [3/3] | -0.073637 [3/3] | -0.006200 [3/3] | -0.033333 [1/1] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | standard | experience | 29 | -0.002034 [4/4] | -0.005966 [2/2] | -0.009483 [3/3] | +0.000000 [1/1] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | diverse | savings | 1 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | diverse | balanced | 1 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |
| e4 | diverse | experience | 1 | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] | +0.000000 [0/0] |

### Tổng hợp plan pairs theo arm/mode

| Config | Arm | Mode | Metric | N pairs | Mean Δ | Worse pairs | Worse requests |
|---|---|---|---|---|---|---|---|
| caps30 | v1 | standard | scores.utility | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | scores.profit | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | preference | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | activities_count | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | requested_met | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | requested_unmet | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | gate_pass | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | must_visit_HCS | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | scores.gate | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | scores.excluded | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | warnings_all | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | standard | warnings_request | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | scores.utility | 90 | +0.000461 | 2 | 2 |
| caps30 | v1 | diverse | scores.profit | 90 | +0.011456 | 2 | 2 |
| caps30 | v1 | diverse | preference | 90 | +0.003056 | 2 | 2 |
| caps30 | v1 | diverse | activities_count | 90 | -0.022222 | 2 | 2 |
| caps30 | v1 | diverse | requested_met | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | requested_unmet | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | gate_pass | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | must_visit_HCS | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | scores.gate | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | scores.excluded | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | warnings_all | 90 | -0.011111 | 1 | 1 |
| caps30 | v1 | diverse | warnings_request | 90 | +0.000000 | 0 | 0 |
| caps30 | e4 | standard | scores.utility | 88 | -0.000680 | 5 | 5 |
| caps30 | e4 | standard | scores.profit | 88 | -0.011076 | 4 | 4 |
| caps30 | e4 | standard | preference | 88 | -0.005545 | 4 | 4 |
| caps30 | e4 | standard | activities_count | 88 | -0.022727 | 2 | 2 |
| caps30 | e4 | standard | requested_met | 88 | +0.000000 | 0 | 0 |
| caps30 | e4 | standard | requested_unmet | 88 | +0.000000 | 0 | 0 |
| caps30 | e4 | standard | gate_pass | 88 | +0.000000 | 0 | 0 |
| caps30 | e4 | standard | must_visit_HCS | 88 | +0.000000 | 0 | 0 |
| caps30 | e4 | standard | scores.gate | 88 | +0.000000 | 0 | 0 |
| caps30 | e4 | standard | scores.excluded | 88 | +0.000000 | 0 | 0 |
| caps30 | e4 | standard | warnings_all | 88 | -0.011364 | 0 | 0 |
| caps30 | e4 | standard | warnings_request | 88 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | scores.utility | 83 | -0.001182 | 9 | 7 |
| caps30 | e4 | diverse | scores.profit | 83 | -0.014780 | 5 | 5 |
| caps30 | e4 | diverse | preference | 83 | -0.006928 | 7 | 7 |
| caps30 | e4 | diverse | activities_count | 83 | -0.012048 | 2 | 2 |
| caps30 | e4 | diverse | requested_met | 83 | +0.012048 | 0 | 0 |
| caps30 | e4 | diverse | requested_unmet | 83 | -0.012048 | 0 | 0 |
| caps30 | e4 | diverse | gate_pass | 83 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | must_visit_HCS | 83 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | scores.gate | 83 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | scores.excluded | 83 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | warnings_all | 83 | -0.048193 | 0 | 0 |
| caps30 | e4 | diverse | warnings_request | 83 | -0.012048 | 0 | 0 |
| caps25 | v1 | standard | scores.utility | 90 | +0.000149 | 1 | 1 |
| caps25 | v1 | standard | scores.profit | 90 | +0.000718 | 0 | 0 |
| caps25 | v1 | standard | preference | 90 | +0.000789 | 0 | 0 |
| caps25 | v1 | standard | activities_count | 90 | -0.011111 | 1 | 1 |
| caps25 | v1 | standard | requested_met | 90 | +0.000000 | 0 | 0 |
| caps25 | v1 | standard | requested_unmet | 90 | +0.000000 | 0 | 0 |
| caps25 | v1 | standard | gate_pass | 90 | +0.000000 | 0 | 0 |
| caps25 | v1 | standard | must_visit_HCS | 90 | +0.000000 | 0 | 0 |
| caps25 | v1 | standard | scores.gate | 90 | +0.000000 | 0 | 0 |
| caps25 | v1 | standard | scores.excluded | 90 | +0.000000 | 0 | 0 |
| caps25 | v1 | standard | warnings_all | 90 | +0.000000 | 0 | 0 |
| caps25 | v1 | standard | warnings_request | 90 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | scores.utility | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | scores.profit | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | preference | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | activities_count | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | requested_met | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | requested_unmet | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | gate_pass | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | must_visit_HCS | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | scores.gate | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | scores.excluded | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | warnings_all | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | warnings_request | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | standard | scores.utility | 88 | -0.001459 | 13 | 9 |
| caps25 | e4 | standard | scores.profit | 88 | -0.035537 | 9 | 7 |
| caps25 | e4 | standard | preference | 88 | -0.007625 | 9 | 7 |
| caps25 | e4 | standard | activities_count | 88 | -0.034091 | 4 | 4 |
| caps25 | e4 | standard | requested_met | 88 | +0.000000 | 0 | 0 |
| caps25 | e4 | standard | requested_unmet | 88 | +0.000000 | 0 | 0 |
| caps25 | e4 | standard | gate_pass | 88 | +0.000000 | 0 | 0 |
| caps25 | e4 | standard | must_visit_HCS | 88 | +0.000000 | 0 | 0 |
| caps25 | e4 | standard | scores.gate | 88 | +0.000000 | 0 | 0 |
| caps25 | e4 | standard | scores.excluded | 88 | +0.000000 | 0 | 0 |
| caps25 | e4 | standard | warnings_all | 88 | -0.056818 | 0 | 0 |
| caps25 | e4 | standard | warnings_request | 88 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | scores.utility | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | scores.profit | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | preference | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | activities_count | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | requested_met | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | requested_unmet | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | gate_pass | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | must_visit_HCS | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | scores.gate | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | scores.excluded | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | warnings_all | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | warnings_request | 3 | +0.000000 | 0 | 0 |

## 5. Worst 5 regressions mỗi cấu hình

Thứ tự audit: hard-gate regression, giảm yêu cầu met, thêm warning yêu cầu, giảm số phương án, rồi utility/stops. Không phải chỉ số chất lượng học mới. Một case có thể đồng thời tốt hơn ở mặt khác; nêu cả hai. Giảm stops đơn lẻ không phải hard violation.

### caps30

| Arm | Mode | ID | Plans | Regression | Lưu ý |
|---|---|---|---|---|---|
| e4 | diverse | q21 | 3→1 | savings#1: U 0.9070→0.8920; stops 5→4; met 0→1; Δ request warnings -1; missing [('balanced', 1), ('experience', 1)] | Standby-confounded |
| v1 | diverse | q18 | 3→3 | savings#1: U 0.9090→0.8683; stops 6→5; met 1→1; Δ request warnings +0 | không ghi nhận overlap standby |
| e4 | standard | q25 | 3→3 | balanced#1: U 0.9135→0.8924; stops 7→6; met 0→0; Δ request warnings +0 | không ghi nhận overlap standby |
| e4 | standard | q21 | 3→3 | savings#1: U 0.9070→0.8965; stops 5→4; met 0→0; Δ request warnings +0 | không ghi nhận overlap standby |
| e4 | diverse | q18 | 3→3 | savings#1: U 0.9427→0.9653; stops 5→4; met 1→1; Δ request warnings +0 | không ghi nhận overlap standby |

Top 5 giảm utility riêng (không trộn warning/fewer-plan):

| Δ utility | Arm | Mode | ID | Profile | Ordinal |
|---|---|---|---|---|---|
| -0.040700 | v1 | diverse | q18 | savings | 1 |
| -0.028200 | e4 | diverse | q16 | savings | 1 |
| -0.025300 | e4 | diverse | q20 | balanced | 1 |
| -0.024400 | e4 | standard | q16 | savings | 1 |
| -0.022100 | e4 | diverse | q22 | savings | 1 |

### caps25

| Arm | Mode | ID | Plans | Regression | Lưu ý |
|---|---|---|---|---|---|
| e4 | standard | q21 | 3→3 | savings#1: U 0.9070→0.8604; stops 5→4; met 0→0; Δ request warnings +0 | không ghi nhận overlap standby |
| e4 | standard | q13 | 3→3 | experience#1: U 0.8829→0.8502; stops 4→3; met 1→1; Δ request warnings +0 | không ghi nhận overlap standby |
| e4 | standard | q14 | 3→3 | balanced#1: U 0.9536→0.9524; stops 8→7; met 0→0; Δ request warnings +0 | không ghi nhận overlap standby |
| e4 | standard | q30 | 3→3 | savings#1: U 0.8993→0.9042; stops 5→4; met 0→0; Δ request warnings +0 | không ghi nhận overlap standby |
| v1 | standard | q28 | 3→3 | savings#1: U 0.8578→0.8722; stops 5→4; met 1→1; Δ request warnings +0 | không ghi nhận overlap standby |

Top 5 giảm utility riêng (không trộn warning/fewer-plan):

| Δ utility | Arm | Mode | ID | Profile | Ordinal |
|---|---|---|---|---|---|
| -0.046600 | e4 | standard | q21 | savings | 1 |
| -0.032700 | e4 | standard | q13 | experience | 1 |
| -0.025300 | e4 | standard | q20 | balanced | 1 |
| -0.024400 | e4 | standard | q16 | savings | 1 |
| -0.019100 | e4 | standard | q25 | balanced | 1 |

### Thay đổi warning theo từng profile

| Config | Arm | Mode | ID | Instance | Added | Removed |
|---|---|---|---|---|---|---|
| caps30 | v1 | diverse | q17 | savings#1 | — | chi phi la uoc tinh theo muc gia, chua phai gia that |
| caps30 | v1 | diverse | q18 | savings#1 | — | Nhà thờ Chính tòa Đà Nẵng nghi vao chu nhat: chon ngay di de kiem tra |
| caps30 | v1 | diverse | q24 | savings#1 | Nhà thờ Chính tòa Đà Nẵng nghi vao chu nhat: chon ngay di de kiem tra | — |
| caps30 | e4 | standard | q25 | balanced#1 | — | Nhà thờ Chính tòa Đà Nẵng nghi vao chu nhat: chon ngay di de kiem tra |
| caps30 | e4 | diverse | q08 | savings#1 | — | chi phi la uoc tinh theo muc gia, chua phai gia that |
| caps30 | e4 | diverse | q20 | balanced#1 | — | Nhà thờ Chính tòa Đà Nẵng nghi vao chu nhat: chon ngay di de kiem tra |
| caps30 | e4 | diverse | q21 | savings#1 | — | Nhà thờ Chính tòa Đà Nẵng nghi vao chu nhat: chon ngay di de kiem tra; khong xep duoc hoat dong 'tắm biển' (beach): trong pool va khung gio dang xet; phuong an nay chua dap ung |
| caps25 | e4 | standard | q15 | savings#1 | — | Nhà thờ Chính tòa Đà Nẵng nghi vao chu nhat: chon ngay di de kiem tra |
| caps25 | e4 | standard | q17 | savings#1 | — | chi phi la uoc tinh theo muc gia, chua phai gia that |
| caps25 | e4 | standard | q20 | balanced#1 | — | Nhà thờ Chính tòa Đà Nẵng nghi vao chu nhat: chon ngay di de kiem tra |
| caps25 | e4 | standard | q21 | savings#1 | — | Nhà thờ Chính tòa Đà Nẵng nghi vao chu nhat: chon ngay di de kiem tra |
| caps25 | e4 | standard | q30 | savings#1 | — | chi phi la uoc tinh theo muc gia, chua phai gia that |

## 6. Score/objective fields bổ sung

Không có objective_j của lịch được chọn trong plans. solution_pool.*objective là số CP-SAT pool/band, không phải canonical utility của selected plan. MMR và solution_pool.selected[k] là ranking/quality chọn đa dạng; selected[k] ghép theo rank hiển thị, không phải cùng itinerary identity. Bảng này diagnostic, không cộng vào worst-regression ranking. Numeric/null/array element thiếu không impute; N chỉ cặp numeric đầy đủ hai phía.

| Config | Arm | Mode | Field | N numeric pairs | Mean Δ | Decreased pairs | Decreased requests |
|---|---|---|---|---|---|---|---|
| caps30 | v1 | diverse | mmr.quality | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | mmr.score | 90 | +0.001807 | 2 | 2 |
| caps30 | v1 | diverse | solution_pool.band_base_objective | 87 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | solution_pool.best_objective | 87 | -63.034483 | 15 | 5 |
| caps30 | v1 | diverse | solution_pool.floor_objective | 87 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | solution_pool.mmr.quality | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | solution_pool.mmr.score | 90 | +0.001807 | 2 | 2 |
| caps30 | v1 | diverse | solution_pool.selected[0].quality | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | solution_pool.selected[0].score | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | solution_pool.selected[1].quality | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | solution_pool.selected[1].score | 90 | -0.004763 | 3 | 1 |
| caps30 | v1 | diverse | solution_pool.selected[2].quality | 90 | +0.000000 | 0 | 0 |
| caps30 | v1 | diverse | solution_pool.selected[2].score | 90 | +0.010183 | 3 | 1 |
| caps30 | e4 | diverse | mmr.quality | 83 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | mmr.score | 83 | -0.000167 | 3 | 3 |
| caps30 | e4 | diverse | solution_pool.band_base_objective | 80 | -123.462500 | 22 | 8 |
| caps30 | e4 | diverse | solution_pool.best_objective | 80 | -5669.587500 | 21 | 7 |
| caps30 | e4 | diverse | solution_pool.floor_objective | 80 | -121.463125 | 22 | 8 |
| caps30 | e4 | diverse | solution_pool.mmr.quality | 83 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | solution_pool.mmr.score | 83 | -0.000167 | 3 | 3 |
| caps30 | e4 | diverse | solution_pool.selected[0].quality | 83 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | solution_pool.selected[0].score | 83 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | solution_pool.selected[1].quality | 80 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | solution_pool.selected[1].score | 80 | +0.000484 | 0 | 0 |
| caps30 | e4 | diverse | solution_pool.selected[2].quality | 78 | +0.000000 | 0 | 0 |
| caps30 | e4 | diverse | solution_pool.selected[2].score | 78 | -0.001031 | 6 | 2 |
| caps25 | v1 | diverse | mmr.quality | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | mmr.score | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.band_base_objective | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.best_objective | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.floor_objective | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.mmr.quality | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.mmr.score | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.selected[0].quality | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.selected[0].score | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.selected[1].quality | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.selected[1].score | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.selected[2].quality | 3 | +0.000000 | 0 | 0 |
| caps25 | v1 | diverse | solution_pool.selected[2].score | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | mmr.quality | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | mmr.score | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.band_base_objective | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.best_objective | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.floor_objective | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.mmr.quality | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.mmr.score | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.selected[0].quality | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.selected[0].score | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.selected[1].quality | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.selected[1].score | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.selected[2].quality | 3 | +0.000000 | 0 | 0 |
| caps25 | e4 | diverse | solution_pool.selected[2].score | 3 | +0.000000 | 0 | 0 |

diversity.objective là categorical cost_first/rating_first/novelty_first, không có mean Δ; giữ nguyên trong mọi cặp profile đã ghép. Không trộn mục tiêu giữa profile.

## 7. Verdict

| Config | v1 latency | E4 latency | Quality | Kết luận |
|---|---|---|---|---|
| baseline | standard đạt; diverse p95 98,02 >90 | standard 52,00; diverse 127,37; max188,56: fail | reference; q11 hard fail sẵn | Không đạt latency toàn suite |
| caps30 pool25/solve30 | standard/diverse đều đạt trên 30+30 | standard fail47,18; diverse raw fail/nhiễu standby, sensitivity đạt | v1 standard y nguyên; diverse có utility/stops giảm lẫn tăng. E4 có regression nhỏ; q21 ít lựa chọn nhưng thêm wish met/nhiễu | Khuyến nghị scoped API v1, chưa đủ chốt E4 |
| caps25 pool25/solve25 | standard đạt27,74; diverse q01-only | standard fail44,99; diverse q01-only43,78 không đủ suite | Không hoàn toàn không mất chất lượng; xem mean delta/P-Q và worst5. Không có hard-gate failure mới | Không chọn làm global default thay caps30, không tuyên bố E4 đạt gate |

Nếu bắt buộc gate_pass 100% trên cả 30 gold thì cả ba config không đạt vì q11 (29/30 mỗi nhóm đầy đủ). Không đổ q11 cho cap nhưng cũng không báo 100% quality pass. Một lần đo tuần tự trên một máy, có drift/load/standby, chưa replicate/CI/blind judge. Báo cáo không chốt objective E4/v1 hoặc sinh lại teacher data.

## 8. Artifacts và lệnh

Chạy từ C:/Users/ADMIN/Documents/code/Davel-Trace-split; IDS lấy đủ query_id của BE/eval/gold/t051_scoped_suite.json.

```text
Job A: DAVEL_POOL_ENUM_WALL_S=25 DAVEL_PLAN_WALL_S=30 PYTHONIOENCODING=utf-8
python reports/objective_v1/scripts/eval_objective_api_decision.py --out .../eval/latency_gate_caps_20261205 --standard-ids <30 IDS> --diverse-ids <30 IDS>

Job B: DAVEL_POOL_ENUM_WALL_S=25 DAVEL_PLAN_WALL_S=25 PYTHONIOENCODING=utf-8
python reports/objective_v1/scripts/eval_objective_api_decision.py --out .../eval/latency_gate_caps25_20261205 --standard-ids <30 IDS> --diverse-ids q01
```

| Config | Raw JSONL | SHA256 |
|---|---|---|
| baseline | C:\Users\ADMIN\Documents\code\davel_distill_data\eval\latency_gate_20261205\api_calls.jsonl | ba42641027614fe4fefdfcc47bbc6d37302e0e0756360bd82a69e912d9fc50b0 |
| caps30 | C:\Users\ADMIN\Documents\code\davel_distill_data\eval\latency_gate_caps_20261205\api_calls.jsonl | 4e463d8d6dafafeb0268e7707b97352311f8f78cd69dee2a8ad361701dd85bba |
| caps25 | C:\Users\ADMIN\Documents\code\davel_distill_data\eval\latency_gate_caps25_20261205\api_calls.jsonl | 7eda515b361c7c2832f4b5413c0a1b27d96a7a05b58c81269270a7f11de506fb |

Manifests, sanitized server logs và time-stamped summaries giữ tại từng folder. Không sửa raw eval, code/weights/default; không chạm container khác, không in secrets, không commit/push. Harness tự dừng server sau mỗi arm; không còn solver/API benchmark process của task. Worktree vẫn sạch, HEAD3824a65.
