# v1 / E4 trên shared pipeline — 02/12/2026

259 held-out + 30 gold; balanced, fixed weather, HYBRID, cap 40, det=5, hai solver process.

| Suite | Arm | Có lịch / gate | Repeat tổng | Window tổng | Ride-cap ngày | Ride TB | Stops TB | Dinner | Bữa chính có tag chay / request chay | Solve p50/p95 s |
|---|---|---|---:|---:|---:|---:|---:|---|---|---|
| gold | v1 | 29/30 · 29/30 | 0 | 0 | 0 | 26.55 | 4.97 | 0/0 | 0/0 | 19.81/27.30 |
| gold | e4 | 29/30 · 29/30 | 0 | 0 | 1 | 23.34 | 4.97 | 0/0 | 0/0 | 15.81/32.02 |
| heldout | v1 | 251/259 · 251/259 | 25 | 0 | 17 | 35.88 | 5.40 | 44/51 | 16/27 | 20.37/32.76 |
| heldout | e4 | 251/259 · 251/259 | 0 | 0 | 20 | 35.06 | 5.33 | 45/51 | 18/27 | 15.14/37.71 |
| heldout_outside_e4_calibration | v1 | 212/219 · 212/219 | 24 | 0 | 14 | 34.58 | 5.30 | 36/41 | 15/23 | 20.56/31.99 |
| heldout_outside_e4_calibration | e4 | 212/219 · 212/219 | 0 | 0 | 15 | 32.97 | 5.23 | 37/41 | 17/23 | 15.14/36.42 |
| e4_calibration_overlap | v1 | 39/40 · 39/40 | 1 | 0 | 3 | 42.95 | 5.92 | 8/10 | 1/4 | 17.96/33.44 |
| e4_calibration_overlap | e4 | 39/40 · 39/40 | 0 | 0 | 5 | 46.41 | 5.92 | 8/10 | 1/4 | 18.84/38.34 |

Ride-cap dùng tổng matrix ride > cap pace 60/90/120; không dùng penalty native. Quality có điều kiện trên lịch có lời giải; phân tích paired/IDs bên dưới. Không so native J của hai objective.

Nhóm outside calibration loại 40 ID calibration E4 đã ghi; không tuyên bố đây là tập chưa từng ảnh hưởng các thế hệ objective trước. Chay đo coverage tag, không khẳng định các venue thiếu tag thực tế không phục vụ món chay.

## Paired effects và ca hồi quy

