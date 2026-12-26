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
| At the end | the soldiers go home | terms, and a truce of a year |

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

## Limits of this version

- A rival with no soldiers that can get there hits its target with rockets that are not drawn. Missiles in flight are another thread's work.
- While an operation runs, both sides' units shoot at each other everywhere, not only inside the circle.
- Defence, front line and sandbox matches have no operations by rivals.

Check: `tools/operations-check.gd`. Pictures: `tools/operations-views.gd`. Measure: `tools/rival-use-census.gd`.

## Measured

Four matches with an idle player, together with the balance of PR 34, one seed each. Three ran 39 minutes or more, one was cut off at 24.
Ten operations: three by the Houthis, two each by Israel and Brazil, one each by Russia, India and Pakistan; three of the ten against the
player. None became a war, and no other war broke out.

Before the last changes (a quarrel cools after an operation that kept to its limits, no war is declared while one is running, sanctions
alone are no cause) the same seeds gave three operations that turned into wars within three minutes. Whether the world is now too quiet
needs more matches, and a person who plays.
