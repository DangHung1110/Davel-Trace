# Shared pipeline + Kaggle retraining — 02/12/2026

Branch: `feat/shared-plan-pipeline`. Báo cáo kiểm tra được lập trước khi người dùng yêu cầu commit/push và tạo PR vào main. Thực hiện theo phương án người dùng đã chốt: HYBRID, chuẩn hóa API/eval/generator, giữ nguyên hệ số E4 và chuẩn bị sinh lại full 10k. Chưa bật E4 thay v1, filter/pointer vẫn mặc định tắt.

## Thay đổi

- `plan_pipeline.prepare` dùng chung profile hard-filter, cleanup must-visit, origin/GPS/resume, retrieval có matrix, rank theo profile và template/context. API giữ contract, cảnh báo và cross-profile diversity hiện có.
- `solve_prepared` dùng chung đường giải một structural profile, gồm multiday. API dùng thời tiết live; offline dùng prior 30 C / zero rain, không network. Có parity test với cùng thời tiết, không tuyên bố lịch live luôn bằng teacher.
- HYBRID là default order mode; HARD/SOFT override còn nguyên. Chỉ fallback sau cả rung ladder và có cảnh báo.
- Teacher ghi prepared_trip, per-day pool/rank/trip thực tế, warnings, segments và source/model fingerprint; từ chối resume dữ liệu khác policy/weights/source/seed/budget. Filter/pointer đọc đúng context từng ngày, cùng split request seed 20261201.
- Generator cũ sinh 2 hoặc 3 ngày, trong khi API chỉ hỗ trợ tối đa 2. Generator mới chỉ sinh 2 ngày ở bucket multiday.
- Bundle cũ thiếu `BE/ml/patm/model.txt`, làm scorer rơi về rule trên Kaggle. Bundle mới chứa PATM, fingerprint gồm model và generator từ chối rule fallback. Đây là một lý do bổ sung để sinh lại toàn bộ teacher, không chỉ subset order.
- Notebook teacher chia 3 shard, tối đa 2 worker, os.walk finder, DRY_RUN=True, không pin numpy. Notebook filter/pointer mới tham số dataset/folder, kiểm tra đủ đúng 10k ID/provenance, pointer có GPU check; không chạy torch locally.

## Kiểm tra

| Kiểm tra | Kết quả |
|---|---|
| Hồi quy rộng, gồm baselines | 508 passed, 1 skipped (bản đầu của refactor) |
| Hồi quy code cuối, profile/optimizer/multiday/order/gate/pointer/filter/template/origin/pipeline | 500 passed, 1 skipped; 36 subtests |
| Focused tests pipeline/training/pointer | 10 passed; sau đó thêm fingerprint-model test, pipeline 4/4 passed |
| API một profile vs teacher, cùng fixed weather | 2/2 lịch bằng toàn bộ POI/giờ: gv4-300000 (1 ngày), gv4-300060 (2 ngày) |
| Smoke source cuối | 8/8 record, đủ 4 bucket, 0 error, tất cả có lịch và qua gate |
| Smoke giải nén bundle cuối | 4/4 record, đủ 4 bucket, 0 error; cùng prepared trip/rank/pool, PATM=model, gate pass |
| Lịch local vs bundle | 3/4 giống hoàn toàn; gv4-300075 local feasible-timeout, bundle optimal, J -49,3695 → -48,1901 |
| Tiny filter training từ bundle cuối | Thành công: 4 train request / 5 day examples, 4 test request; model smoke không phát hành |
| Notebook syntax / null / numpy pin | Ba notebook đạt kiểm tra cú pháp, không bare null và không pin numpy |

Nguyên nhân riêng của lệch tìm kiếm gv4-300075 giữa process: KHÔNG XÁC ĐỊNH; không quy cho thay đổi input. Không suy ra độ tái lập tuyệt đối giữa máy từ smoke. Notebook in drift để kiểm tra trước khi chạy full. Recall từ 8 record không có ý nghĩa đánh giá chất lượng model.

## Artifact dùng để upload

`C:/Users/ADMIN/Documents/code/davel_distill_data/kaggle/retrain_20261202_final/`

- `davel_teacher_bundle.zip`
- `davel_teacher_v4.ipynb`
- `davel_filter_v4_train.ipynb`
- `davel_pointer_v1.ipynb`
- `HUONG_DAN_CHAY.md`, `verification.json`

Pipeline SHA: `37acef55435d32dac8e5ec6f071487e2e5232a3d60ca5b9c23560ed3f96ce8d9`.
Objective E4 SHA giữ nguyên: `5024eeeda634179f9c0ad0be8330d5d2335b41b617ba68f0e359b25460370f3b`.
Hai thư mục artifact thử `shared_pipeline_20261202`, `shared_pipeline_ready_20261202` đã có `SUPERSEDED_DO_NOT_UPLOAD.txt`.

Raw cuối: DATA/data/shared_pipeline_patm_smoke_20261202; DATA/eval/retrain_final_bundle_check_20261202; DATA/eval/shared_pipeline_parity_20261202.json. Các lượt smoke trước được giữ lại, kể cả output lỗi, để truy vết.

## Công việc còn cần người dùng trên Kaggle

Upload bundle mới, DRY_RUN teacher, rồi chạy đủ ba shard sinh 10k; kiểm tra ID/provenance trước khi upload data mới và train filter/pointer. Giữ teacher_v4_20261201 làm archive, không dùng train chính hoặc gộp vào bộ mới. Chưa xóa teacher cũ: chỉ xóa sau khi bộ mới đã đủ và được kiểm tra, tránh mất bộ đối chiếu trước khi có bản thay thế.

Full 10k đang được người dùng chạy trên Kaggle; chưa có model GPU mới để E2E/chấm Sonnet. Các gate bật model theo handoff vẫn bắt buộc. Không sửa labels/models/eval cũ hoặc cài dependency mới. PR review bổ sung nằm tại `PR_REVIEW_20261202.md`; các điểm pointer chưa hoàn chỉnh phải được giải quyết trước khi train/bật pointer chính thức.
