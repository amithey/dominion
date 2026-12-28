# Every nation as in life (2026-12-28)

Asked for by Amit: the game must be like real life. Some countries have units and abilities that others lack ("Ethiopia will not
have a nuclear reactor"), so check that everything fits each country. All 31 nations were checked, in both directions: what a
country lacks was taken out, and what it really has was added. The player and the computer's nations follow the same tables.

The complete list of what every nation has now: `tools/nation-matrix.gd` writes `build/nation-matrix.json`.

## Rules (choices of Claude, not of Amit)

| In reality | In the game |
| --- | --- |
| In service | Available from its era on |
| On order, chosen, or on trial | Closed until the nation finishes **Future Arsenal** (Future Era); a rival, at technology 10 |
| Neither | Never, in any match |

So a nation does not gain in mid-match what it has no real programme for. Ethiopia never builds a reactor: it signed a road map
with Russia, and has chosen no plant. One exception existed before and stays: a nation that follows a rival to a nuclear bomb
(`cbrn_data.THRESHOLD`). Saudi Arabia may build its reactor only then, after Iran has a bomb.

## What changed

**Buildings**
- Nuclear reactor: only where a power reactor works or is being built. Taken from **Germany** (last ones closed in April 2023), **Italy**
  (a law of September 2026 allows them again, the first is expected in the 2030s) and **Saudi Arabia** (proposed only). Egypt and Türkiye keep
  theirs: under construction. Israel's and North Korea's are military reactors, and count.
- Landlocked Ethiopia, South Sudan and Afghanistan: no port, shipyard, offshore rig or lighthouse, and none of the discoveries of the sea.
- No railway in Yemen (either side). No stock exchange in Afghanistan, Yemen, South Sudan or North Korea.
- No helipad or airfield where nothing could be based on it.

**Units taken away**
- Iran: the drone carrier and the "destroyer" (the Moudge class were 1,500 t frigates). Most of its navy was lost in March 2026. It keeps
  midget submarines, missile boats, drone boats and the surviving frigates.
- Sea drones: 25 nations had them by default. Now Ukraine, Russia, the United States, Iran, the Houthis and Türkiye.
- Afghanistan: self-propelled artillery (it has towed D-30s). Germany: a coastal missile battery.
- Now behind a programme: Türkiye's TF-2000 destroyer, the American FF(X) frigate (the Constellation class was cancelled in November 2025), Ukraine's
  frigate (not yet delivered), Brazil's EMADS air defence, Italy's sixth-generation fighter, armed and cargo robots of Germany and the United Kingdom.

**Units added**: about 90 rows in 17 classes, with their real names (`real_nations.gd`, FORCES, ALSO, NAMES). Among them Ethiopia's Su-35S, Mi-35, BMP-1,
Yak-130 and Chinese guided rockets; Nigeria's landing ship NNS Kada, M-346FA and SH-5; towed guns and recoilless rifles for most armies; missile boats
for Iran, India, both Koreas, Japan and Saudi Arabia; Japan's F-2; China's JH-7A, ZTL-11 and HQ-17A; Italy's Centauro II.

**Missiles**: Tomahawk for Australia, Japan and the Netherlands; Hyunmoo-5 for South Korea; Scud for Egypt; KHAN for Indonesia; Storm Shadow for Saudi
Arabia; anti-radar missiles for five more air forces. The American Dark Eagle is in service; North Korea's Hwasong-11Ma is a programme (tested in September 2026, not deployed).

**Research**
- Fusion only for the ten nations with large programmes; it no longer needs nuclear weapons first (Germany and Japan could not study it at all).
- Quantum computing for thirteen nations with a national programme; stealth only for those who fly or develop such aircraft.
- "Microchips" is **Imported Electronics** for seven countries without a technology industry, and needs a market.
- **An old fault, corrected:** many nations were offered discoveries that could never be finished, because a step needed a building the nation is not
  allowed. Sudan could never reach machine learning, thirteen nations never the AI Revolution, and the Houthis could never train their own drones.
  There are none left, and the check fails if one appears.
- An era asks for no more than four in five of the discoveries a nation can finish: Afghanistan could not reach the last era at all.

**Victory by technology** needs four discoveries of the Future Era. Eleven nations have that many: the United States, China, Russia, the United Kingdom,
France, Germany, Italy, Japan, South Korea, India and Israel. For the player this was so before, without a word about it; now the victory window says it, and a
computer's Sudan can no longer win by technology either. The other paths are open to all.

**Space**: Yemen, the Houthis and South Sudan have no space programme. France and the Netherlands use Galileo.

**The selection screen** (and Diplomacy): "What it has and lacks" shows for each nation what it has in reality, what it develops, and what it does not have. It reads the
same tables as the match.

**How they look**: a system without a model of its own wears that of its nearest relative (`real_nations.gd`, LOOKS): a D-30 looks like the L118 light gun, a Mi-35 like
the Indonesian Mi-35P, a Yak-130 like the FA-50. Models of their own for these are open work.

## Sources

Checked on the web on 2026-12-28:
- Reactors: World Nuclear Association country pages; reports on Italy's law, e.g. https://balkangreenenergynews.com/italy-allows-nuclear-power-four-decades-after-first-ban/
- Ethiopia: https://en.wikipedia.org/wiki/List_of_equipment_of_the_Ethiopian_Army and its air force; https://www.oryxspioenkop.com/2021/09/from-friend-to-foe-ethiopias-chinese.html
- Stock exchanges: https://en.wikipedia.org/wiki/List_of_countries_without_a_stock_exchange
- North Korea: https://news.usni.org/2026/09/23/north-korea-tests-new-hypersonic-missile
- Iran's losses of 2026 (Janes and press reports); equipment lists of Nigeria, Sudan, Egypt and Pakistan; Syria's air force; countries with fusion and quantum programmes;
  railways by country (Wikipedia lists).

**From general knowledge, not looked up one by one**: most model names of recoilless rifles, towed guns and scout cars; the missile boats; the naval helicopters; JH-7A, F-2, Tornado,
Alpha Jet; the names of loitering munitions; the anti-radar missiles; Ro'em, K105A1, CAESAR of Saudi Arabia; the ranges of the added missiles; Australia's Ghost Shark. The quality
figures of the three new rows (`unit_quality.gd`) are balance. Iran's remaining fleet is uncertain: reports differ.

## Files

`scripts/real_nations.gd` holds the review and is read by `national_variants`, `force_catalog`, `regional_factions`, `national_industry`, `research` and `victory`.
Check: `tools/real-nations-check.gd` (8 s), in `run-tests.ps1`. A new nation needs a place in these tables, or the check fails.
