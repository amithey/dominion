# Divisions and their commanders in one step (2026-12-29)

Amit played 1.4.0 and did not understand the commanders: choosing them felt strange, and it was unclear how that fits with
joining units into divisions. This replaces the player's side of BATTLE-GROUPS-2026-12-28.md (its research and prices stand).

## What was confusing

- Two ways to join the same units: a "battle group" bought in the Defence window, and a "division" formed in the region view.
- They had different sizes (16 and any number), different lists and different names for the same tanks.
- The commander was bought first, and his units had to be found for him afterwards.
- His skills were given as names ("Master Gunner") with a rule, without a word on whether they help the units at hand.
- Commanders of units and the four generals of the high command stood side by side without a word on the difference.

## How it works now

1. Select units on the battlefield. Their card has a button: **Form a division (9)**. Aircraft form an air wing, ships a fleet.
2. The Defence window opens at **Divisions** with those units and the question **Who commands it?** Every candidate says what he
   gives ("Tanks and armour hit 15% harder (6 of 9 units)"), and the one who suits these units best is marked.
3. One press forms the division and puts the commander in it. A land division can also be formed without one, for nothing.

- Units outside it that are selected with a division: the button becomes **Add 2 to the ...**.
- A whole division selected: its card names the commander and what he gives, and the button opens its page.
- The page of a division: its units, its commander, what he gives, his level; select, go to, give orders (region view), take
  free units, change the commander, disband, promote to the high command.
- The region view has the same list and the same button; the row's tooltip says what the commander gives.
- The high command tab says that its four generals work for all forces, and sums up what they change now.

## Rules

| | Land: division | Air: air wing | Sea: fleet |
|---|---|---|---|
| Fewest units | 3 | 1 | 1 |
| Most units | 24 | 12 | 8 |

- A commander costs $600, and $400 more for each one you have (unchanged). There is no limit on divisions any more.
- The skills work for every unit of the division, wherever it is. Levels (8 and 20 kills) make them a quarter stronger each, and
  no longer change the size.
- A commander whose units are gone, who is replaced, or whose division is disbanded, waits in the reserve with his level and is
  free to use again. A killed commander has a deputy, as before.
- The three candidates of a branch share no skill, so that they differ.
- The rivals keep their own way (they fill groups themselves), with the same sizes.
- A battle group of a 1.4.0 save becomes a division under the same commander when it is loaded.

These numbers, words and rules are Claude's choices. Balance over whole matches was not measured.

Check: tools/divisions-check.gd. Pictures: tools/divisions-views.gd (build/divisions-*.png).
