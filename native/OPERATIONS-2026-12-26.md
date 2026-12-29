# An operation is not a war

Asked for by Amit on 2026-12-26: a war is total, as in reality; an operation is for one thing; the choice between them belongs to
foreign policy; and it is to follow what is known of real strikes, operations and wars. All numbers are first guesses.
Code: `scripts/military_operations.gd`. It sits on the quarrels and policies of `WORLD-2026-12-26.md`.

## What real cases show

| Case | What was struck | How long | What followed |
|---|---|---|---|
| USA on Libya, 1986 | five sites, nine days after a bombing in Berlin | 11 minutes over the target | one aircraft lost; no war |
| USA and UK on Iraq, 1998 | 97 sites, 600 sorties, 415 cruise missiles | 70 hours | both sides stood where they had stood; the inspectors did not come back |
| NATO on Yugoslavia, 1999 | first air defences, later what the state and its economy ran on | planned as a short campaign, lasted 78 days | the targets widened until Belgrade gave in |
| India on Pakistan, May 2025 | nine camps, no army sites, "focused, measured and non-escalatory" | four days | each answer went a step higher, up to air bases, then a ceasefire |
| USA on Iran, and Iran's answer, June 2025 | three nuclear sites; 14 missiles at one air base, announced beforehand | one night each | a ceasefire hours later |
| USA in Venezuela, January 2026 | air defences on the way to one man | one night | CSIS calls it surgical: no barracks, no power grid |
| USA and Israel on Iran, from February 2026 | leadership, forces, industry | weeks, nine countries drawn in | called an operation by those who began it, and a war in fact |

- Of 36 limited American operations, just over half met all their military aims, and fewer than 6 in 100 their political ones (Zenko, `Between Threats and War`).
- War, for those who count wars, is sustained fighting of organised forces with 1,000 dead in battle within a year (Correlates of War).
- States that strike report it to the Security Council as self-defence under Article 51; others dispute it.
- What holds an operation down: few targets, an answer that saves face, a way out. What turns it into a war: more targets, more time, dead soldiers, blow upon blow.

