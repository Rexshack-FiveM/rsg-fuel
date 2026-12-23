-- Fuel use, gauge, pump targets, petrol can and blips.
local Cn, P, C = Config.Consumption, Config.Pump, Config.Can
local notify = function(text, kind, icon) exports['rsg-core']:Notify({ description = text, type = kind, icon = icon }) end
local busy = false

local function fuelOf(veh) return tonumber(Entity(veh).state.fuel) end
local function usesFuel(veh) return veh ~= 0 and DoesEntityExist(veh) and not Cn.Exclude[GetVehicleClass(veh)] end
local function round1(n) return math.floor(n * 10 + 0.5) / 10 end

exports('GetFuel', function(veh) return veh and veh ~= 0 and DoesEntityExist(veh) and (fuelOf(veh) or nil) or nil end)
exports('SetFuel', function(veh, v)
    if veh and veh ~= 0 and DoesEntityExist(veh) and NetworkHasControlOfEntity(veh) then
        Entity(veh).state:set('fuel', math.max(0, math.min(100, tonumber(v) or 0)), true)
    end
end)

local function text(x, y, s, scale)
    SetTextFont(4) SetTextScale(0.0, scale) SetTextColour(255, 255, 255, 215) SetTextOutline()
    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName(s) EndTextCommandDisplayText(x, y)
end

---------------------------------------------------------------- fuel use
-- The use is counted here in full and only written to the car when the shown value (one decimal) changes. Rounding every second
-- instead would lose it: below about 100 km/h a car uses less than 0.05 a second.
CreateThread(function()
    local warned, level, sent, last = false, 0, nil, 0
    while true do
        Wait(1000)
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and usesFuel(veh) and GetPedInVehicleSeat(veh, -1) == ped and NetworkHasControlOfEntity(veh) then
            local fuel = fuelOf(veh)
            if not fuel then
                fuel = round1(math.random(Config.NpcFuel.Min, Config.NpcFuel.Max))
                Entity(veh).state:set('fuel', fuel, true)
            elseif GetIsVehicleEngineRunning(veh) and fuel > 0 then
                local mult = (Cn.ClassMultiplier[GetVehicleClass(veh)] or 1.0) * Cn.Rate
                if veh ~= last or not sent or math.abs(fuel - sent) > 0.5 then level, sent, last = fuel, fuel, veh end -- another car, or refuelled
                level = math.max(0, level - (Cn.Idle + GetEntitySpeed(veh) * Cn.PerSpeed) * mult)
                fuel = round1(level)
                if fuel ~= sent then
                    sent = fuel
                    Entity(veh).state:set('fuel', fuel, true)
                end
            end
            if fuel < Cn.LowWarning and fuel > 0 and not warned then warned = true notify(L('fuel_low'), 'warn', 'car') end
            if fuel >= Cn.LowWarning then warned = false end
        end
    end
end)

