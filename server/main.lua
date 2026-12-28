-- Pump payment, petrol can and refuelling rules. The client reports fuel use; the server charges and adds fuel.
local core = exports['rsg-core']
local C, P = Config.Can, Config.Pump
local stamps, sessions, handler = {}, {}, nil

local function round1(n) return math.floor((tonumber(n) or 0) * 10 + 0.5) / 10 end
local function fail(err) return { ok = false, err = err } end

local function cooldown(src, ms)
    local now = GetGameTimer()
    if stamps[src] and now - stamps[src] < ms then return false end
    stamps[src] = now
    return true
end

-- Every server write goes through setFuel: the value is remembered before it is set, so the tamper check below
-- never mistakes the server's own write for a client raising the fuel.
local known = {} -- state bag name -> last accepted value
local function bagOf(ent) return ('entity:%d'):format(NetworkGetNetworkIdFromEntity(ent)) end
local function setFuel(ent, value)
    known[bagOf(ent)] = value
    Entity(ent).state:set('fuel', value, true)
end

local function vehicleOf(netId)
    netId = math.tointeger(netId)
    if not netId then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) and GetEntityType(ent) == 2 then return ent end
end

-- Pumps are map props the server cannot see, so this is a rough check: the player must be near one of Config.Stations.
local function atStation(src)
    if not P.RequireStation or #Config.Stations == 0 then return true end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    for _, s in ipairs(Config.Stations) do
        if #(c - s) <= P.StationRadius then return true end
    end
    return false
end

local function near(src, ent, dist)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - GetEntityCoords(ent)) <= dist
end

-- Another resource can change how fuel is paid: exports['rsg-fuel']:SetPaymentHandler(function(src, amount, reason) return true end)
-- A function handed over by another resource arrives as a callable table, not as type 'function'. Anything else restores the normal payment.
exports('SetPaymentHandler', function(fn)
    local mt = type(fn) == 'table' and getmetatable(fn)
    local callable = type(fn) == 'function' or (type(mt) == 'table' and mt.__call ~= nil)
    handler = callable and fn or nil
    return callable
end)

local function pay(src, amount, reason)
    if handler then
        local ok, res = pcall(handler, src, amount, reason)
        return ok and res == true and 'cash' or false -- a custom handler: refunds go to cash
    end
    local d = core:GetPlayerData(src)
    if not d or not d.money then return false end
    for _, acc in ipairs(Config.PayFrom) do
        if (d.money[acc] or 0) >= amount and core:RemoveMoney(src, acc, amount, reason) then return acc end -- the account charged, so a refund goes back to it
    end
    return false
end

local function price(base, key)
    base = math.ceil(base)
    return math.max(1, math.floor((tonumber(Economy.Price('service', base, key)) or base) + 0.5))
end

---------------------------------------------------------------- logging
local function flush(src, s)
    sessions[src] = nil
    if Config.LogRefuel and s and s.cost >= Config.LogMin then
        exports['rsg-core']:Log('fuel', 'refuel', { src = src, title = 'Refuelled', level = 'info',
            fields = { { name = 'Fuel added', value = ('%s units'):format(round1(s.units)) }, { name = 'Paid', value = '$' .. s.cost } } })
    end
end

CreateThread(function()
    while true do
        Wait(5000)
        local now = GetGameTimer()
        for src, s in pairs(sessions) do if now - s.last > 8000 then flush(src, s) end end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    if sessions[src] then flush(src, sessions[src]) end
    stamps[src] = nil
end)

---------------------------------------------------------------- pump
Callback.register('pump', function(src, netId)
    if not cooldown(src, P.Tick - 100) then return fail('err_busy') end
    if core:IsDead(src) then return fail('err_generic') end
    local ent = vehicleOf(netId)
    if not ent then return fail('err_vehicle') end
    if not near(src, ent, P.VehicleRadius + 4.0) then return fail('err_far') end
    if not atStation(src) then return fail('err_far') end
    local fuel = tonumber(Entity(ent).state.fuel) or 50
    local add = math.min(P.Step, 100 - fuel)
    if add < 0.1 then return { ok = true, full = true, fuel = fuel, cost = 0 } end
    local cost = price(add * P.PricePerUnit, 'fuel')
    if not pay(src, cost, 'service:fuel') then return fail('err_funds') end
    Economy.Collect(cost, 'sales tax: fuel')
    fuel = round1(math.min(100, fuel + add))
    setFuel(ent, fuel)
    local s = sessions[src] or { units = 0, cost = 0 }
    s.units, s.cost, s.last = s.units + add, s.cost + cost, GetGameTimer()
    sessions[src] = s
    return { ok = true, full = fuel >= 99.9, fuel = fuel, cost = cost }
end)

