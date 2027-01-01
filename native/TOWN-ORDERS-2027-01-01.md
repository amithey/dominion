# Towns fall only to an order; troops stand where they are sent (2027-01-01)

Asked for by Amit: troops sent to stand near a city were put inside it, and troops standing near a foreign city, at peace or
at war, seemed to capture it. Capture must be part of an order.

## What was wrong

- A right click anywhere on a building's whole plot, streets and lawns included, counted as a click on the building. On your own
  city infantry went in; on a foreign one it was an attack.
- Any armed troops within about 28 m of a hall took the town, and any beside a block took the block in ten seconds, without an
  order. A ninety-second border clash was enough, so it could happen without a war.

## The rules now (scripts/town_orders.gd, `world.towns.orders`)

- A right click is an order about what is under the pointer: walls and roofs are the building, all else is the ground
  (`world.struck_building`, `foe_under`). Selecting still takes the whole plot (`building_under`).
- Going into a building is an order of its own: **Enter building** in the Fortify tray. A right click never does it.
- **Take town** is in the bar when selected troops are near a foreign town (300 m in a war, 110 m otherwise), and as a button on
  the town's card for the troops standing there. At peace it asks whether to declare war.
- A division's Attack on a town, an operational zone over its hall, and the march on a capital from the world map are also
  orders to take it. Hold, or marching away, ends the order. It is saved (`u.taking`).
- Towns, blocks, a town's own land and its province all ask `orders.wants`. Only a war takes a town: not a clash or an operation.
- Rivals take the town they were sent to (their last order's goal, their division's attack, or a building of it they attack).
  Troops of theirs who only pass by take nothing.
- Your own troops defend and win back your own blocks without any order.
- New code that sends the player's troops to capture a town must call `towns.orders.take` or `mark`.

The distances, the name of the button and asking for a declaration of war are Claude's choices.

Check: `tools/town-orders-check.gd` (about 40 s). Pictures: `tools/town-orders-views.gd`.
