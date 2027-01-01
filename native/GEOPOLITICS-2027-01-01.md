# The world in peacetime (2027-01-01)

**The request (Amit):** "improve the game's geopolitics" and "improve peacetime, so that there is something to do in it" (points 8 and 10 of the list of 2027-01-01).

What was missing: every tie was between two nations, nobody outside a quarrel could end it, nothing happened by nature, and an army had nothing to do until a war. Now there are three new systems. Rivals use all three, also toward you. No new window: two pages in Diplomacy (**Blocs** and **Peace**), and rows in What needs you.

## Blocs (`scripts/blocs.gd`, `w.blocs`)

- **Defence pact:** members are allies. An attack on one calls the others. You choose: war, $600 of help, or stay out. Not answering counts as staying out. A member that looks away costs the bloc cohesion and itself credibility. A pact does not follow a member into a war that the member began.
- **Trade community:** every member is paid for every other one ($12 each ten seconds at a cohesion of 60%).
- Joining takes the vote of every member, and the page says who is against and why. You can talk to them first.
- **Cohesion** (0-100) follows friendship and quarrels inside. Below 12 a bloc falls apart.
- **Meetings**, about every eight minutes: an exercise, a joint warning or a fund; a common market, laboratories or a development fund. Each member votes by its policy.
- Three in five nations at most, two blocs of each kind at most.
- A rival does not attack a member when the bloc together, weighed by its cohesion, is as strong as it is.
- Rivals found a pact when they fear somebody, and a community among friends. They invite you when you are close.

## Treaties and mediation (`scripts/accords.gd`, `w.accords`)

- **Three treaties,** made at a conference of 90 seconds: Arms Limits (no more units than a limit, $18 each ten seconds), Free Seas (no blockades, no quarrels over shipping, $14) and Test Ban (trust for good). Half of the world has to sign. Governments lean by policy, friendship and the host's credibility, and can be talked to.
- Breaking a treaty gives every other signatory a grievance ("treaty" in `disputes.gd`) and costs 12 credibility. Leaving openly costs 5. In a war the limit on armies rests.
- **Mediation** between two others, in a quarrel or a war: carry messages, put a plan on the table, or put weight behind it. Friends of both sides also offer to mediate when you are in a quarrel.

## Calls for your army (`scripts/peace_missions.gd`, `w.missions`)

| Call | What it takes | What it gives |
|---|---|---|
| Disaster relief | 2 ground units or a helicopter, 45 s | Relations +16 and a better resting point, a quarrel cooled by 25, damage mended |
| Peacekeeping | 3 ground units, 120 s | The quarrel ends, influence, credibility, $300 |
| Evacuation | 1 unit, 20 s | War support +6, citizens |
| Pirate patrol | 1 warship, 75 s | $400, influence |
| Joint exercise (your own idea) | 3 units and some of theirs, 60 s | Experience, relations +10, nobody starts a war lightly for a season |

- Each country is struck by what strikes it in life (`HAZARD`). A disaster damages a third of a town and never destroys a building. You are spared for the first ten minutes, and then at most once a season.
- "Send the nearest troops" takes the call on, sends units that are free, and brings them home afterwards. All nations at peace with you let them pass.
- A call you took on and did not answer costs 4 credibility. A call you did not take costs nothing.
- At most two calls wait at once.

## What it rests on

- Exercises between allies lower the risk of escalation: data 1973-2003, https://ideas.repec.org/a/sae/jocore/v66y2022i1p3-31.html
- Mediated crises end in agreement more often, and a mediator with weight does better than one who only carries messages: https://cidcm.umd.edu/publications/mediating-international-crises-cross-national-and-experimental-perspectives
- Peacekeepers make a return to fighting much less likely: https://magazine.columbia.edu/article/pay-peace
- Help after a disaster can bring rivals together: https://www.ucl.ac.uk/news/2023/feb/opinion-turkey-syria-earthquake-how-disaster-diplomacy-can-bring-warring-countries-together

All numbers in the game, and the hazards by country, are Claude's choices. The hazards were written from general knowledge, not from a table.

## Measured

Eight whole matches of 25 to 40 game minutes, normal difficulty, nobody playing your side, no script errors. Six had the new systems, two did not (`plain=1`).

- In each, rivals founded no bloc or one, held about one conference in five minutes and signed none to two treaties. You got a call about every three to five minutes. Mediation by rivals between others did not show in these matches.
- Wars with an idle player: one in each of the first two matches, none in the last four, after the tuning. In the first one a pact member followed the member that began the war; a pact no longer does so. Without the new systems: none and one. This is too few to say that wars became rarer.

## Checks and pictures

`tools/geopolitics-check.gd` (65 checks, about 20 s). `tools/rival-use-census.gd` counts blocs, treaties and calls too; `plain=1` plays the same match without them. Pictures: `tools/geopolitics-views.gd`.

Traps: whatever pays a steady income needs a line in `budget.gd` `paid()`. A new message needs a row in `news_desk.gd` if its kind is judged wrongly. In `geopolitics-views.gd` the world must be drawn while it loads.

Not done: a match played by hand, and a real graphics card. The two pages are English like the rest of the game.