---------------------------------------------------------------- petrol can
local function canSlot(src, needMissing)
    local slots = exports['rsg-inventory']:GetSlotsWithItem(src, C.Item) or {}
    for _, slot in ipairs(slots) do
        local it = exports['rsg-inventory']:GetSlot(src, slot)
        if it and it.name == C.Item then
            local f = tonumber(it.metadata and it.metadata.fuel) or 0
            if not needMissing or f < C.Capacity - 0.05 then return slot, f end
        end
    end
end

local function setCan(src, slot, f)
    f = math.max(0, math.min(C.Capacity, f))
    return exports['rsg-inventory']:SetMetadata(src, slot, { fuel = round1(f), durability = round1(f / C.Capacity * 100) })
end

Callback.register('buyCan', function(src)
    if not C.Enabled then return fail('err_generic') end
    if not cooldown(src, 800) then return fail('err_busy') end
    if core:IsDead(src) then return fail('err_generic') end
    local cost = price(C.Price, C.Item)
    local paidFrom = pay(src, cost, 'shop:' .. C.Item)
    if not paidFrom then return fail('err_funds') end
    local ok = exports['rsg-inventory']:AddItem(src, C.Item, 1, { fuel = C.Capacity, durability = 100 })
    if not ok then
        core:AddMoney(src, paidFrom, cost, 'refund:' .. C.Item)
        return fail('err_inventory')
    end
    Economy.Collect(cost, 'sales tax: petrol can')
    if Config.LogCan then
        exports['rsg-core']:Log('fuel', 'can_bought', { src = src, title = 'Petrol can bought', level = 'info', fields = { { name = 'Paid', value = '$' .. cost } } })
    end
    return { ok = true, cost = cost }
end)

Callback.register('fillCan', function(src)
    if not C.Enabled then return fail('err_generic') end
    if not cooldown(src, 800) then return fail('err_busy') end
    if core:IsDead(src) then return fail('err_generic') end
    if not canSlot(src, false) then return fail('can_none') end
    local slot, f = canSlot(src, true)
    if not slot then return { ok = true, full = true } end
    local cost = price((C.Capacity - f) * P.PricePerUnit, 'fuel')
    local paidFrom = pay(src, cost, 'service:fuel')
    if not paidFrom then return fail('err_funds') end
    Economy.Collect(cost, 'sales tax: fuel')
    if not setCan(src, slot, C.Capacity) then
        core:AddMoney(src, paidFrom, cost, 'refund:fuel')
        return fail('err_generic')
    end
    if Config.LogCan then
        exports['rsg-core']:Log('fuel', 'can_filled', { src = src, title = 'Petrol can refilled', level = 'info', fields = { { name = 'Paid', value = '$' .. cost } } })
    end
    return { ok = true, cost = cost }
end)

-- The player uses the can from the inventory next to a vehicle (the client asks for slot and vehicle).
Callback.register('pour', function(src, netId, slot)
    if not C.Enabled then return fail('err_generic') end
    if not cooldown(src, 1500) then return fail('err_busy') end
    slot = math.tointeger(slot)
    if not slot or core:IsDead(src) then return fail('err_generic') end
    local ent = vehicleOf(netId)
    if not ent then return fail('err_vehicle') end
    if not near(src, ent, C.PourRadius + 3.0) then return fail('err_far') end
    local it = exports['rsg-inventory']:GetSlot(src, slot)
    if not it or it.name ~= C.Item then return fail('can_none') end
    local f = tonumber(it.metadata and it.metadata.fuel) or 0
    if f < 0.1 then return fail('can_empty') end
    local fuel = tonumber(Entity(ent).state.fuel) or 50
    local add = math.min(f, 100 - fuel)
    if add < 0.1 then return { ok = true, full = true } end
    if not setCan(src, slot, f - add) then return fail('err_generic') end
    fuel = round1(fuel + add)
    setFuel(ent, fuel)
    return { ok = true, added = round1(add), fuel = fuel }
end)

