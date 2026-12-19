# E4 vs v1 — Sonnet blind judge, frozen 07/12/2026

Nguồn: `DATA/eval/STEP2_JUDGE_20261207.md`, `STEP2_FROZEN_20261207.md`, labels/keys cuối trong `DATA/eval/step2_frozen_20261206/judge/`.
`DATA = C:/Users/ADMIN/Documents/code/davel_distill_data`. Frozen solve commit `dfa38c1715f6c250e5cb041e11d5a59221c56a6b`, source fingerprint `a7c34cdad89015f1dd1425b35992e906ad1cbe54cf1631ff4f99991a72c7b3c0`.
Judge parser fix `81f6b5f` (merged qua PR60); actual model trong provenance: `claude-sonnet-5-5`. Chỉ đọc existing labels, không gọi judge hoặc sửa output.
Labels+keys aggregate SHA256 (sorted basename + raw bytes): `dc886dd6b4863bff5a0b165de777048b62dc7840a62712a4513a54ab91d63a34`. Calibration source: `calibration_ids.json`, seed20261130, 32 loss IDs + 8 random IDs.

| Nhóm có blind sheets | n | E4 thắng | v1 thắng | tie đồng thuận | disagree | Disagree % | Exact sign-test p |
|---|---:|---:|---:|---:|---:|---:|---:|
| all | 220 | 94 | 46 | 30 | 50 | 22.73% | 6.1060321e-05 |
| inside40 | 34 | 12 | 11 | 5 | 6 | 17.65% | 1 |
| outside40 | 186 | 82 | 35 | 25 | 44 | 23.66% | 1.6504133e-05 |
| heldout_outside40 | 161 | 71 | 32 | 21 | 37 | 22.98% | 0.00015323388 |

Hai pass đổi Left/Right, keys tách riêng. Chỉ hai pass chọn cùng một arm mới tính thắng; cả hai tie mới tính tie. **Mọi khác biệt giữa hai pass, kể cả tie vs một arm, đều là disagreement**. Có 39 ca tie-vs-arm và 11 ca hai arm đối nghịch: tổng50/220. Không dùng helper cũ gộp tie-vs-arm vào tie để đổi mẫu số hoặc báo disagreement thấp hơn.

Sign test hai phía trên các non-tie đồng thuận: n=140, E4=94, v1=46, p=0.0000610603 (làm tròn4chữ số=0.0001). Không đưa tie/disagree vào mẫu sign test.

34/40 calibration IDs có sheet khác lịch trong bộ220; 6 ID còn lại không có labeled pair trong bộ này. Outside40 gồm186pair, trong đó161held-out và25gold. Các cohort đây là **labeled differing pairs**, không phải toàn259held-out+30gold. Không gọi outside40 là pristine unseen đối với mọi vòng thử objective trước đây.

Kết quả blind ủng hộ E4 về sở thích judge, mạnh hơn ở outside40; inside40 12/11 không phân biệt. Đây không thay thế coverage/hard-gate/latency. Frozen full eval289/289 mỗiarm có280plan qua gate và9no-plan cùngID. Held-out request_complete v1 205/259 vs E4 203/259; gv2-000113 vàgv2-000296 mất coverage, đều ngoài40calibration. Các ca này vẫn được judge chọn v1.

Frozen latency có11E4rows giao ModernStandby (gv2-000419=863.70s); sensitivity bỏ đối xứng là posthoc, không chứng nhận API SLA. J native v1/E4 là hai thang khác nhau; chỉ dùng cross-scoring trong báo cáo frozen để so utility trong cùng thang.

Quyết định sau judge: user chọn teacher E4; runtime mặc địnhv1, E4 opt-in, filter/pointer OFF. Báo cáo frozen viết trước judge có khuyến nghị teacher v1 tạm thời; không coi đó là quyết định mới nhất. Evidence này có trước các fixes trong PR hiện tại; chưa rerun toàn suite để quy kết tác động của fixes.
