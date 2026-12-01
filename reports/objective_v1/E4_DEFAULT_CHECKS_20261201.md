# Kiểm tra trước khi bật mặc định E4

## Phần 1 — API, contract và parity

Backend dùng FastAPI TestClient cùng app trong tiến trình vì Docker/PostgreSQL không khả dụng ở lượt kiểm tra này. Uvicorn + PostgreSQL và Flutter UI: **KHÔNG XÁC ĐỊNH**.

| Kiểm tra | Kết quả |
|---|---|
| API HTTP 200 tuần tự | PASS (160/160) |
| API HTTP 200 concurrency=2 | PASS (120/120; E4/diverse được bỏ đo theo cập nhật ưu tiên) |
| Schema v1/E4 tuần tự | PASS |
| Gate pass trên các response đã đo | FAIL (152/160 response tuần tự; KHÔNG ĐẠT) |
| E4 API = eval script | FAIL (9/40 giống; 31 khác) |
| HTTP 5xx | NONE |

Khác biệt schema data-dependent đã loại khỏi phép so contract: `activity_match.poi_id/start_between` optional theo spec; `plan.access_fees` được thêm khi lịch có phí theo `BE/app/services/response.py`; `template.lunch_restaurant/rest_block` nullable; mảng rỗng không xác định schema phần tử. Không còn khác biệt schema contract ở 40 gold/pilot requests.

### API-vs-script parity — finding

Trong 40 request so E4 API với `BE.eval.baselines.hybrid_itinerary`, chỉ 9 lịch trùng hoàn toàn; 31 lịch khác. Các thành phần thay đổi là POI (`poi_id`), giờ bắt đầu/kết thúc (`start`, `end`) và đôi lúc số hoạt động (`plan_length`). Ví dụ: q01 (số hoạt động); q02 (end, poi_id, start); q04 (end, poi_id, start); q05 (end, poi_id, start); q09 (end, poi_id, start); q10 (end, poi_id, start); q12 (end, poi_id, start); q14 (end, poi_id, start).

Đây là khác biệt giữa hai đường chạy hiện có: API dùng lọc hồ sơ/template và mặc định ba profile kèm kiểm tra khác biệt chéo; eval baseline chạy trực tiếp balanced retrieval/rank/solver. Kết quả parity là FAIL; chưa đổi API hay contract.

## Phần 2 — HTTP latency

Logical CPU: 12. Máy có tải nền; chỉ một tiến trình solver test, concurrency requests tối đa 2.

| Biến thể | Mode | In-flight | p50 s | p90 s | p95 s | Max s |
|---|---|---:|---:|---:|---:|---:|
| v1 | standard | 1 | 29.091 | 37.365 | 38.869 | 97.96 |
| v1 | standard | 2 | 30.878 | 38.599 | 39.309 | 106.444 |
| v1 | diverse | 1 | 86.204 | 103.999 | 105.105 | 108.6 |
| v1 | diverse | 2 | 87.677 | 97.214 | 97.647 | 119.613 |
| e4 | standard | 1 | 28.206 | 35.969 | 41.579 | 68.512 |
| e4 | standard | 2 | 39.692 | 52.678 | 67.443 | 99.188 |
| e4 | diverse | 1 | 103.482 | 127.362 | 135.467 | 240.416 |
| e4 | diverse | 2 | KHÔNG ĐO | KHÔNG ĐO | KHÔNG ĐO | KHÔNG ĐO |

E4/diverse concurrency=2: **KHÔNG ĐO** theo cập nhật ưu tiên của người dùng (không dùng phần chạy dở làm số liệu).

## Phần 3 — script-path rerun trên code hiện tại

Đã dùng lại `reports/objective_v1/scripts/eval_objective.py`: deterministic_time=5, một worker bên trong mỗi solver, hai worker process; chạy v1 xong mới chạy E4. Script-path API outputs riêng trong `C:/Users/ADMIN/Documents/code/davel_distill_data/eval/e4_default_checks_20261201/heldout_script_*.jsonl`.

Mốc 30/11 E4-fixed heldout (259): repeat 0.00/ngày; ngày vượt ride cap 14; chay 19/27; dinner 48/51 (94.1%).

| Suite | Biến thể | n | Repeat/ngày | Ngày vượt ride cap | Chay/tagged | Dinner | Gate pass |
|---|---|---:|---:|---:|---:|---:|---:|
| heldout | v1 | 259 | 0.1042 | 0 | 17/27 | 46/51 | 96.9% |
| heldout | e4 | 259 | 0.0 | 2 | 19/27 | 46/51 | 96.9% |
| gold | v1 | 30 | 0.0333 | 0 | KHÔNG XÁC ĐỊNH | KHÔNG XÁC ĐỊNH | 86.7% |
| gold | e4 | 30 | 0.0 | 0 | KHÔNG XÁC ĐỊNH | KHÔNG XÁC ĐỊNH | 86.7% |

Plans differ: 201; blind sheets: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\judge_e4_vs_v1_20261201`. 2 swapped passes, integer pair headings, chunks of about 8; Claude has not judged them.

Raw API checks and parity: `C:/Users/ADMIN/Documents/code/davel_distill_data/eval/e4_default_checks_20261201/`. API Part 3 reference (stopped at 199/289 v1) was retained at `heldout_v1.jsonl`; it is not used in the script-path metric table.

| Chunk | Pairs | Global IDs |
|---|---:|---|
| chunk01 | 8 | 1–8 |
| chunk02 | 8 | 9–16 |
| chunk03 | 8 | 17–24 |
| chunk04 | 8 | 25–32 |
| chunk05 | 8 | 33–40 |
| chunk06 | 8 | 41–48 |
| chunk07 | 8 | 49–56 |
| chunk08 | 8 | 57–64 |
| chunk09 | 8 | 65–72 |
| chunk10 | 8 | 73–80 |
| chunk11 | 8 | 81–88 |
| chunk12 | 8 | 89–96 |
| chunk13 | 8 | 97–104 |
| chunk14 | 8 | 105–112 |
| chunk15 | 8 | 113–120 |
| chunk16 | 8 | 121–128 |
| chunk17 | 8 | 129–136 |
| chunk18 | 8 | 137–144 |
| chunk19 | 8 | 145–152 |
| chunk20 | 8 | 153–160 |
| chunk21 | 8 | 161–168 |
| chunk22 | 8 | 169–176 |
| chunk23 | 8 | 177–184 |
| chunk24 | 8 | 185–192 |
| chunk25 | 8 | 193–200 |
| chunk26 | 1 | 201–201 |
