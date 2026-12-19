# MVP 3 Design Board → Flutter UI Parity Checklist (`specs/030-ui-mvp3-flutter/parity.md`)

Source of truth: `FE_preview/board-mvp3.html` (`FE_preview/board.css`, `FE_preview/mvp3/ui.css`, `FE_preview/mvp3/board.js`, `FE_preview/mvp3/map.css`, `FE_preview/mvp3/symbols.js`).
Token system: `FE/lib/theme/mvp3_tokens.dart` + `FE/lib/theme/app_theme.dart` + `FE/lib/theme/theme_controller.dart` (Tone A = Light / Cát sáng, Tone B = Dark / Xanh vịnh).
Component kit: `FE/lib/shared/widgets/mvp3_components.dart` + `FE/lib/shared/widgets/surface_card.dart`.

## Summary
- **Total artboards:** 33 (each evaluated across Phone 390×844 & Desktop 1440×900, Light + Dark)
- **Done:** 18
- **Partial:** 15 (inheriting MVP 3 token/theme layer, responsive desktop 3-column shell, and shared widgets; specific per-screen visual polish items noted below)
- **Blocked:** 0

## Artboard Mapping (01–33)

| # | Feature | Artboard (MVP 3) | Flutter Screen / Widget | Status | Notes / Diffs |
|---:|---|---|---|---|---|
| 01 | F1 · Bản đồ | Bản đồ 3D | `FE/lib/features/map/presentation/map_screen.dart` + `planned_route_map.dart` + `main_shell.dart` | **done** | Floating Forest Tactile 5-item phone dock + raised center FAB, Forest Tactile HUD & trip header, desktop 3-column layout with schedule side pane, Light + Dark. |
| 02 | F2 · Lịch trình | Lịch trình | `FE/lib/features/itinerary/presentation/itinerary_screen.dart` + `main_shell.dart` | **partial** | Uses MVP 3 theme/tokens, desktop 3-column shell & `Mvp3StopRow` in desktop side pane; in-screen itinerary stop list still uses legacy card chrome on phone. |
| 03 | F3 · Lập lịch AI | Lập lịch AI | `FE/lib/features/itinerary/presentation/itinerary_screen.dart` (`PlanningScreen`) | **partial** | Reachable from center FAB (`quick-plan-tab`) & trip detail, uses MVP 3 tokens/pill buttons/chips; 3-bar step indicator header not yet split from existing planning form. |
| 04 | F4 · Chi tiêu | Chi tiêu | `FE/lib/features/expenses/presentation/expenses_screen.dart` | **done** | Exact `Mvp3BudgetCard` (`soft` fill, `34px` tabular hero, `7px` progress bar), `Theo danh mục` `.c0..c3` breakdown, Light + Dark, desktop budget context pane. |
| 05 | F5 · Nhóm | Du lịch nhóm | `FE/lib/features/groups/presentation/group_trips_screen.dart` | **partial** | Inherits MVP 3 tokens, `SurfaceCard`, `HeroBannerCard`, pill buttons & Light/Dark theme; `Mvp3VoteOptionTile` available in component kit for poll styling. |
| 06 | F6 · Hồ sơ | Hồ sơ | `FE/lib/features/auth/presentation/account_screen.dart` | **done** | Exact centered `85px` soft circular avatar, name/email, Light/Dark (`Cát sáng` / `Xanh vịnh`) switch row, `Mvp3ListRow` settings, sign-out pill CTA. |
| 07 | F1 · Bản đồ | Tìm đường | `FE/lib/features/map/presentation/map_screen.dart` | **partial** | Real route preview (`road_route` / `matrix_estimate` / `interpolated`) and GPS controls with Forest Tactile pills; dedicated A→B search input bar is deferred to map search feature. |
| 08 | F2 · Lịch trình | Chuyến đi của tôi | `FE/lib/features/itinerary/presentation/trips_screen.dart` | **done** | Exact `Mvp3TripCoverCard` hero cover, `Davel Trace` brand header with theme toggle, saved trips list, `Tạo chuyến đi` pill CTA, Light + Dark. |
| 09 | F3 · Lập lịch AI | So sánh lịch | `FE/lib/features/itinerary/presentation/itinerary_screen.dart` (`PlanningScreen`) | **done** | Real plan alternatives comparison (`Tiết kiệm`, `Cân bằng`, `Trải nghiệm`) with MVP 3 tokens and map preview flow preserved. |
| 10 | F4 · Chi tiêu | Thêm khoản chi | `FE/lib/features/expenses/presentation/expenses_screen.dart` (`ExpenseEditor`) | **done** | Bottom sheet with MVP 3 `ground`-filled inputs, category picker, and `Lưu khoản chi` pill CTA (`radius: 32`). |
| 11 | F5 · Nhóm | Thành viên | `FE/lib/features/groups/presentation/group_people_screen.dart` | **partial** | Inherits MVP 3 tokens, circular `AvatarInitials` (`.t0..t3`), invite link & guest member flows; list chrome uses `SurfaceCard`. |
| 12 | F6 · Hồ sơ | Đăng nhập | `FE/lib/features/auth/presentation/sign_in_screen.dart` | **done** | Exact `FieldCover` (`Mvp3TripCoverCard`), `ground` inputs, pill `Đăng nhập` CTA, Google & demo entry, responsive `440px` centered card on `t.ground`. |
| 13 | F1 · Bản đồ | Chi tiết địa điểm | `FE/lib/features/map/presentation/planned_route_map.dart` | **partial** | Real POI details sheet with coordinates and timing; uses MVP 3 bottom sheet radius (`32px`) and tokens. |
| 14 | F2 · Lịch trình | Tạo chuyến đi | `FE/lib/features/itinerary/presentation/itinerary_screen.dart` (`TripEditor`) | **done** | Preserves all date/time/transport/hotel/preference fields and validation with MVP 3 tokens, inputs, and sticky pill CTA. |
| 15 | F3 · Lập lịch AI | Kiểm tra yêu cầu | `FE/lib/features/itinerary/presentation/planning_request_review.dart` | **done** | Preserves AI proposal review, place resolution, and validation with MVP 3 tokens and pill CTA. |
| 16 | F4 · Chi tiêu | Quỹ chung | `FE/lib/features/groups/presentation/group_expenses_screen.dart` + `group_fund.dart` | **partial** | Inherits MVP 3 tokens, `SurfaceCard`, and pill CTAs; shares group expense ledger logic without alteration. |
| 17 | F5 · Nhóm | Trò chuyện | `FE/lib/features/groups/presentation/group_chat_screen.dart` | **partial** | Inherits MVP 3 tokens, `ground`/`soft` bubble contrast, and input styling. |
| 18 | F6 · Hồ sơ | Cài đặt tài khoản | `FE/lib/features/auth/presentation/security_screen.dart` | **done** | Preserves security, session devices, and sign-out flows with MVP 3 tokens and grouped rows. |
| 19 | F1 · Bản đồ | Xem trước tuyến | `FE/lib/features/map/presentation/map_screen.dart` (`isDraft: true`) | **done** | Honest interpolated/road route preview notice (`Đường nối minh họa` / `Tuyến đường`) with Forest Tactile HUD. |
| 20 | F2 · Lịch trình | Sửa điểm dừng | `FE/lib/features/itinerary/presentation/itinerary_screen.dart` (`ActivityEditor`) | **done** | Preserves stop edit, time/day update, progress toggle, and remove action with MVP 3 inputs and pill CTA. |
| 21 | F3 · Lập lịch AI | Lập lại lịch | `FE/lib/features/itinerary/presentation/personal_replan_editor.dart` | **done** | Preserves locked stops, resume time, and remaining budget with MVP 3 tokens and pill CTA. |
| 22 | F4 · Chi tiêu | Đối soát | `FE/lib/features/groups/presentation/group_expenses_screen.dart` | **partial** | Inherits MVP 3 tokens and settlement list styling; full settlement logic preserved. |
| 23 | F5 · Nhóm | Chốt lịch nhóm | `FE/lib/features/groups/presentation/group_plans_screen.dart` | **partial** | Inherits MVP 3 tokens, plan voting, and leader finalize flow. |
| 24 | F6 · Hồ sơ | Tạo tài khoản | `FE/lib/features/auth/presentation/register_screen.dart` | **done** | Inherits MVP 3 `ground` inputs, pill CTA, and responsive card layout. |
| 25 | F6 · Hồ sơ | Khôi phục mật khẩu | `FE/lib/features/auth/presentation/recovery_screen.dart` | **done** | Inherits MVP 3 `ground` inputs, verification code field, and pill CTA. |
| 26 | F1 · Bản đồ | Chọn điểm trên bản đồ | `FE/lib/features/itinerary/presentation/hotel_picker.dart` | **partial** | Real POI/hotel search picker with MVP 3 tokens; interactive map pin drop deferred to map picker story. |
| 27 | F2 · Lịch trình | Lịch đã xác nhận | `FE/lib/features/itinerary/presentation/itinerary_screen.dart` | **partial** | Confirmed itinerary view with MVP 3 theme, cover, and desktop side pane. |
| 28 | F3 · Lập lịch AI | Đang lập lịch | `FE/lib/features/itinerary/presentation/itinerary_screen.dart` + `Mvp3StateNotice` | **partial** | Live loading indicator and cancelable planning state; 3-step progress copy is compact. |
| 29 | F4 · Chi tiêu | Sửa khoản chi | `FE/lib/features/expenses/presentation/expenses_screen.dart` (`ExpenseEditor`) | **done** | Edit & delete flow with MVP 3 confirmation dialog and pill CTA. |
| 30 | F5 · Nhóm | Đề xuất của nhóm | `FE/lib/features/groups/presentation/group_suggestions_screen.dart` | **partial** | Inherits MVP 3 tokens, suggestion voting, and import flow. |
| 31 | F6 · Hồ sơ | Chỉnh sửa hồ sơ | `FE/lib/features/profile/presentation/profile_screen.dart` | **done** | Travel preferences (activities, food, pace, fitness) with MVP 3 chips and pill CTA. |
| 32 | F6 · Hồ sơ | Xác minh email | `FE/lib/features/auth/presentation/verify_screen.dart` | **done** | Verification code entry and resend action with MVP 3 tokens and pill CTA. |
| 33 | F6 · Hồ sơ | Tiếp tục với Google | `FE/lib/features/auth/presentation/google_continue_button.dart` | **done** | Preserves Google OAuth popup flow with MVP 3 outline pill button. |

