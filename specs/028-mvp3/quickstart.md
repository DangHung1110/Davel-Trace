# Davel Trace MVP 3

Run `python server.py --port 5517` from the repository root. Open the following paths on http://127.0.0.1:5517.

- `/FE_preview/board-mvp3.html` for the canvas. Open a frame to review it, use arrows to browse and Esc to close. Notes and votes last for the preview session only. The prototype makes no account or trip writes.
- `/FE_preview/board-mvp3.html?filter=5&device=mobile` for welcome, login, registration, email verification, recovery, password reset and Google consent. Open the welcome frame and select Đăng nhập. Use dummy credentials only. The preview advances to trips without sending data. Flutter uses the existing auth controller.
- `/FE_preview/board-mvp3.html?view=components` for the seven samples and five states.
- `/FE_preview/mvp3/map.html?tone=a` or `?tone=b` to compare palettes. MapLibre, PMTiles JS, glyphs and fonts use the network. Map tiles and the POI catalog come from this checkout. The first map artboards use lazy interactive frames. Secondary thumbnails a.jpg and b.jpg use the same URL with &capture at 390×670, DPR 2. Refresh them after changing map data or styling. The bridge cover is a generated illustration.

## Map verification

Use Chợ Hàn, Nhà thờ Chính tòa, Bảo tàng Chăm, Cầu Rồng and Biển Mỹ Khê in order. The first five IDs in map.js are the exact keys in BE/data/snapshots/danang-v2/pois.json. Pass [lon,lat] to MapLibre, display latitude first in the sheet. Inspect a point on OpenStreetMap by clicking its coordinates. These are catalog points and may differ from entrances. Missing heights use 8 m. Playback only advances camera focus.

In Chrome at 390×844 compare the selected marker's bottom center to map.project([poi.lon,poi.lat]) in map-local CSS pixels. Check both tones, zoom 16.3–17.3, pitch 49° and 60°, bearings −18° and 31°. All five tested within 0.01 px against the snapshot. Also check overview pin separation, search for "cho con", return to the itinerary, start and pause playback.

## Board verification

The canvas includes 37 phone and 37 desktop screens, including both first-profile steps. Check widths 320, 390, 768, 1024, 1440, both themes and each feature. From the planner open the request review, use the timeline navigation and group avatars to open voting. Move the vote to the night market and verify 2/2/0. Compare previous boards at /FE_preview/board.html and /FE_preview/board-mvp2.html.

## Forest lighting and controls

The board pairs Cát sáng with Light and Xanh vịnh with Dark. Open F1 or the standalone `/FE_preview/mvp3/map.html` view. Choose Sáng, Trưa, Chiều or Tối. The rain button beside search works in all scenes. Shared URLs support `tone=a|noon|dusk|b` and `rain=1`. These scenes simulate weather and lighting. Amber pools follow the major road layer and do not represent surveyed streetlight positions.

Itinerary markers have numbered category symbols anchored at the catalog coordinates. Zooming out reduces them to numbered markers. Background amenities are PMTiles POIs, with icon placement managed by MapLibre. The two original boards remain unchanged.
