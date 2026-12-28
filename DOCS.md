# rsg-fuel - docs

## Dependencies
rsg-core, rsg-target, oxmysql. rsg-inventory is needed for the petrol can; rsg-economy is optional (prices stay as they are without it).

## Config (`shared/config.lua`)
- `Consumption`: `Rate` (global multiplier), `Idle`, `PerSpeed`, `ClassMultiplier` (by vehicle class), `Exclude` (classes that use no fuel), `LowWarning`, `ShowGauge`.
- `NpcFuel`: `Min`, `Max` start fuel for vehicles that have none.
- `Pumps`: list of pump prop models. `Pump`: `PricePerUnit`, `Step`, `Tick`, `Distance`, `VehicleRadius`, `StopKeys`.
- `Can`: `Enabled`, `Item`, `Capacity`, `Price`, `PourSeconds`, `PourRadius`.
- `PayFrom`: accounts tried in order. `Blips`: `Mode`, `Sprite`, `Colour`, `Scale`. `Stations`: blip positions only.
- `LogRefuel`, `LogCan`, `LogMin`.

## How it works
- The driver's game lowers the `fuel` state bag once a second while the engine runs, and stops the engine and makes the vehicle undriveable at 0.
- Refuelling: the client asks the server once per tick (`pump` callback). The server checks the player is near the vehicle, works out the price (`Economy.Price('service', ...)`, reason `service:fuel`), takes the money from `PayFrom`, sends the sales tax part to the treasury and raises the state bag.
- Petrol can: item `petrolcan` with metadata `fuel` and `durability` (percent full). Callbacks `buyCan`, `fillCan` and `pour` run on the server; pouring checks the slot, the vehicle distance and the can contents.
- The server does not check that the player stands at a pump prop (props are not known to it), but every unit is paid for, so the only thing a cheater gains is refuelling away from a pump. The fuel level itself is reported by the driver's game, as in ox_fuel.

## Exports
Client: `GetFuel(vehicle)`, `SetFuel(vehicle, value)` (needs control of the vehicle). Server: `SetPaymentHandler(fn)`, where `fn(src, amount, reason)` returns true when it took the money.

## Items
`petrolcan` is added to `rsg_items` only when it does not exist, so you can edit its label, weight or image in the rsg-admin item editor.

## Discord log
Channel `fuel` (see the README). The channel is listed in rsg-core's `Config.Webhooks.Channels`.

## Not included
No fuel price changes with demand, no pump stock, and no other vehicles' fuel is saved (rsg-dealership saves its own cars). Vehicles from other scripts that set their own fuel should use the `fuel` state bag.

## 1.2.2: fixes

- The empty tank check runs four times a second instead of every frame while there is fuel.

## 1.2.3: fixes

- Cars use fuel at every speed. Before, the use was rounded away each second, so a car below about 100 km/h used nothing and a faster one used about twice as much as set. `Config.Consumption` now does what it says: about an hour on a full tank at 50 km/h. Raise `Rate` for more use.
- The fuel value is only sent when it changes, not every second.
- Pumps and the petrol can find every vehicle nearby, also police cars, boats and aircraft.
- Many small raises of the fuel value by a modified client no longer add up to a free tank.

## Support
https://buymeacoffee.com/rexshack - https://rexshack.tebex.store

## Changes in 1.0.1
- Petrol can refunds go back to the account that was charged. Removed the unused locale key `fuel_empty`.

## Tamper protection (1.1.0)
- The `fuel` state bag is writable by the driver's client. A client write that raises it (more than 2 above the last known value) or leaves 0-100 is reset on the server and logged (`Config.LogTamper`). Driving still lowers it normally. To raise fuel from another resource use the server export `exports['rsg-fuel']:SetFuel(entity, value)` (a client-side raise is reset).
- `Config.Pump.RequireStation` (default off): when on, pumping only works within `StationRadius` of a `Config.Stations` spot. The server cannot see map props, so check those coordinates in game before turning it on.

## Notifications (1.2.0)
Messages to the player now use rsg-core's notification system (needs rsg-core 2.11.0 or newer): each one has a type (info, success, warning or error) and, where it helps, an icon, and players can review them with `/notifications` or silence the quiet ones with `/dnd`. No settings or behaviour changed.

## 1.2.1: fixes

- The tamper check can no longer mistake the server's own write (petrol can, `SetFuel` export) for a client raising the fuel.
- A rejected client value is now restored after the client's write lands, and reused network ids no longer inherit an old vehicle's value.

## 1.2.4: payment handler
- `SetPaymentHandler` now accepts the function of another resource. Before, it was refused and the normal payment stayed on.
