# Approach

Serve an independent board and interactive MapLibre view with server.py. Use the app's PMTiles archive, building heights and WGS84 [longitude, latitude] from danang-v2. Use actual browser map captures for thumbnails to avoid exhausting GPU contexts. No backend changes.

## Checklist

Compare both colors at identical camera settings. Test marker anchors on rotation, zoom and pitch. Distinguish point sequence from directions. Check all six groups and kit states in both themes, phone and desktop.

## Forest map
Keep the previous boards intact. Use MapLibre symbol collision handling for POI icons and road geometry for decorative night lighting. Share the scene with the URL and keep the camera and itinerary stable. Honor reduced motion.

## Entry checklist
Reuse the transparent suitcase illustration and MVP 3 palette across Flutter and the board. Keep AuthGate responsible for session changes. Verify back navigation, compact screens, large text and form errors. The board only simulates sign-in.

Share the Flutter sign-in shell and theme across auth routes. Keep the controller and repository unchanged. Reuse board frames, add a separate reset step, and exercise both layouts and themes.