```json
{
  "gold": {
    "n": 30,
    "solved_both": 29,
    "prepared_mismatch": [],
    "solver_pool_mismatch": 0,
    "v1_only_plan": [],
    "e4_only_plan": [],
    "dinner_regressions": [],
    "dinner_gains": [],
    "start_slack_increases_120min": [],
    "effects": {
      "repeat_cap": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          0.0,
          0.0
        ],
        "e4_lower": 0,
        "equal": 29,
        "e4_higher": 0
      },
      "time_window": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          0.0,
          0.0
        ],
        "e4_lower": 0,
        "equal": 29,
        "e4_higher": 0
      },
      "meal_missing": {
        "mean_delta_e4_minus_v1": -0.1724137931034483,
        "bootstrap95": [
          -0.3103448275862069,
          -0.06896551724137931
        ],
        "e4_lower": 5,
        "equal": 24,
        "e4_higher": 0
      },
      "vegetarian_missing": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          0.0,
          0.0
        ],
        "e4_lower": 0,
        "equal": 29,
        "e4_higher": 0
      },
      "ride_min": {
        "mean_delta_e4_minus_v1": -3.206896551724138,
        "bootstrap95": [
          -7.758620689655173,
          1.8275862068965518
        ],
        "e4_lower": 15,
        "equal": 6,
        "e4_higher": 8
      },
      "stops": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          -0.13793103448275862,
          0.13793103448275862
        ],
        "e4_lower": 2,
        "equal": 25,
        "e4_higher": 2
      },
      "start_slack": {
        "mean_delta_e4_minus_v1": -5.586206896551724,
        "bootstrap95": [
          -12.137931034482758,
          0.0
        ],
        "e4_lower": 10,
        "equal": 17,
        "e4_higher": 2
      },
      "end_slack": {
        "mean_delta_e4_minus_v1": 5.689655172413793,
        "bootstrap95": [
          -6.413793103448276,
          17.82758620689655
        ],
        "e4_lower": 5,
        "equal": 14,
        "e4_higher": 10
      }
    }
  },
  "heldout": {
    "n": 259,
    "solved_both": 251,
    "prepared_mismatch": [],
    "solver_pool_mismatch": 7,
    "v1_only_plan": [],
    "e4_only_plan": [],
    "dinner_regressions": [
      "gv2-000295"
    ],
    "dinner_gains": [
      "gv2-000400",
      "gv2-050388"
    ],
    "start_slack_increases_120min": [],
    "effects": {
      "repeat_cap": {
        "mean_delta_e4_minus_v1": -0.099601593625498,
        "bootstrap95": [
          -0.14342629482071714,
          -0.06374501992031872
        ],
        "e4_lower": 23,
        "equal": 228,
        "e4_higher": 0
      },
      "time_window": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          0.0,
          0.0
        ],
        "e4_lower": 0,
        "equal": 251,
        "e4_higher": 0
      },
      "meal_missing": {
        "mean_delta_e4_minus_v1": -0.11952191235059761,
        "bootstrap95": [
          -0.16334661354581673,
          -0.0796812749003984
        ],
        "e4_lower": 31,
        "equal": 219,
        "e4_higher": 1
      },
      "vegetarian_missing": {
        "mean_delta_e4_minus_v1": -0.00796812749003984,
        "bootstrap95": [
          -0.02390438247011952,
          0.00398406374501992
        ],
        "e4_lower": 3,
        "equal": 247,
        "e4_higher": 1
      },
      "ride_min": {
        "mean_delta_e4_minus_v1": -0.8247011952191236,
        "bootstrap95": [
          -3.1195219123505975,
          1.342629482071713
        ],
        "e4_lower": 93,
        "equal": 93,
        "e4_higher": 65
      },
      "stops": {
        "mean_delta_e4_minus_v1": -0.06374501992031872,
        "bootstrap95": [
          -0.13147410358565736,
          0.00398406374501992
        ],
        "e4_lower": 32,
        "equal": 204,
        "e4_higher": 15
      },
      "start_slack": {
        "mean_delta_e4_minus_v1": -3.458167330677291,
        "bootstrap95": [
          -5.54183266932271,
          -1.5697211155378485
        ],
        "e4_lower": 50,
        "equal": 176,
        "e4_higher": 25
      },
      "end_slack": {
        "mean_delta_e4_minus_v1": 9.884462151394422,
        "bootstrap95": [
          5.99203187250996,
          14.07569721115538
        ],
        "e4_lower": 47,
        "equal": 131,
        "e4_higher": 73
      }
    }
  },
  "heldout_outside_e4_calibration": {
    "n": 219,
    "solved_both": 212,
    "prepared_mismatch": [],
    "solver_pool_mismatch": 6,
    "v1_only_plan": [],
    "e4_only_plan": [],
    "dinner_regressions": [
      "gv2-000295"
    ],
    "dinner_gains": [
      "gv2-000400",
      "gv2-050388"
    ],
    "start_slack_increases_120min": [],
    "effects": {
      "repeat_cap": {
        "mean_delta_e4_minus_v1": -0.11320754716981132,
        "bootstrap95": [
          -0.16037735849056603,
          -0.07075471698113207
        ],
        "e4_lower": 22,
        "equal": 190,
        "e4_higher": 0
      },
      "time_window": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          0.0,
          0.0
        ],
        "e4_lower": 0,
        "equal": 212,
        "e4_higher": 0
      },
      "meal_missing": {
        "mean_delta_e4_minus_v1": -0.1179245283018868,
        "bootstrap95": [
          -0.1650943396226415,
          -0.07547169811320754
        ],
        "e4_lower": 26,
        "equal": 185,
        "e4_higher": 1
      },
      "vegetarian_missing": {
        "mean_delta_e4_minus_v1": -0.009433962264150943,
        "bootstrap95": [
          -0.02830188679245283,
          0.009433962264150943
        ],
        "e4_lower": 3,
        "equal": 208,
        "e4_higher": 1
      },
      "ride_min": {
        "mean_delta_e4_minus_v1": -1.6132075471698113,
        "bootstrap95": [
          -3.693396226415094,
          0.5235849056603774
        ],
        "e4_lower": 81,
        "equal": 83,
        "e4_higher": 48
      },
      "stops": {
        "mean_delta_e4_minus_v1": -0.07547169811320754,
        "bootstrap95": [
          -0.14622641509433962,
          0.0
        ],
        "e4_lower": 27,
        "equal": 175,
        "e4_higher": 10
      },
      "start_slack": {
        "mean_delta_e4_minus_v1": -3.05188679245283,
        "bootstrap95": [
          -4.89622641509434,
          -1.2735849056603774
        ],
        "e4_lower": 40,
        "equal": 153,
        "e4_higher": 19
      },
      "end_slack": {
        "mean_delta_e4_minus_v1": 8.547169811320755,
        "bootstrap95": [
          4.830188679245283,
          12.132075471698114
        ],
        "e4_lower": 37,
        "equal": 118,
        "e4_higher": 57
      }
    }
  },
  "e4_calibration_overlap": {
    "n": 40,
    "solved_both": 39,
    "prepared_mismatch": [],
    "solver_pool_mismatch": 1,
    "v1_only_plan": [],
    "e4_only_plan": [],
    "dinner_regressions": [],
    "dinner_gains": [],
    "start_slack_increases_120min": [],
    "effects": {
      "repeat_cap": {
        "mean_delta_e4_minus_v1": -0.02564102564102564,
        "bootstrap95": [
          -0.07692307692307693,
          0.0
        ],
        "e4_lower": 1,
        "equal": 38,
        "e4_higher": 0
      },
      "time_window": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          0.0,
          0.0
        ],
        "e4_lower": 0,
        "equal": 39,
        "e4_higher": 0
      },
      "meal_missing": {
        "mean_delta_e4_minus_v1": -0.1282051282051282,
        "bootstrap95": [
          -0.23076923076923078,
          -0.02564102564102564
        ],
        "e4_lower": 5,
        "equal": 34,
        "e4_higher": 0
      },
      "vegetarian_missing": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          0.0,
          0.0
        ],
        "e4_lower": 0,
        "equal": 39,
        "e4_higher": 0
      },
      "ride_min": {
        "mean_delta_e4_minus_v1": 3.4615384615384617,
        "bootstrap95": [
          -4.923076923076923,
          11.948717948717949
        ],
        "e4_lower": 12,
        "equal": 10,
        "e4_higher": 17
      },
      "stops": {
        "mean_delta_e4_minus_v1": 0.0,
        "bootstrap95": [
          -0.20512820512820512,
          0.20512820512820512
        ],
        "e4_lower": 5,
        "equal": 29,
        "e4_higher": 5
      },
      "start_slack": {
        "mean_delta_e4_minus_v1": -5.666666666666667,
        "bootstrap95": [
          -14.871794871794872,
          1.7435897435897436
        ],
        "e4_lower": 10,
        "equal": 23,
        "e4_higher": 6
      },
      "end_slack": {
        "mean_delta_e4_minus_v1": 17.153846153846153,
        "bootstrap95": [
          1.641025641025641,
          33.87179487179487
        ],
        "e4_lower": 10,
        "equal": 13,
        "e4_higher": 16
      }
    }
  }
}
```

