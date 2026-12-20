# Interactive demo and first profile
Users should be able to try voting, proposals, chat, contributions and expense sharing without signing in. A new authenticated user should choose travel interests before planning, with a route to skip and finish later.
## Plan and checks
Use session-local sample data through the existing group UI, never forward sample requests. Recompute balances after changes and show the exact share per person. Keep live API calls unchanged. Save preferences through the existing profile model only once, with an editable demo preview. Test role controls, repeat votes, message replies, fund totals, rounding, profile creation, returning accounts, narrow screens and the web build.

## Try it locally
- Open `/?demo=1&tab=group`. Change a plan vote, submit a place, send a message and add a contribution. Split 90,001 ₫ among three people and confirm one pays 30,001 ₫ and the other two pay 30,000 ₫ each. Reopen the group within this session to check the totals. Reload to reset.
- Open `/?demo=1&onboarding=1`. Select interests, set the travel party, pace and budget, then inspect the profile editor. A signed-in account with an existing profile should go straight to the app.
- Compare both profile steps under F6 in `FE_preview/board-mvp3.html`. Keep map and trip photography unchanged.
