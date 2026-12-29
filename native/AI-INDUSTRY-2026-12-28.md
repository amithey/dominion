# Artificial intelligence, nation by nation: from the chip to the weapon (2026-12-28)

Asked for by Amit: put AI in order for every nation, with its effects, its production, the final product and what it contributes, after research on
which country can or cannot have it, and which weapons it can go into.

## What was missing

The game already had AI levels with a ceiling per nation, compute, data centres, services, cyber and the race to general intelligence
(AI-RESEARCH-2026-10-06.md, NATIONAL-AI-NUCLEAR-RESEARCH-2026-10-10.md, AI-STRATEGIC-USE-RESEARCH-2026-10-11.md). But:
- **There was no final product.** Compute raised a level, and at the ceiling the training compute was simply lost.
- **Every nation got the same chips**, Iran and North Korea included.
- **Every drone of every nation became autonomous** once the level was reached. No list said which weapons carry AI in reality.
- Any nation could run a targeting, undersea, surveillance or export programme, with or without evidence of one.

## The road now

| Step | In the game |
| --- | --- |
| 1. Chips | Each nation makes its own, buys freely, buys under licence, or is barred. This sets what its data centres give (30-100%). A quarrel or a war with the supplier cuts it to 40% or less |
| 2. Computing power | Data centres and national industry, as before |
| 3. The model | Training runs raise the AI level, as before |
| 4. **AI systems, the final product** | 12 compute each. A fifth share of the compute makes them; at the nation's limit the training share does too. The store holds 40 |
| 5. Use | Fitted into weapons; installed when a service starts (level + 1 systems); sold abroad (5 a package) |

The AI window shows these five steps with the nation's own numbers, and one line on what AI gives now. A new page, **Weapons**, lists the weapons of that nation that
carry AI in reality.

## Weapons

The rule is that of REAL-NATIONS-2026-12-28.md: in service = available; ordered, on trial or only shown by its maker = after the Future Arsenal programme; no evidence = never.