Sources: [Libya](https://www.airandspaceforces.com/article/0399canyon/), [Iraq](https://en.wikipedia.org/wiki/1998_bombing_of_Iraq), [Yugoslavia](https://www.rand.org/pubs/research_briefs/RB75/index1.html),
[India and Pakistan](https://stimson.org/2025/four-days-in-may-the-india-pakistan-crisis-of-2025/), [Iran's answer](https://www.aljazeera.com/news/2025/6/25/the-12-day-war-ended-with-an-attack-on-qatar-why-didnt-it-escalate),
[Venezuela](https://www.csis.org/analysis/imagery-venezuela-shows-surgical-strike-not-shock-and-awe), [Iran 2026](https://en.wikipedia.org/wiki/Timeline_of_the_2026_Iran_war),
[Zenko](https://www.cfr.org/news-releases/discrete-us-military-operations-have-been-ineffective-argues-cfrs-micah-zenko-new), [Correlates of War](https://correlatesofwar.org/wp-content/uploads/COW-Website-Typology-of-war-v4.pdf),
[Article 51](https://www.justsecurity.org/121542/increasing-use-article-51-unsc/).

## In the game

| | Operation | War |
|---|---|---|
| Aim | one, against one target | the whole country |
| Time | three minutes, stretched twice at most by 90 seconds | until a treaty or a defeat |
| Cause | tension over something real | the brink of war over something real |
| Without a cause | credibility -7, the others cool, the Security Council | credibility -14, every capital holds it against you, the Security Council |
| Towns | none changes hands | they do |
| Allies | stay out | are called |
| At the end | the soldiers go home | terms, and a truce of a season (12 minutes) |

**Aims**: punitive strike, disarming strike, commando raid, buffer zone, strike on an armed group, open the sea.

**Limits**: a building that was not the aim, a town, six machines destroyed or more time all count as overreach. Overreach goes to the
Security Council and brings war nearer.

**The answer** is the other government's: contain it; a few announced rockets for honour; an operation of its own; or war. Its
patience, the balance of armies, a just cause, dead soldiers, earlier blows, overreach and nuclear weapons on both sides decide. A
first, clean blow is never called a war. If an operation kept to its limits, the quarrel cools afterwards.

**The political result** is rarer than the military one: a met aim ends the quarrel in 2 to 30 cases of 100, by the word of the one
who struck and the temper of the other. That is more generous than Zenko's count, on purpose.

**Policy** (`national_doctrine.gd`): `limited` says how readily a government with a cause strikes at one thing instead of going to
war, `aims` what for. A trading nation only keeps the sea open and hits armed groups; one with old claims takes a strip of border;
an armed movement strikes without asking for a cause.

**The player** is asked at every attack in peace: an operation or a war, with what each costs. "Operation…" on a nation's card
opens one from World Affairs. The standing orders in Diplomacy can skip the operation.

## Where the fighting is

Two orders from Amit on 2026-12-27: first that an operation should not be fought all over the map, then that no circle should be seen and
that, as in life, the answer may come somewhere else. How it went in life:

| Blow | Answer | After |
| --- | --- | --- |
| USA kills Soleimani in Baghdad, January 2020 | Iranian missiles at Ain al-Asad and at Erbil, both elsewhere in Iraq, some ninety minutes after a warning ([CSIS](https://missilethreat.csis.org/when-iran-attacks/)) | five days; both sides stood down |
| USA on three Iranian nuclear sites, June 2025 | 14 missiles at Al Udeid in Qatar, a third country, announced beforehand ([Air & Space Forces](https://www.airandspaceforces.com/iran-missile-attack-al-udeid)) | one day; then a ceasefire |
| India at Balakot, February 2019 | Pakistani aircraft in the Rajouri sector, another part of the border ([Stimson](https://stimson.org/2022/three-years-after-balakot-reckoning-with-two-claims-of-victory/)) | one day; the pilot was returned, others mediated |
| India on Nur Khan and other air bases, May 2025 | Pakistan on Udhampur, Pathankot, Adampur, Bhuj and other sites ([Al Jazeera](https://www.aljazeera.com/news/2025/5/10/pakistan-launches-operation-bunyan-marsoos-what-we-know-so-far)) | the same morning; then a ceasefire |
| USA on Libya, April 1986 | two missiles at Lampedusa in Italy, hostages killed in Beirut, and Lockerbie in 1988 ([Wikipedia](https://en.wikipedia.org/wiki/1986_Bombing_of_Libya)) | days to years, partly through others |

So the answer is often elsewhere, usually later, sometimes in a third country or through others, and both sides often stop after one or two
exchanges. In the game (`scripts/military_operations.gd`):

- **Nothing is drawn on the map.** The limits are orders the soldiers have (`barred`; everything that picks a target asks it).
- **Those who opened the operation** fire of their own accord within 75 m of the aim, and elsewhere only at armed men who came into their
  land or fired at their side in the last twenty seconds. Of the buildings they pick only the aim and military ones. Pointing at anything
  else asks the cabinet: strike there too (one step of overreach), all-out war, or leave it.
- **Those who were struck are bound to no place.** They fire at armed men of the other side wherever they meet, short of the other's own land.
- **An answer in kind** comes at a time and place of the struck side's choosing (`REPLIES`): where it was struck, the base the blow came
  from, a weak spot elsewhere, ships at sea, or an armed group that nobody admits to. A rival says that it will answer, and does so 15 to 75
  seconds later (6 at the place itself), even when the operation is over. Which way it prefers is its foreign policy (`replies` in
  `national_doctrine.gd`): a trading nation defends the place, an armed movement works through others.
- **The player** who was struck is asked where to answer, or keeps the right for later.
- After two answers to answers a government goes no further than a few rockets, unless it calls the whole thing a war.

An answer in a third country, at the other side's base there, is not in the game.

## Limits of this version

- A rival with no soldiers that can get there fires rockets. They are seen in the air, and can be intercepted, once the missile work
  (branch claude/project-thread-5hs1vx, `missiles.salvo`) is joined with this; until then only the damage is seen. A rival whose missiles
  do not reach the target then opens no operation against it.
- A clash without an aim (ninety seconds, when no operation can be opened) has no such limits.
- Defence, front line and sandbox matches have no operations by rivals.

Check: `tools/operations-check.gd`. Pictures: `tools/operations-views.gd`. Measure: `tools/rival-use-census.gd`.

## Measured

Always with an idle player and the balance of PR 34, one seed for each match, 40 game minutes.

First round, four matches (the last one stopped at 28 minutes): ten operations by rivals, three of them against the player, and one war,
India on Pakistan after 28 minutes. That was thought too quiet, so two rules changed:

- One operation cools a quarrel to 52. Each earlier blow in the same quarrel, and a failure, leaves it 12 hotter, so the third blow
  leaves it at the brink. A settlement or a peace starts the count again.
- A government calls a blow a war at a pressure of 82, before 95. A first clean blow is still never called one.

Second round, eight other matches (seeds 61 to 68): sixteen operations, five of them against the player. Four wars broke out in three of
the matches, at 22, 34, 33 and 35 minutes: Israel on Iran, Russia on the player, India on Pakistan, Turkiye on Iran; Germany joined one
as an ally. The first three came after an operation between the same two. Five matches had no war in 40 minutes. The seeds differ from
the first round, so this shows where the game stands now, not exactly how much the two rules did.

Third round, 2026-12-27, while those who were struck were bound to the place too, and with everything up to PR 37 joined (seeds 61, 62, 63 and 66): fourteen operations and three
wars, in two of the four matches, no script errors. Of 489 hits during operations 478 fell inside the circle; the other eleven came from
rocket launchers and guns, on one missile silo and on scouts.

Fourth round, the same day, with answers elsewhere and with everything up to PR 38 joined (the same four seeds): fifteen operations and
four wars, all four in one match, no script errors. Governments answered eleven times: three contained it, four fired a few rockets at a base of the
other side, and four answered in kind. Of those, three were planned for another place 17, 74 and 51 seconds later; two came, and the third
match ended first. The fourth had an operation of its own under way already. The two that came were for the base and for a weak spot.

Nobody has played this by hand yet.