Bootstrap 95% mang tính mô tả, chưa điều chỉnh multiple comparisons; delta là E4 trừ v1.

## Sonnet blind

```json
{
  "expected_pairs": 219,
  "unjudged": 219,
  "v1": 0,
  "e4": 0,
  "tie": 0,
  "disagree": 0,
  "judged": 0,
  "p": null,
  "single_actual_model_verified": false,
  "actual_models": {},
  "outside_e4_calibration": {
    "expected_pairs": 185,
    "unjudged": 185,
    "v1": 0,
    "e4": 0,
    "tie": 0,
    "disagree": 0,
    "judged": 0,
    "p": null,
    "single_actual_model_verified": false,
    "actual_models": {}
  }
}
```

## HTTP pilot: Uvicorn + PostgreSQL, fixed weather

| Arm | Mode | n | HTTP 200 | Gate pass | Schema = v1 | p50 / max s |
|---|---|---:|---:|---:|---|---|
| v1 | standard | 10 | 10 | 10 | True | 29.97/34.36 |
| v1 | diverse | 3 | 3 | 3 | True | 60.74/83.30 |
| e4 | standard | 10 | 10 | 10 | True | 35.66/80.72 |
| e4 | diverse | 3 | 3 | 3 | True | 114.99/192.49 |