-- Empty vehicles stop, and the gauge.
CreateThread(function()
    while true do
        local wait, ped = 500, PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and usesFuel(veh) and GetPedInVehicleSeat(veh, -1) == ped then
            local fuel = fuelOf(veh)
            if fuel then
                wait = (fuel <= 0 or Cn.ShowGauge) and 0 or 250
                if fuel <= 0 then
                    SetVehicleEngineOn(veh, false, true, true)
                    SetVehicleUndriveable(veh, true)
                elseif not IsVehicleDriveable(veh, false) and GetVehicleEngineHealth(veh) > 0 then
                    SetVehicleUndriveable(veh, false)
                end
                if Cn.ShowGauge then text(0.865, 0.94, L('fuel_label') .. ' ' .. math.floor(fuel + 0.5) .. '%', 0.4) end
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- helpers for pumps and can
local function closestVehicle(radius)
    -- Not GetClosestVehicle: it leaves out police cars, boats and aircraft.
    local pos, best = GetEntityCoords(PlayerPedId()), nil
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        local gap = #(GetEntityCoords(veh) - pos)
        if gap <= radius and usesFuel(veh) and NetworkGetEntityIsNetworked(veh) then best, radius = veh, gap end
    end
    return best
end

local ANIM = { 'timetable@gardener@filling_can', 'gar_ig_5_filling_can' }
local function playAnim()
    RequestAnimDict(ANIM[1])
    local t = 0
    while not HasAnimDictLoaded(ANIM[1]) and t < 50 do Wait(50) t = t + 1 end
    if HasAnimDictLoaded(ANIM[1]) then TaskPlayAnim(PlayerPedId(), ANIM[1], ANIM[2], 4.0, -4.0, -1, 49, 0, false, false, false) end
end
local function stopAnim() StopAnimTask(PlayerPedId(), ANIM[1], ANIM[2], 1.0) end

local function stopPressed()
    for _, k in ipairs(P.StopKeys) do if IsControlJustPressed(0, k) or IsDisabledControlJustPressed(0, k) then return true end end
    return false
end

---------------------------------------------------------------- pump
local function refuel()
    if busy then return end
    local veh = closestVehicle(P.VehicleRadius)
    if not veh then return notify(L('err_noveh'), 'error') end
    busy = true
    local net = NetworkGetNetworkIdFromEntity(veh)
    SetVehicleEngineOn(veh, false, true, true)
    playAnim()
    local spent, fuel, done = 0, fuelOf(veh) or 0, false
    while not done do
        local res = Callback.await('pump', net)
        if not res or not res.ok then
            if res and res.err then notify(L(res.err), 'error') end
            break
        end
        if res.full then notify(L('fuel_full'), 'info', 'car') break end
        spent, fuel = spent + res.cost, res.fuel
        local t = GetGameTimer() + P.Tick
        while GetGameTimer() < t do
            text(0.5, 0.9, L('refuelling', math.floor(fuel + 0.5), spent), 0.45)
            if stopPressed() then done = true break end
            Wait(0)
        end
        if not DoesEntityExist(veh) or #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(veh)) > P.VehicleRadius + 2.0 then break end
    end
    stopAnim()
    busy = false
    if spent > 0 then notify(L('refuelled', math.floor(fuel + 0.5), spent), 'success', 'car') end
end

---------------------------------------------------------------- petrol can
local function fromServer(res, okKey, ...)
    if not res then return end
    if res.ok then
        if okKey then notify(L(okKey, ...), 'success', 'car') end
    else
        notify(L(res.err or 'err_generic'), 'error')
    end
end

local function buyCan()
    local res = Callback.await('buyCan')
    fromServer(res, 'can_bought', res and res.cost or 0)
end

local function fillCan()
    local res = Callback.await('fillCan')
    if res and res.ok and res.full then return notify(L('can_full'), 'info') end
    fromServer(res, 'can_filled', res and res.cost or 0)
end

RegisterNetEvent('rsg-fuel:client:pour', function(slot)
    if busy or not slot then return end
    local veh = closestVehicle(C.PourRadius)
    if not veh then return notify(L('err_noveh'), 'error') end
    busy = true
    playAnim()
    local ok = true
    local t = GetGameTimer() + C.PourSeconds * 1000
    while GetGameTimer() < t do
        text(0.5, 0.9, L('can_pouring'), 0.45)
        if IsControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 177) or not DoesEntityExist(veh)
            or #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(veh)) > C.PourRadius + 2.0 then ok = false break end
        Wait(0)
    end
    stopAnim()
    if ok then
        local res = Callback.await('pour', NetworkGetNetworkIdFromEntity(veh), slot)
        if res and res.ok and res.full then notify(L('fuel_full'), 'info', 'car')
        else fromServer(res, 'can_poured', res and res.added and math.floor(res.added + 0.5) or 0) end
    end
    busy = false
end)

---------------------------------------------------------------- targets
local function registerTargets()
    local opts = {
        { name = 'fuel_refuel', label = L('target_refuel'), icon = 'fa-solid fa-gas-pump', distance = P.Distance,
          canInteract = function() return not busy and closestVehicle(P.VehicleRadius) ~= nil end, onSelect = function() CreateThread(refuel) end },
    }
    if C.Enabled then
        opts[#opts + 1] = { name = 'fuel_buycan', label = L('target_buycan'), icon = 'fa-solid fa-fill-drip', distance = P.Distance,
            canInteract = function() return not busy end, onSelect = function() CreateThread(buyCan) end }
        opts[#opts + 1] = { name = 'fuel_fillcan', label = L('target_fillcan'), icon = 'fa-solid fa-fill', distance = P.Distance, items = C.Item,
            canInteract = function() return not busy end, onSelect = function() CreateThread(fillCan) end }
    end
    exports['rsg-target']:addModel(Config.Pumps, opts)
end

AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then registerTargets() end end)
CreateThread(function()
    local t = 0
    while GetResourceState('rsg-target') ~= 'started' and t < 100 do Wait(100) t = t + 1 end
    if GetResourceState('rsg-target') == 'started' then registerTargets() end
end)

---------------------------------------------------------------- blips
local blips = {}
local function addBlip(s)
    local b = AddBlipForCoord(s.x, s.y, s.z)
    SetBlipSprite(b, Config.Blips.Sprite) SetBlipColour(b, Config.Blips.Colour) SetBlipScale(b, Config.Blips.Scale) SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(L('blip_fuel')) EndTextCommandSetBlipName(b)
    return b
end

CreateThread(function()
    local mode = Config.Blips.Mode
    if mode == 2 then
        for _, s in ipairs(Config.Stations) do blips[#blips + 1] = addBlip(s) end
    elseif mode == 1 then
        local current
        while true do
            local p, best, bd = GetEntityCoords(PlayerPedId()), nil, math.huge
            for _, s in ipairs(Config.Stations) do
                local d = #(p - s)
                if d < bd then best, bd = s, d end
            end
            if best and best ~= current then
                if blips[1] then RemoveBlip(blips[1]) end
                blips[1], current = addBlip(best), best
            end
            Wait(5000)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    if busy then stopAnim() end
end)