---------------------------------------------------------------- item
local function ensureItem()
    if not C.Enabled then return end
    local t = 0
    while GetResourceState('rsg-inventory') ~= 'started' and t < 100 do Wait(200) t = t + 1 end
    if GetResourceState('rsg-inventory') ~= 'started' then return print('^3[rsg-fuel] rsg-inventory is not running: the petrol can item was not set up^0') end
    Wait(1500)
    local ok, row = pcall(MySQL.scalar.await, 'SELECT name FROM rsg_items WHERE name = ?', { C.Item })
    if ok and not row then
        exports['rsg-inventory']:AddItemDefinition(C.Item, { label = 'Petrol can', weight = 4000, stack = 1,
            description = 'Holds fuel. Use it next to a vehicle to fill the tank. Refill it at a pump.' })
    end
    local registered = false
    for _ = 1, 20 do
        registered = exports['rsg-inventory']:CreateUsableItem(C.Item, function(src, snap) TriggerClientEvent('rsg-fuel:client:pour', src, snap and snap.slot) end)
        if registered then break end
        Wait(500)
    end
    if not registered then print('^3[rsg-fuel] could not register the petrol can item^0') end
end

CreateThread(ensureItem)
AddEventHandler('onResourceStart', function(res) if res == 'rsg-inventory' then CreateThread(ensureItem) end end)

---------------------------------------------------------------- fuel tampering
-- The fuel state bag is writable by the driver's client. Driving only ever lowers it; the server (pump, can, dealership) raises it.
-- A client write that raises the value is put back, and a value outside 0-100 is clamped.
AddStateBagChangeHandler('fuel', nil, function(bag, _, value, _, replicated)
    value = tonumber(value)
    if not value then return end
    local prev = known[bag]
    local clamped = math.max(0, math.min(100, value))
    if replicated and (clamped ~= value or (prev and value > prev + 2.0)) then
        local ent = GetEntityFromStateBagName(bag)
        if ent and ent ~= 0 and DoesEntityExist(ent) then
            local back = prev and math.min(prev, clamped) or clamped
            -- The handler runs before the client's value is stored, so put the old value back one tick later.
            SetTimeout(0, function() if DoesEntityExist(ent) then setFuel(ent, back) end end)
            if Config.LogTamper then
                exports['rsg-core']:Log('fuel', 'tamper', { title = 'Fuel value reset', level = 'warn', text = 'A client raised or broke the fuel value of a vehicle; it was put back.',
                    fields = { { name = 'Sent', value = tostring(value) }, { name = 'Was', value = tostring(prev) } } })
            end
        end
        return
    end
    -- A small rise is let through but not remembered, so many small ones do not add up to a free tank.
    known[bag] = replicated and prev and math.min(prev, clamped) or clamped
end)

-- Network ids are reused: forget a vehicle as soon as it goes.
AddEventHandler('entityRemoved', function(ent)
    if GetEntityType(ent) == 2 then known[bagOf(ent)] = nil end
end)

-- Forget vehicles that no longer exist.
CreateThread(function()
    while true do
        Wait(300000)
        for bag in pairs(known) do
            local ent = GetEntityFromStateBagName(bag)
            if not ent or ent == 0 or not DoesEntityExist(ent) then known[bag] = nil end
        end
    end
end)

-- For other resources: exports['rsg-fuel']:SetFuel(entity, 0-100). Raising the fuel from a client script is reset, so do it here.
exports('SetFuel', function(ent, value)
    value = tonumber(value)
    if not value or type(ent) ~= 'number' or not DoesEntityExist(ent) then return false end
    setFuel(ent, round1(math.max(0, math.min(100, value))))
    return true
end)