API pilot error: None

Pilot 10 standard + 3 diverse mỗi arm, không phải phép đo SLA toàn bộ; thời tiết cố định để cô lập khác biệt objective. Không gồm latency lấy thời tiết live.

Gate trong bảng solver được tính lại trên prepared request, còn HTTP pilot dùng gate trả về bởi API. Nếu có must-visit bị runtime loại với cảnh báo, cần đọc request/warnings trước khi diễn giải gate strict là lỗi thời gian/địa điểm.

Raw: C:\Users\ADMIN\Documents\code\davel_distill_data\eval\objective_decision_shared_20261202

Judge: C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\judge_objective_shared_20261202

## Kết luận quyết định (hoàn tất đo ngày 03/12/2026)

**Giữ v1 làm mặc định; chưa promote E4 thay v1 trên toàn API.** Đây là quyết định triển khai hiện tại, không phải kết luận E4 kém hơn trên mọi mặt. Đã chạy thật 578 lượt solver và 26 request HTTP qua Uvicorn + PostgreSQL. Không đổi planner, trọng số, default, bundle hay dữ liệu teacher đang chạy trên Kaggle.

E4 cải thiện rõ các chỉ số balanced: trên 251 lịch held-out có lời giải ở cả hai bên, lỗi thiếu bữa theo cùng observer giảm **57 → 27**, lượt vượt repeat-cap **25 → 0** (23 lịch cải thiện, không lịch nào tăng repeat-cap). Nhóm 219 request ngoài 40 ID calibration cũng giữ lợi ích này: repeat **24 → 0**, thiếu bữa cải thiện ở 26 lịch và hồi quy ở một lịch. Gold giảm thiếu bữa **7 → 2**. Không có prepared-input hash mismatch trong 289 cặp, không có ca mất/thêm lời giải riêng ở một arm, và không có lịch sinh được nào trượt hard gate kiểm tra lại.

Tuy nhiên, chưa đủ căn cứ chốt E4 làm objective duy nhất cho toàn bộ sản phẩm:

