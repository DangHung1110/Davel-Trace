# MVP 3 remaining screens
## Scope
Match board itinerary, saved days, planning, group trips, people, suggestions, chat, voting, funds and balances. Preserve map and Trips showcase. Let visitors inspect a clearly labelled local interactive group without a login.
## Plan
Reuse existing MVP 3 widgets with real data, preserve edit and permission checks and distinguish pending network operations from completed milestones. Keep the sample isolated from the API.
## Checklist
- Check timeline, planner steps and loading, editing and confirmation.
- Check group roles, messages, cost breakdown, votes, and narrow layouts in both themes.
- Exercise the existing widget suites and web build. Check protected files against the base commit.

## Review the Flutter demo
Serve the built web directory using the repository's server.py. Open /?demo=1, then Chuyến đi nhóm. For the daily timeline open /?demo=1&detail=1. Append &theme=dark to check the night palette.

| Board reference | App behavior |
| --- | --- |
| 02, 27 | Day selector, trip cover, numbered stops and durations. Manual edits and saved plan metadata remain accessible. |
| 03, 15, 28 | Three progress segments, request review with a fixed confirmation button, validation focus and indeterminate progress while waiting. Only the server knows the processing milestones. |
| 05, 11, 17, 23, 30 | Trip workspace, member initials, chat bubbles, plan vote shares and place support. The preview uses a session-local interactive sample. Sign in for collaboration. |
| 16, 22 | Fund balance, spending relative to contributions, individual balances and separate repayment history. |

The group workspace uses a separate sample trip. No writes or invitations are sent from that sample. Existing signed-in group tests exercise voting, permissions, messaging and expenses. Verify live services separately with a configured backend.