## Screenshot Comparison & Mismatches (`E:\davel_ui_mvp3\screens\`)
- Captured headless Chrome pairs at `390×844` and `1440×900` (Light + Dark) for both the MVP 3 board (`http://127.0.0.1:5517/FE_preview/board-mvp3.html`) and Flutter web build (`http://127.0.0.1:5600/`):
  - `board_screens_390x844_{light,dark}.png`, `board_screens_1440x900_{light,dark}.png`
  - `flutter_390x844_{light,dark}.png`, `flutter_1440x900_{light,dark}.png`
- **Visual audit findings & fixes:**
  - Fixed: `SignInScreen` demo-entry card (`Xem thử chuyến đi mẫu`) previously used hardcoded light `AppColors.surfaceLow` in Dark mode; switched to `t.paper` / `t.soft` / `t.accent`.
  - Known remaining visual diffs (listed as `partial` above):
    1. In-screen phone `ItineraryScreen` stop rows and `Group*` subscreens inherit the MVP 3 theme/palette/buttons but retain their existing card layout until individual subscreen refactors.
    2. `SignInScreen` desktop view centers the 440px form card on `t.ground` rather than splitting into a 2-column form + preview side pane.
    3. Map search A→B bar and map pin-drop picker remain deferred to dedicated map feature stories (no fabricated GPS/POI data).
