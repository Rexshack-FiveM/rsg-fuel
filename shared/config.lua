Config = {}

-- Fuel is 0-100 and lives in the vehicle state bag "fuel" (the same one ox_fuel uses, so other scripts can read it).
-- Every vehicle gets a random amount the first time a driver sits in it. An empty vehicle will not run.
Config.Consumption = {
    Rate = 1.0,            -- global multiplier: 2.0 burns fuel twice as fast, 0.5 half as fast
    Idle = 0.004,          -- units per second with the engine running
    PerSpeed = 0.0016,     -- extra units per second for each m/s of speed (30 m/s is about 108 km/h)
    ClassMultiplier = { [8] = 0.6, [15] = 2.0, [16] = 2.0 }, -- by vehicle class: 8 motorcycles, 15 helicopters, 16 planes
    Exclude = { [13] = true, [21] = true },                 -- classes that use no fuel: 13 cycles, 21 trains
    LowWarning = 10,
    ShowGauge = false,     -- small "Fuel 63%" text bottom right while driving. Off because the rsg-hud car dashboard shows the fuel; turn on if you do not use it
}
Config.NpcFuel = { Min = 35, Max = 85 } -- random start fuel for vehicles that have none

-- Pump props. Every prop of these models is a pump.
Config.Pumps = {
    'prop_gas_pump_1a', 'prop_gas_pump_1b', 'prop_gas_pump_1c', 'prop_gas_pump_1d',
    'prop_gas_pump_old2', 'prop_gas_pump_old3', 'prop_vintage_pump',
}
Config.Pump = {
    PricePerUnit = 3,      -- full tank = 100 x PricePerUnit, then rsg-economy adds its multipliers and the sales tax
    Step = 2.0,            -- units added per tick
    Tick = 400,            -- ms between ticks (each tick is paid for)
    Distance = 2.0,        -- how close you must be to the pump to see the target options
    VehicleRadius = 8.0,   -- the vehicle to refuel is the closest one within this many metres of you
    StopKeys = { 38, 177 },-- E or Backspace stops refuelling
    RequireStation = false,-- true: pumping only works within StationRadius of a Config.Stations spot (check those coordinates in game first)
    StationRadius = 60.0,
}

-- Petrol can: an item in rsg-inventory (created automatically when the resource starts).
-- Buy it and refill it at a pump, then use it from the inventory next to a vehicle.
Config.Can = {
    Enabled = true,
    Item = 'petrolcan',
    Capacity = 20,         -- fuel units a full can holds
    Price = 150,           -- price of a full can
    PourSeconds = 5,
    PourRadius = 4.0,
}

Config.PayFrom = { 'cash', 'bank' } -- accounts tried in order. Another script can take over with the SetPaymentHandler export.

-- Map blips for petrol stations. Mode: 0 none, 1 only the nearest, 2 all.
Config.Blips = { Mode = 2, Sprite = 361, Colour = 1, Scale = 0.7 }
Config.Stations = { -- blips only. Check these in game and add more
    vector3(265.6, -1261.3, 29.3), vector3(-724.6, -935.2, 19.2), vector3(-70.2, -1761.8, 29.5),
    vector3(49.4, 2778.8, 58.0), vector3(2681.0, 3263.0, 55.2), vector3(-2096.2, -320.3, 13.2),
}

-- Discord log (rsg-core webhook channel "fuel").
Config.LogRefuel = true       -- one line per refuelling session
Config.LogCan = true
Config.LogTamper = true       -- a client raising the fuel value (it is put back)
Config.LogMin = 100           -- sessions below this cost are not logged
