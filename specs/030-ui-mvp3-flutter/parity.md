# Round 2 Mixed Design Board (MVP 2 Map + MVP 3 Rest, Unified Forest Tactile Material) → Flutter Parity (`specs/030-ui-mvp3-flutter/parity.md`)

> See [Round 3 updates](remaining-screens.md) for the subsequent non-map implementation and demo access. The table below records the earlier audit.

- **Tag rollback point:** `ui-round1` at `5d5d31c` (local tag, not pushed).
- **Source of truth:**
  - **MVP 2 (`FE_preview/board-mvp2.html|css|js`):** All F1 Map/Route screens + Forest Tactile material (`1.5px` dark borders, `0 2px 0` hard tactile shadow, pill controls, raised center FAB, monospace tabular numerals).
  - **MVP 3 (`FE_preview/board-mvp3.html` + `mvp3/`):** All non-map layouts & content (trips, itinerary timeline, AI planning, spending, groups, account/auth).
- **Token layers:** `FE/lib/theme/mvp2_map_tokens.dart` (`Mvp2MapTokens`) + `FE/lib/theme/mvp3_tokens.dart` (`Mvp3Tokens`) + `FE/lib/theme/app_theme.dart` (Light + Dark).
- **1:1 Screenshot pairs (`390×844` via HTTP iframe + `1440×900`, Light + Dark):** `E:\davel_ui_mvp3\round2\` (48 PNGs captured and visually audited).

## Summary
- **Total artboards:** 33
- **Done:** 20 (including all F1 map/route core views, trips, spending, account, 2-column desktop sign-in, editors & auth flows)
- **Partial:** 13 (inherit unified Forest Tactile + MVP 3 theme, borders, pill buttons, desktop 3-column shell & Light/Dark; remaining screen-specific layout diffs noted below)
- **Blocked:** 0

## Artboard Mapping (01–33)

| # | Source | Feature | Artboard | Flutter File | Status | Round-2 Screenshots (`E:\davel_ui_mvp3\round2\`) | Notes / Visual Diffs |
|---:|---|---|---|---|---|---|---|
| 01 | **MVP2** | F1 · Bản đồ | Bản đồ 3D & Lộ trình | `map_screen.dart` + `main_shell.dart` | **done** | `01_map_{390x844,1440x900}_{light,dark}_{board,flutter}.png` | Exact MVP2 tactile search + GPS pill, colored dot chips, right pill stack (`info/3D`, `refresh/locate`), `Mô phỏng tuyến` HUD pill, day summary card, floating 5-item dock, desktop split view with day tabs & numbered stops. |
| 02 | **MVP3** | F2 · Lịch trình | Lịch trình | `itinerary_screen.dart` + `main_shell.dart` | **partial** | `02_itinerary_{390x844,1440x900}_{light,dark}_{board,flutter}.png` | Desktop side pane uses exact `Mvp3TripCoverCard` + `Mvp3StopRow` numbered timeline with mono times; phone in-screen itinerary stop cards retain existing structure with Forest Tactile borders. |
| 03 | **MVP3** | F3 · Lập lịch AI | Lập lịch AI | `itinerary_screen.dart` (`PlanningScreen`) | **partial** | *(demo modal via center FAB)* | Unified Forest Tactile inputs, pill buttons & chips; 3-bar step indicator header not yet split out. |
| 04 | **MVP3** | F4 · Chi tiêu | Chi tiêu | `expenses_screen.dart` | **done** | `04_spending_{390x844,1440x900}_{light,dark}_{board,flutter}.png` | Exact tactile `Mvp3BudgetCard` (`1.5px` border + shadow, mono hero spent), `Theo danh mục` `.c0..c3` breakdown, tactile pill `Thêm khoản chi` CTA, raised center FAB. Fixed duplicate `₫ đ` unit spotted in screenshot audit. |
| 05 | **MVP3** | F5 · Nhóm | Du lịch nhóm | `group_trips_screen.dart` | **partial** | *(auth-gated in live mode)* | Unified Forest Tactile cards, pill buttons, Light/Dark; `Mvp3VoteOptionTile` ready in component kit. |
| 06 | **MVP3** | F6 · Hồ sơ | Hồ sơ | `account_screen.dart` | **done** | `06_account_{390x844,1440x900}_{light,dark}_{board,flutter}.png` | Centered `85px` avatar, `Cát sáng / Xanh vịnh` theme switch row, tactile list rows & pill CTA. |
| 07 | **MVP2** | F1 · Bản đồ | Tìm đường | `map_screen.dart` | **partial** | `01_map_*` | Tactile route status pill & playback HUD; dedicated A→B search inputs deferred to map search story. |
| 08 | **MVP3** | F2 · Lịch trình | Chuyến đi của tôi | `trips_screen.dart` | **done** | `08_trips_{390x844,1440x900}_{light,dark}_{board,flutter}.png` | Tactile `Mvp3TripCoverCard`, brand header + theme toggle, 3-column desktop with live stop timeline, tactile `Tạo chuyến đi` CTA. |
| 09 | **MVP3** | F3 · Lập lịch AI | So sánh lịch | `itinerary_screen.dart` (`PlanningScreen`) | **done** | *(reachable via Planning)* | Real plan alternatives with Forest Tactile cards & map preview flow. |
| 10 | **MVP3** | F4 · Chi tiêu | Thêm khoản chi | `expenses_screen.dart` (`ExpenseEditor`) | **done** | *(sheet from 04_spending)* | Forest Tactile inputs, category picker, pill CTA. |
| 11 | **MVP3** | F5 · Nhóm | Thành viên | `group_people_screen.dart` | **partial** | *(auth-gated)* | Unified Forest Tactile cards & circular tone avatars. |
| 12 | **MVP3** | F6 · Hồ sơ | Đăng nhập | `sign_in_screen.dart` | **done** | `12_signin_{390x844,1440x900}_{light,dark}_{board,flutter}.png` | Exact 2-column desktop layout (440px form + Da Nang timeline preview) & single-column phone, Forest Tactile borders & Light/Dark parity verified. |
| 13 | **MVP2** | F1 · Bản đồ | Chi tiết địa điểm | `planned_route_map.dart` | **partial** | `01_map_*` | Real POI details sheet with coordinates and timing; Forest Tactile sheet styling. |
| 14 | **MVP3** | F2 · Lịch trình | Tạo chuyến đi | `itinerary_screen.dart` (`TripEditor`) | **done** | *(route from 08_trips)* | Unified Forest Tactile inputs, validation & sticky pill CTA. |
| 15 | **MVP3** | F3 · Lập lịch AI | Kiểm tra yêu cầu | `planning_request_review.dart` | **done** | *(route from Planning)* | Unified Forest Tactile form & pill CTA. |
| 16 | **MVP3** | F4 · Chi tiêu | Quỹ chung | `group_expenses_screen.dart` + `group_fund.dart` | **partial** | *(auth-gated)* | Unified Forest Tactile cards & pill CTAs. |
| 17 | **MVP3** | F5 · Nhóm | Trò chuyện | `group_chat_screen.dart` | **partial** | *(auth-gated)* | Unified Forest Tactile surfaces & input styling. |
| 18 | **MVP3** | F6 · Hồ sơ | Cài đặt tài khoản | `security_screen.dart` | **done** | *(route from 06_account)* | Unified Forest Tactile grouped settings & sign-out flow. |
| 19 | **MVP2** | F1 · Bản đồ | Xem trước tuyến | `map_screen.dart` (`isDraft: true`) | **done** | `01_map_*` | Honest `Đường nối minh họa` / `Tuyến đường` pill & MVP2 HUD. |
| 20 | **MVP3** | F2 · Lịch trình | Sửa điểm dừng | `itinerary_screen.dart` (`ActivityEditor`) | **done** | *(sheet from 02_itinerary)* | Unified Forest Tactile inputs & pill CTA. |
| 21 | **MVP3** | F3 · Lập lịch AI | Lập lại lịch | `personal_replan_editor.dart` | **done** | *(route from 02_itinerary)* | Unified Forest Tactile editor & pill CTA. |
| 22 | **MVP3** | F4 · Chi tiêu | Đối soát | `group_expenses_screen.dart` | **partial** | *(auth-gated)* | Unified Forest Tactile cards & settlement rows. |
| 23 | **MVP3** | F5 · Nhóm | Chốt lịch nhóm | `group_plans_screen.dart` | **partial** | *(auth-gated)* | Unified Forest Tactile cards & vote flow. |
| 24 | **MVP3** | F6 · Hồ sơ | Tạo tài khoản | `register_screen.dart` | **done** | *(route from 12_signin)* | Unified Forest Tactile inputs & pill CTA. |
| 25 | **MVP3** | F6 · Hồ sơ | Khôi phục mật khẩu | `recovery_screen.dart` | **done** | *(route from 12_signin)* | Unified Forest Tactile inputs & pill CTA. |
| 26 | **MVP2** | F1 · Bản đồ | Chọn điểm trên bản đồ | `hotel_picker.dart` | **partial** | *(route from TripEditor)* | Real POI/hotel search picker; interactive map pin drop deferred. |
| 27 | **MVP3** | F2 · Lịch trình | Lịch đã xác nhận | `itinerary_screen.dart` | **partial** | `02_itinerary_*` | Confirmed itinerary with Forest Tactile cards & desktop timeline pane. |
| 28 | **MVP3** | F3 · Lập lịch AI | Đang lập lịch | `itinerary_screen.dart` + `Mvp3StateNotice` | **partial** | *(live state)* | Loading state with cancelable action; 3-step copy compact. |
| 29 | **MVP3** | F4 · Chi tiêu | Sửa khoản chi | `expenses_screen.dart` (`ExpenseEditor`) | **done** | *(sheet from 04_spending)* | Unified Forest Tactile edit/delete flow. |
| 30 | **MVP3** | F5 · Nhóm | Đề xuất của nhóm | `group_suggestions_screen.dart` | **partial** | *(auth-gated)* | Unified Forest Tactile suggestion cards & voting. |
| 31 | **MVP3** | F6 · Hồ sơ | Chỉnh sửa hồ sơ | `profile_screen.dart` | **done** | *(route from 06_account)* | Unified Forest Tactile chips, sliders & pill CTA. |
| 32 | **MVP3** | F6 · Hồ sơ | Xác minh email | `verify_screen.dart` | **done** | *(route from Register)* | Unified Forest Tactile inputs & pill CTA. |
| 33 | **MVP3** | F6 · Hồ sơ | Tiếp tục với Google | `google_continue_button.dart` | **done** | `12_signin_*` | Unified Forest Tactile outline pill button. |

## Round-2 Verification Notes
- Port `5600` switched from `python -m http.server` to repo `server.py --port 5600` inside `FE/build/web` for HTTP `206 Partial Content` byte-range support (PMTiles).
- Visual audit of `04_spending_390x844_light_flutter.png` caught duplicate currency symbol `0 ₫ đ` in `Mvp3BudgetCard` → fixed immediately in `expenses_screen.dart`.
- Remaining `partial` items are documented above for optional Round-3 deep-layout passes on individual subscreens (`ItineraryScreen` phone cards, `PlanningScreen` 3-bar stepper, auth-gated `Group*` screens).
