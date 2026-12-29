# The high command: generals who change how a war is run (2026-12-27)

Asked for by Amit: generals belong to the running of the war. They do not send soldiers; whom you choose should matter.
What exactly a general does he left open, so every post, school, number and rule below is Claude's choice.
(The generals of the field, `scripts/generals.gd`, became the commanders of battle groups a day later: `BATTLE-GROUPS-2026-12-28.md`.)

## What the real ones are like

- **Who leads makes a measurable difference, and it shows in whether men hold.** Among 2.2 million Union soldiers, companies under
  the better half of captains had 42% fewer desertions ([Dippel and Ferrara](https://conference.nber.org/conf_papers/f182758.pdf)).
  That is a study of captains: the same authors found no such effect for regiment commanders.
- **A brilliant general seldom wins a long war alone.** Preparation, supply and mobilisation decide
  ([War on the Rocks](https://warontherocks.com/2019/06/do-generals-matter/)). So the effects are modest, and one of the posts is logistics.
- **States that fear a coup run their armies differently, and fight worse for it**: promotion, training, command and the flow of
  information all suffer, and it can change during a war ([Talmadge](https://ssp.mit.edu/publications/2015/the-dictators-army)).
- **Truth can cost a general the post.** Russia's Ivan Popov was dismissed in 2023 after he raised concerns about troops fighting
  without rest ([Al Jazeera](https://aljazeera.com/news/2026/7/22/zelenskyy-sacks-syrskii-how-many-generals-have-ukraine-russia-fired)).
- **Fame makes dismissal dear.** Zaluzhnyi was trusted by over 90% when he was replaced in 2024, the president by 77%
  ([CBC](https://amp.cbc.ca/lite/story/1.7109021)).
- **Relief of command is a tool, not a scandal**: Ricks's argument about Marshall's army
  ([review](https://www.airuniversity.af.edu/SSQ/Book-Reviews/Article/1192818/the-generals-american-military-command-from-world-war-ii-to-today/)).

## The rules (scripts/high_command.gd, `w.staff`; window: scripts/high_command_panel.gd, key K)

Four posts, three candidates each, new ones every five minutes. The first appointment to a post is free, the next cost $500 to 1,300 by
skill. A minute passes before anything changes. An empty post is held by a deputy, who changes nothing.

| Post | School | Gives (at skill 3) | Costs |
|---|---|---|---|
| Chief of the General Staff | War of movement | attacks prepared 40% faster, bonus up to 25% instead of 20 | 20% more organisation lost in fighting |
| | War of attrition | training +12%, organisation lost -20% | every loss weighs 30% more on war support |
| | Limited war | operations: overreach -35%, pressure -8, settle +12 points | attacks prepared 20% slower |
| | Defence in depth | dug in: 8 points less damage, organisation back 25% faster | attacks prepared 25% slower |
| Land | Breakthrough | bonus of a prepared attack +6 points | fuel +25% |
| | Step by step | 8% less damage taken in a prepared attack | prepared 20% slower |
| | The soldiers' general | war support lost -35%, organisation back 15% faster | bonus of a prepared attack -4 points |
| Air and missiles | Offensive air power | aircraft damage +8% | interception -3 points |
| | Air defence first | interception +5 points | aircraft damage -5% |
| | Full magazines | shots and interceptors 15% cheaper | aircraft damage -3% |
| Logistics | Depots at the front | supply reaches 80 m further, 50% faster | fuel +15% |
| | Trained reserves | training +10%, organisation back 10% faster | supply reaches 40 m less |
| | Lean columns | fuel -25% | resupply 30% slower |

- What the air commander adds to interception is never more than 15% of what the battery can do by itself: no general makes a SAM site stop gliders.
- **Skill** 1 to 5 multiplies what a school gives by 0.6 to 1.4; the price stays.
- **Candour.** The chief is quoted before an operation or a war. A blunt one gives the real odds; one below 65 adds up to 30 points, and
  one below 40 never mentions what worries them. The able are more often blunt, and less often loyal.
- **The chief's own measure**, once approved: silence before an attack (twice as fast, the enemy does not notice), calling up reserves
  (training +25%, war support -5), a quiet channel (an operation less likely to become a war), back to prepared lines (divisions
  recover twice as fast, attacks are weaker). $500 to 900, two or three minutes, five minutes between two. Only in a war or an operation.
- **Fame** rises with towns taken (+10) and operations that worked (+6), and falls with towns lost (-12). Dismissal costs war support and the
  army's temper by fame. Famous (70) and not loyal (below 40) is a danger: in an autocracy a coup ripens, elsewhere political capital drains.
  Below 20 loyalty they resign.
- **From the field**: a field general of level 2 can be promoted, without a fee, and brings the fame earned there.
- **Rivals** choose the chief by their foreign policy. An autocracy at peace takes the loyal, after five minutes of war the able. They
  dismiss a commander when a town falls or the people have had enough, and use the measures. A government with a flatterer sees the other
  army 15% smaller than it is and goes to war sooner. A chief of limited war makes operations likelier than wars.
- An agent who kills a rival's chief of defence kills this chief too; the successor needs a minute.

Notices are kept few: a resignation, a famous general turning on you, and a new chief of a nation you are at war with. All else is in the window.

## Checks

`tools/high-command-check.gd` (~10 s). Pictures: `tools/high-command-views.gd`. `tools/balance-matches.gd` notes every chief under "command"
(`staff=no` leaves the player's posts to deputies). Other checks switch it off with `test_kit.quiet` (`w.staff.asleep`).