- **Latency API:** standard p50 **29,97 → 35,66 s**, max **34,36 → 80,72 s**; diverse p50 **60,74 → 114,99 s**, max **83,30 → 192,49 s**. Pilot nhỏ, không phải SLA; đủ cho thấy không thể suy từ balanced p50 tốt hơn sang API mặc định nhanh hơn. Chưa cô lập được chi phí của từng profile, enumeration và re-solve bảo đảm khác biệt.
- **Đáp ứng yêu cầu:** q06/standard/savings mất thêm hoạt động `tắm biển` ở E4; cả hai cùng bỏ `hải sản`. Ngược lại q03/standard/balanced khôi phục được `bảo tàng` ở E4. Đây là so sánh `activity_match` theo cùng profile, không ghép vị trí trả về của diverse vì diverse có thể đổi thứ tự/profile. Nguyên nhân hồi quy q06 chưa được cô lập giữa candidate pool, đường tìm kiếm và relaxation ladder; không coi lời cảnh báo INFEASIBLE là bằng chứng bài toán nguyên gốc thật sự vô nghiệm khi v1 đã tìm được lịch giữ bãi biển.
- **Chấm mù chưa có kết quả:** đã render 219 cặp khác nhau, 37 chunk, hai pass đảo trái/phải và key riêng. Lần gọi Sonnet đầu trả `429 usage_limit_reached`, không có token inference hay actual model usage. Cả **219/219 cặp chưa chấm**, không có win-rate hay p-value hợp lệ. CLI báo quota tuần reset **04/12 lúc 19:00 (Asia/Ho_Chi_Minh)**. Không chuyển model/API trả phí, không tự tạo nhãn, không dùng nhãn lịch sử thay cho phép đo mới.

## Các hồi quy cần giữ khi đánh giá E4

| Ca | v1 → E4 | Diễn giải từ lịch thực tế |
|---|---|---|
| q25 (gold) | ride 62 → 105 phút, cap pace=90 | E4 thêm bãi biển; sau nhà hàng Thanh Mai ở khu Hải Vân lại về Bảo tàng Đà Nẵng rồi đi Hải Vân Quan. Cả hai đạt hard gate. |
| gv2-000295 | ride 49 → 128 phút, dinner có → không | E4 chọn Hải Vân/Suối Lương trước Cẩm Nê rồi bỏ bữa tối. Đây là ca duy nhất tăng `meal_missing`; dinner được khôi phục ở gv2-000400 và gv2-050388. |
| gv2-000426 | ride 24 → 99 phút | Vượt cap 90; discretionary ride excess cũng tăng 0 → 9 phút. |
| gv2-050595 | mới vượt ride-cap | Nằm trong danh sách hồi quy tổng ride, dù penalty native có thể miễn các chặng liên quan must-visit. |
| gv2-050619 | ride 34 → 70 phút, cap pace=60 | E4 đi Hội An để có bữa chay rồi qua Ngũ Hành Sơn/Cẩm Nê. Có đánh đổi coverage chay với thời gian di chuyển. |
| gv2-050618 | ride 12 → 61 phút, cap pace=60 | E4 ghé Hội An và nhà hàng chay, vượt cap một phút; vẫn cần ghi là vượt vì định nghĩa dùng dấu `>` nghiêm ngặt. |

Held-out có 5 ca mới vượt ride-cap ở E4 (gv2-000295, gv2-000426, gv2-050595, gv2-050619, gv2-050618), 2 ca được khôi phục (gv2-050008, gv2-050125), nên tổng tăng **17 → 20**. Gold tăng **0 → 1** ở q25. Đừng diễn giải native penalty bằng 0 là không có vấn đề: `objective.features` miễn chặng có đầu/cuối thuộc must-visit khi tính discretionary cap. Tổng discretionary excess held-out vẫn giảm **42 → 15 phút**, long-leg excess giảm **160 → 27 phút**, nhưng đó là chỉ số khác tổng ride-cap.

## Lỗi tích hợp chung phát hiện trong pilot

Cả hai arm có **39/39 plan `passed=true`** trong 13 request của mình; trong đó **19/39 plan mỗi arm lại có `scores.gate=false`, `scores.excluded=true`**. Các response/raw vẫn giữ nguyên.

Nguyên nhân xác định bằng code: `BE/app/services/profiles.py:333` (`score_plan`) yêu cầu *mọi* giá trị trong `constraint_status` bằng 1, trong khi validator/response phân biệt lỗi cứng với `soft_violations`. Vì thế một plan qua hard gate nhưng có CATEGORY_CAP/NO_CONSECUTIVE/F1 mềm bị zero profit/utility. Đây là lỗi chung của cả hai objective, không phải 19 lỗi hard gate mới do E4. Cần thống nhất semantics này và thêm regression test trước khi coi điểm API là tiêu chí phát hành hay bật các model học được. Task đo này không sửa runtime để tránh thay đổi nguồn khi Kaggle đang sinh dữ liệu.

