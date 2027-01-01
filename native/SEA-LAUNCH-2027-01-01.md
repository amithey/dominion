# Nuclear and hypersonic missiles from the sea (2027-01-01)

Amit asked: a hypersonic or nuclear missile can be launched from a submarine or a missile ship, in full agreement with real vessels and
real abilities. Until now every submarine, destroyer and cruiser of every nation fired every one of them. Now a table by nation and
ship decides: `scripts/sea_launch.gd`. Ordinary missiles (cruise, ballistic, anti-ship, tactical) still leave from any warship.

"After Future Arsenal" means ordered, on trial or not operational. It opens with that discovery, as other programmes do.

## Hypersonic

| Nation | Ship in the game | Missile | State |
|---|---|---|---|
| Russia | Admiral Gorshkov-class frigate | Zircon | in service since January 2023 [1] |
| Russia | Yasen-M submarine | Zircon | Perm commissioned in 2026 [2]. A new discovery makes every later attack submarine a Yasen-M |
| China | Type 055 destroyer | YJ-20 | in service [3] |
| China | Type 039C submarine | YJ-19 | accepted for service on the sister class 039B; expected on the 039C [3] |
| USA | Virginia-class submarine | Conventional Prompt Strike | after Future Arsenal. First firing at sea is due in 2027, from a Zumwalt, a ship the game does not have [4] |
| Japan | Taigei-class submarine | a new missile | after Future Arsenal: development began in 2026 [5] |

No others. A Kilo has no vertical tubes, so it does not fire Zircon [3]. Arleigh Burke and Ticonderoga ships carry none.
India, Iran and North Korea have shown none at sea that we found.

## Nuclear

| Nation | Ship in the game | Weapons | State |
|---|---|---|---|
| USA, UK | Ohio, Vanguard | Trident II: nuclear, thermonuclear, several warheads, EMP, low yield | in service |
| France | Triomphant | M51: the same, without low yield | in service |
| Russia | Borei-A | Bulava: nuclear, thermonuclear, several warheads, EMP; Poseidon after Future Arsenal | in service |
| Russia | Kilo or Yasen-M, Udaloy, Gorshkov, Karakurt | Kalibr: tactical nuclear, nuclear cruise | the missile is dual-capable [6]; which hulls hold warheads is not public, so the ships are an estimate |
| China | Type 094 | JL-3: nuclear, thermonuclear, EMP. Several warheads after Future Arsenal: not confirmed [7] | in service |
| India | Arihant | K-4, 3,500 km | inducted by reports, not confirmed officially. The Dhanush ship missile is not operational [8] |
| Israel | Dolphin II | cruise missile: tactical nuclear, nuclear cruise | unconfirmed [9]; already needs Future Arsenal |
| Pakistan | Hangor / Agosta 90B | Babur-3 | after Future Arsenal: tested twice, not operational [10] |
| North Korea | Choe Hyon destroyer, Amnok corvette | Hwasal-2: tactical nuclear | dual-capable [11] |
| North Korea | Romeo-class submarine | ballistic and cruise | after Future Arsenal: no such submarine is operational [11] |
| USA | Virginia | SLCM-N nuclear cruise | after Future Arsenal: planned for 2034 [12] |

The Burevestnik, the nuclear glide vehicles and the neutron bomb leave no ship.

## In the game

- The weapon's row in the Missiles window says which of your ships fire it. No window or panel was added.
- A shipyard stores a weapon only if a ship of the nation fires it, and a ship takes only what it fires.
- Rivals follow the same table.
- Older saves: a warhead on a ship that no longer fires it goes to "waiting for a place" under Storage.

## Estimates and simplifications (Claude's choices, not Amit's)

- Reach at sea where it differs: YJ-20 1,500 km, Zircon 1,000 km, YJ-19 1,000 km (no published figure), nuclear Kalibr and Hwasal-2 1,500 km, Babur-3 450 km.
- Borei-A stands in for Belgorod, the real carrier of Poseidon. Type 039C stands in for the 039B.
- The Yasen-M keeps the model and the price of the Kilo.
- Nuclear missiles still leave from a Strategic Complex or silo at home for every nuclear nation (Amit's rule of the same day), also for the UK, whose real ones are all at sea.

## Sources

1. https://en.wikipedia.org/wiki/Tsirkon
2. https://www.armyrecognition.com/news/navy-news/2026/russian-yasen-m-submarine-armed-with-hypersonic-missiles-enters-service-as-new-nato-threat
3. https://www.navalnews.com/naval-news/2026/02/major-upgrade-sees-hypersonic-ship-killer-missiles-aboard-chinas-aip-submarines/
4. https://www.navalnews.com/naval-news/2026/12/uss-zumwalt-ddg-1000-completes-cps-modernization/
5. https://en.sedaily.com/politics/2026/07/18/japan-begins-developing-submarine-hypersonic-missile-system (headline only)
6. https://thebulletin.org/premium/2026-05/russian-nuclear-weapons-2026/
7. https://thebulletin.org/premium/2026-07/chinese-nuclear-weapons-2026/
8. https://thebulletin.org/premium/2026-09/indian-nuclear-weapons-2026/
9. https://thebulletin.org/premium/2026-11/israeli-nuclear-weapons-2026/
10. https://thebulletin.org/premium/2025-09/pakistan-nuclear-weapons-2025/
11. https://www.38north.org/2026/07/is-north-korea-pursuing-a-juche-oriented-nuclear-triad/
12. https://www.armyrecognition.com/archives/archives-naval-defense/naval-news-navy-2025/u-s-navy-targets-2034-deployment-for-new-sea-launched-nuclear-cruise-missile-for-attack-submarines (headline only)

Ohio, Vanguard, Triomphant and Borei are from general knowledge, not looked up again.

Check: `tools/sea-launch-check.gd`. Picture: `tools/strike-views.gd` with `sea`.
