# Group gallery and visual consistency
Visitors browse group banners before opening a vote. Groups retain separate activity and covers. Leaders can change their shared cover. Samples stay local. All eight interests use photography.
## Implementation and checks
Use the existing group list and authenticated group permissions. Store a small JPEG separately from frequently polled detail. Use a stable palette fallback. Check isolation, upload and reset, authorization, list navigation, narrow layouts, form values, row insets and continuous vote outlines. Keep map and travel carousel intact.

## Release and verification
Apply Alembic revision `026_004` before deploying the new server. The nullable fields leave existing groups on a stable fallback color. Only active members may read the uploaded image. Leaders of writable groups can replace it, select a built-in preset, or reset to the default. Browser uploads are center-cropped to 960 × 480 and compressed locally. Other Flutter targets have presets. The demo keeps each group's edits in memory until the page reloads.

Open `/?demo=1&tab=group`, select the first banner, use the camera button and return to the gallery. Verify the second banner stays unchanged. Try a preset there. Reopen the first trip and verify its vote and expenses. Use `/?demo=1&onboarding=1` to check all eight categories.