## Giới hạn của thước đo và hướng tiếp theo

- Bảng coverage chay đầu báo cáo nghĩa là **có ít nhất một restaurant có tag chay, bắt đầu trong khung bữa chính**; chưa yêu cầu thời lượng 60 phút và chưa kiểm chứng thực đơn thật. Kiểm tra độ nhạy hậu nghiệm với thêm điều kiện duration ≥60 phút, dùng đúng POI loader chuẩn hóa như evaluator: **v1 9/27, E4 17/27**. Đây là phân tích bổ sung sau khi có kết quả, không phải endpoint định trước. `vegetarian_missing` của observer còn phụ thuộc availability trong các stub đã chọn; dùng coverage tag để đọc kết quả, không coi nó là kiểm định đầy đủ mọi lựa chọn chay trong pool.
- Có 7 request held-out khác actual solver pool (6 ngoài calibration), dù prepared hashes giống nhau. Đây là so sánh **gói E4 hiện hành** gồm reservation ứng viên, không phải thí nghiệm chỉ đổi hệ số.
- Balanced là profile được kiểm tra trên toàn 289 request. Savings/experience và diverse mới có pilot; chưa có kiểm định toàn tập cho chúng hay lịch nhiều ngày, thời tiết live, preference người dùng thật.
- Giữ nguyên teacher E4 đang sinh: dữ liệu này có provenance E4, không đổi nhãn thành v1 và không xóa/sinh lại chỉ vì đang giữ v1 làm default. Chưa bật filter/pointer được distill từ E4 trên runtime v1 khi chưa kiểm tra tương thích. Quyết định objective thống nhất cho phát hành/train chính thức cần xử lý các điểm trên; chưa tuyên bố đã chốt E4 cho toàn sản phẩm.

Thứ tự tiếp theo: sửa lỗi semantics score/hard gate bằng unit test; đo tách profile/relaxation và enumeration cho q06 cùng các ca API chậm (giữ tối đa hai solver process, output mới); chấm bộ blind đã có khi quota trở lại; sau đó cập nhật quyết định promote. Không cần chạy lại cả 578 lượt chỉ để chấm mù.

Lệnh chấm tiếp (khi quota đã reset, script giữ attempt cũ):

```powershell
python reports/objective_v1/scripts/judge_objective_decision.py --judge-dir C:/Users/ADMIN/Documents/code/davel_distill_data/objective_learning/judge_objective_shared_20261202
python reports/objective_v1/scripts/analyze_objective_decision.py --run C:/Users/ADMIN/Documents/code/davel_distill_data/eval/objective_decision_shared_20261202 --judge C:/Users/ADMIN/Documents/code/davel_distill_data/objective_learning/judge_objective_shared_20261202 --report reports/objective_v1/E4_V1_SHARED_DECISION_JUDGED_20261204.md
```

Report sau chấm dùng tên mới và cần giữ kèm phần audit/giới hạn ở trên. Không ghi đè raw, report hiện tại hoặc labels.

Validation của harness: 3 unit test pass (tổng ride độc lập penalty native, không loại no-plan khỏi mẫu, blind swap + heading chính xác); các helper compile. Không chạy lại toàn bộ runtime tests vì không sửa runtime. Manifest, input, weights và source hash đã freeze trong thư mục run; kết thúc paired run kiểm tra source/weights không đổi.

Audit dẫn xuất sau chạy: `post_run_audit.json` trong thư mục raw, gồm hash của hai JSONL/HTTP calls, số plan lệch score gate, tổng penalty observer và ID của kiểm tra chay ≥60 phút. Source fingerprint được kiểm tra lại khi tạo audit và vẫn khớp manifest.
