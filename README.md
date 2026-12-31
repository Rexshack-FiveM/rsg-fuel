# rsg-fuel

Fuel for every vehicle in the RSG framework (FiveM for GTA V Enhanced). Vehicles burn fuel while the engine runs, stop when empty, and are refuelled at any pump prop with rsg-target. Includes a petrol can item, map blips and prices through rsg-economy.

## Features
- Every vehicle has fuel (0-100) in the state bag `fuel`, the same name ox_fuel uses. Vehicles that have none get a random amount when a driver first sits in them.
- Consumption by speed, a global rate and a per-class multiplier (motorcycles, helicopters and planes differ; cycles and trains use none).
- Pumps: every prop of the models in `Config.Pumps` is a pump. Aim with rsg-target and choose "Refuel vehicle". Each tick is paid for; press E or Backspace to stop.
- Petrol can: an item (`petrolcan`, created automatically). Buy it and refill it at a pump, then use it from the inventory next to a vehicle. The durability bar shows how full it is.
- Prices go through rsg-economy (service price with the sales tax). Another script can replace the payment with the `SetPaymentHandler` export.
- The rsg-hud car dashboard shows the fuel dial (`Config.Consumption.ShowGauge` is off by default for that reason).
- Blips: `Config.Blips.Mode` 0 none, 1 only the nearest, 2 all.

## Install
Start it after rsg-core, rsg-target, rsg-inventory and rsg-economy, and before rsg-dealership. No database import is needed: the petrol can item is added to `rsg_items` when the resource starts. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

Nothing here has been tested in game yet. The station blip coordinates are estimates, so check them.

## Discord log
Channel `fuel`: `set rsg_webhook_fuel "https://discord.com/api/webhooks/..."` in server.cfg. Logged: refuelling sessions (above `Config.LogMin`), petrol can bought and refilled.

## 1.2.1: fixes

- The tamper check can no longer mistake the server's own write (petrol can, `SetFuel` export) for a client raising the fuel.
- A rejected client value is now restored after the client's write lands, and reused network ids no longer inherit an old vehicle's value.

## 1.2.2: fixes

- The empty tank check runs four times a second instead of every frame while there is fuel.

## 1.2.3: fixes

- Cars use fuel at every speed. Before, the use was rounded away each second, so a car below about 100 km/h used nothing and a faster one used about twice as much as set. `Config.Consumption` now does what it says: about an hour on a full tank at 50 km/h. Raise `Rate` for more use.
- The fuel value is only sent when it changes, not every second.
- Pumps and the petrol can find every vehicle nearby, also police cars, boats and aircraft.
- Many small raises of the fuel value by a modified client no longer add up to a free tank.

## Support
https://buymeacoffee.com/rexshack - https://rexshack.tebex.store

## Notifications (1.2.0)
Messages to the player now use rsg-core's notification system (needs rsg-core 2.11.0 or newer): each one has a type (info, success, warning or error) and, where it helps, an icon, and players can review them with `/notifications` or silence the quiet ones with `/dnd`. No settings or behaviour changed.

## 1.2.4: payment handler
- `SetPaymentHandler` now accepts the function of another resource. Before, it was refused and the normal payment stayed on.

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
