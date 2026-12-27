# Preserve meal candidates in the PaS region

R13 task: reserve the three highest-scored eligible restaurants outside S0.
Three means two possible daily meals plus a spare; it is frozen before HTTP
evaluation and never tuned on R11/R12/R13. Model order determines scores/ties;
canonical `soft_rules.poi_category` determines restaurants. Protected POIs
remain protected. Guard38 counts eligible candidates before meal reservation.
Fill S0 up to m using remaining low-scored candidates. `DAVEL_PAS_MEAL_KEEP=0`
restores the previous region; default3 and `meal_kept` IDs are operator visible.
Keep the branch's v5-on defaults, budgets, models and API/DB contracts unchanged.