| What AI does | Effect (balance figures, Claude's choice) |
| --- | --- |
| Finds its target alone (drones) | Damage +15%, jamming brings down half as many. Only such a weapon gains from the rules "on / out of the loop" and chooses targets by itself |
| Locks the gun on the target (tanks, rifle sights) | Damage +6%, closer shots |
| Runs the air defence | Up to 5 more missiles in every 100 stopped, aircraft hit 8% harder |
| Flies beside a pilot | The uncrewed wingman's damage +15% |
| Listens for submarines | Damage to submarines +20%, ships +5% |

A better model makes a better weapon (80% of the effect at level 2, 100% at level 4). A weapon **bought** with its AI inside costs more money, needs no AI level and works at 80%; its seller will
not sell to an enemy, and at war its support ends (40%).

The table is `scripts/ai_weapons_data.gd`. No weapon with AI at all: Iraq, Syria, Afghanistan, Yemen, the Houthis, Sudan, South Sudan, Nigeria.

**Uncrewed wingmen** (Collaborative Combat Aircraft) are open to thirteen nations with a programme. Saudi Arabia, Brazil, Ukraine and Israel no longer have the discovery; India, Türkiye, South Korea, Russia,
Italy and the Netherlands have named aircraft or a programme, and wear the general wingman model. Australia's **Ghost Shark** moved from "programme" to "in service".

**Programmes without evidence are closed**: targeting support, undersea sensing, mass surveillance and AI exports, for a nation with no record in `ai_use_data.gd`.

**Compute of the national industry**: Saudi Arabia 3 to 2, Australia and Indonesia 1 to 2, after customs figures on chips delivered.

## Sources (read 2026-12-28)

- Who may buy chips: https://www.livetradingnews.com/the-ai-chip-war-in-december-2026-who-is-restricted-where-compute-is-going-and-ho (one press source for the list of countries, including Brazil and Indonesia since November 2026)
- Chips by country: https://epoch.ai/latest/introducing-the-ai-chip-imports-explorer and https://aicomputetracker.com/ai-compute-by-country/ (United States about 70%, China 10%, India, Japan, Australia and Britain 1-2% each)
- Weapons with autonomous functions, by country and status: Autonomous Weapons Watch, https://autonomousweaponswatch.org/files/trend-reports/trend-report-i-0b54b116.pdf and https://autonomousweaponswatch.org/files/trend-reports/trend-report-ii-bbb3da1e.pdf
- Uncrewed wingmen: https://dsei-gateway.com/en/insights/explainers/collaborative-combat-aircraft-mapping-the-global-programmes-taking-shape/ and https://en.wikipedia.org/wiki/Collaborative_combat_aircraft
- Russia: https://frontliner.ua/en/how-russias-approach-to-using-ai-in-the-war-against-ukraine-has-changed/ (Lancet's AI is unconfirmed there; the Watch report lists it as reported in combat)
- Iran's drones and smuggled chips: https://www.jpost.com/international/article-919065
- Israel's tanks: https://euro-sd.com/2026/09/news/land/54033/ai-merkava/
- Germany: https://www.armyrecognition.com/news/aerospace-news/2026/germany-approves-540m-medium-range-loitering-munition-procurement-from-helsing-and-stark-defence-firms
- France (no AI claimed for Damocles, so it has none here): https://www.armyrecognition.com/news/army-news/2026/french-armed-forces-receive-first-damocles-short-range-loitering-munition
- India's tank tracker, approved only: https://theprint.in/defence/how-automatic-target-tracker-digital-ballistic-computer-will-give-armys-t-90-tanks-the-edge/1890266
- North Korea's AI drones, not yet operational: https://www.dailynk.com/english/inside-n-koreas-push-to-put-ai-powered-drones-into-active-service/
- South Korea: https://www.defensenews.com/global/asia-pacific/2026/12/18/south-korea-bets-big-on-unmanned-weaponry-in-standoff-with-the-north/
- Australia's Ghost Shark: https://armyrecognition.com/news/navy-news/2026/australian-navy-fields-ghost-shark-xl-auv-as-new-maritime-autonomous-unit-enters-service
- Brazil: https://jornalgrandebahia.com.br/2026/03/embraer-anuncia-a-29-super-tucano-com-sistema-antidrones-baseado-em-inteligencia-artificial/
- Türkiye: https://en.wikipedia.org/wiki/STM_Kargu ; Akinci in Saudi Arabia: https://envantermedya.com/en/akinci-export-customers-2026/
- National models: https://counterpointresearch.com/en/insights/middle-east-leads-sovereign-ai-llm-race-in-h1-2026 (India, Japan, South Korea, Russia, Saudi Arabia; adapted open models in Türkiye, Brazil, Iran)

**Seen only as a headline, not read:** Indonesia's order of Kizilelma, Egypt's drone swarm, the Dutch drone programme, Japan's SHIELD drones, India's Akashteer, the sale of the Israeli rifle sight to NATO armies, the American tests on the Abrams.

**From general knowledge, not looked up:** automatic target tracking in the K2, the Type 10 and the T-90M; the P-8 sonar analysis of the three AUKUS navies; the acoustic analysis of the French navy; the armies that bought the SMASH sight
(Britain, the Netherlands, Germany, India); Akinci's onboard AI and its sale to Ethiopia; Italy's Michelangelo dome; the models GPT-NL, Minerva, Sahabat-AI; that Israel, India, Türkiye, Ukraine, Ethiopia and Nigeria need no licence (they are absent from the list above).

## Choices of Claude, not of Amit

"AI" read as artificial intelligence as a national technology, not the computer opponents. All figures above; the final product being "AI systems"; that services and exports take them; that a weapon without AI inside gains nothing from the autonomy rules; which
trials count.

## Files and checks

`scripts/ai_industry.gd` (w.directorate.industry), `scripts/ai_weapons_data.gd`, pages in `ai_panel.gd`. Check: `tools/ai-industry-check.gd` (~6 s). Pictures: `tools/ai-industry-views.gd`. `tools/rival-use-census.gd` now counts rivals' AI.
A new nation needs a row in SUPPLY, and a row in WEAPONS only with evidence.

## Measured

Two matches of rivals only, 40 minutes of game time each. AI reaches level 1 between minutes 25 and 30, because a data centre belongs to the fourth era. China reached level 2 at minute 40 and fitted
its drones seconds later; Saudi Arabia bought AI for its drones at minute 18, without a level of its own. The other rivals had 5-8 systems in store. Two matches are too few to say anything about balance.
