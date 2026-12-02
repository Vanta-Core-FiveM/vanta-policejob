-- Police vehicles (spawned here, keys given here), impounding, the impound lot, flagged plates and the
-- plate readers, and the helicopter spotlight.

local Plates = {} -- [plate] = { isflagged, reason }

local function trimPlate(plate)
    if type(plate) ~= 'string' then return nil end
    plate = plate:gsub('^%s+', ''):gsub('%s+$', ''):upper()
    return plate ~= '' and plate:sub(1, 8) or nil
end
Police.Plate = trimPlate

local function giveKeys(src, plate)
    for _, keys in ipairs({ 'vanta-vehiclekeys', 'qb-vehiclekeys' }) do
        if GetResourceState(keys) == 'started' then
            pcall(function() exports[keys]:GiveKeys(src, plate) end)
            return
        end
    end
end

--- Spawns `model` for `src` at `spot` with `plate`, gives the keys. Returns the vehicle and its net id.
local function spawnFor(src, model, spot, plate)
    local veh = Core.Functions.SpawnVehicle(src, model, spot, true)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    SetVehicleNumberPlateText(veh, plate)
    giveKeys(src, plate)
    return veh, NetworkGetNetworkIdFromEntity(veh)
end

local function jobPlate(prefix) return (prefix .. tostring(math.random(1000, 9999))):sub(1, 8) end

-- ── Garage and helipad ─────────────────────────────────────────────────────

local function allowedVehicles(grade)
    local list = {}
    for minGrade, vehicles in pairs(Config.AuthorizedVehicles) do
        if grade >= minGrade then
            for model, label in pairs(vehicles) do list[model] = label end
        end
    end
    return list
end

Core.Functions.CreateCallback('vanta-policejob:server:Garage', function(source, cb)
    local P = Core.Functions.GetPlayer(source)
    if not Police.IsCop(P, true) then return cb(nil) end
    cb(allowedVehicles(Police.Grade(P)))
end)

local function fillTrunk(plate)
    if #Config.CarItems == 0 then return end
    local inv = Police.Inventory()
    local trunk = 'trunk-' .. plate
    pcall(function()
        inv:CreateInventory(trunk, { label = trunk, maxweight = Config.TrunkSize.maxweight, slots = Config.TrunkSize.slots })
        for _, item in ipairs(Config.CarItems) do
            inv:AddItem(trunk, item.name, item.amount or 1, false, item.info, 'vanta-policejob:car-items')
        end
    end)
end

Core.Functions.CreateCallback('vanta-policejob:server:TakeVehicle', function(source, cb, model)
    local P = Police.Officer(source)
    if not P or not Police.RateLimit(source, 'vehicle', 5) then return cb(nil) end
    local garage = Police.NearSpot(source, Config.Locations['vehicle'], Config.GarageDistance)
    if not garage or type(model) ~= 'string' or not allowedVehicles(Police.Grade(P))[model] then return cb(nil) end
    local plate = jobPlate(Config.PlatePrefix)
    local _, netId = spawnFor(source, model, Config.Locations['vehicle'][garage], plate)
    if netId then fillTrunk(plate) end
    cb(netId)
end)

Core.Functions.CreateCallback('vanta-policejob:server:TakeHelicopter', function(source, cb)
    local P = Police.Officer(source, Config.HelicopterRank)
    if not P or not Police.RateLimit(source, 'vehicle', 5) then return cb(nil) end
    local pad = Police.NearSpot(source, Config.Locations['helicopter'], Config.GarageDistance)
    if not pad then return cb(nil) end
    local _, netId = spawnFor(source, Config.PoliceHelicopter, Config.Locations['helicopter'][pad], jobPlate(Config.HeliPlatePrefix))
    cb(netId)
end)

-- ── Impounding (timed; the vehicle is the one next to the officer, its plate and damage read here) ──

local function isOwned(plate)
    return MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ?', { plate }) ~= nil
end

Police.Actions.impound = {
    check = function(src, args)
        if not Police.Officer(src, Config.ImpoundRank) then return nil, 'not_allowed' end
        if Police.InVehicle(src) then return nil, 'not_allowed' end
        local veh = NetworkGetEntityFromNetworkId(tonumber(args.netId) or -1)
        if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return nil, 'no_vehicle' end
        if Police.Distance(Police.Coords(src), GetEntityCoords(veh)) > Config.VehicleDistance then return nil, 'no_vehicle' end
        local price = 0
        if not args.full then
            price = math.tointeger(tonumber(args.price or 0))
            if not price or price < 0 or price > Config.MaxDepotPrice then return nil, 'depot_price' end
        end
        local fuel = math.max(0, math.min(100, math.floor(tonumber(Entity(veh).state.fuel) or tonumber(args.fuel) or 100)))
        return { veh = veh, full = args.full == true, price = price, fuel = fuel }
    end,
    duration = function() return Config.ImpoundTime end,
    apply = function(src, data)
        local plate = trimPlate(GetVehicleNumberPlateText(data.veh))
        local body = math.ceil(GetVehicleBodyHealth(data.veh))
        local engine = math.ceil(GetVehicleEngineHealth(data.veh))
        if plate and isOwned(plate) then
            if data.full then
                MySQL.update('UPDATE player_vehicles SET state = ?, body = ?, engine = ?, fuel = ? WHERE plate = ?', { 2, body, engine, data.fuel, plate })
                Police.Notify(src, 'info.vehicle_seized', 'primary')
            else
                MySQL.update('UPDATE player_vehicles SET state = ?, depotprice = ?, body = ?, engine = ?, fuel = ? WHERE plate = ?', { 0, data.price, body, engine, data.fuel, plate })
                Police.Notify(src, 'info.vehicle_taken_depot', 'primary', { price = data.price })
            end
        end
        if DoesEntityExist(data.veh) then DeleteEntity(data.veh) end
        Police.Notify(src, 'success.impounded', 'success')
    end,
}

-- The impound lot: only officers at the lot see it (it used to list every impounded car, with its
-- owner, to anyone who asked)
Core.Functions.CreateCallback('police:GetImpoundedVehicles', function(source, cb)
    if not Police.Officer(source, Config.ImpoundRank) then return cb({}) end
    if not Police.NearSpot(source, Config.Locations['impound'], Config.GarageDistance) then return cb({}) end
    local rows = MySQL.query.await('SELECT vehicle, plate, engine, body, fuel FROM player_vehicles WHERE state = ?', { 2 }) or {}
    cb(rows)
end)

Core.Functions.CreateCallback('vanta-policejob:server:TakeOutImpound', function(source, cb, plate)
    local P = Police.Officer(source, Config.ImpoundRank)
    if not P or not Police.RateLimit(source, 'vehicle', 5) then return cb(nil) end
    local lot = Police.NearSpot(source, Config.Locations['impound'], Config.GarageDistance)
    plate = trimPlate(plate)
    if not lot or not plate then return cb(nil) end
    local row = MySQL.single.await('SELECT vehicle, mods, fuel, engine, body FROM player_vehicles WHERE plate = ? AND state = ?', { plate, 2 })
    if not row then return cb(nil) end
    local _, netId = spawnFor(source, row.vehicle, Config.Locations['impound'][lot], plate)
    if not netId then return cb(nil) end
    MySQL.update('UPDATE player_vehicles SET state = ? WHERE plate = ?', { 0, plate })
    Police.Notify(source, 'success.impound_vehicle_removed', 'success')
    cb({ netId = netId, mods = row.mods, fuel = row.fuel, engine = row.engine, body = row.body })
end)

-- ── Flagged plates and plate readers ───────────────────────────────────────

function Police.FlagPlate(src, plate, reason)
    plate = trimPlate(plate)
    if not plate then return end
    reason = Police.Clean(reason, 80) or ''
    Plates[plate] = { isflagged = true, reason = reason }
    Police.Notify(src, 'info.vehicle_flagged', 'primary', { vehicle = plate, reason = reason })
end

function Police.UnflagPlate(src, plate)
    plate = trimPlate(plate)
    if not plate or not Plates[plate] or not Plates[plate].isflagged then return Police.Notify(src, 'error.vehicle_not_flag', 'error') end
    Plates[plate].isflagged = false
    Police.Notify(src, 'info.unflag_vehicle', 'primary', { vehicle = plate })
end

function Police.PlateInfo(src, plate)
    plate = trimPlate(plate)
    if not plate or not Plates[plate] or not Plates[plate].isflagged then return Police.Notify(src, 'error.vehicle_not_flag', 'error') end
    Police.Notify(src, 'success.vehicle_flagged', 'success', { plate = plate, reason = Plates[plate].reason })
end

-- For police resources only (a driver could use it to learn their own plate is flagged)
Core.Functions.CreateCallback('police:server:IsPlateFlagged', function(source, cb, plate)
    if not Police.IsCop(Core.Functions.GetPlayer(source), true) then return cb(false) end
    plate = trimPlate(plate)
    cb(plate ~= nil and Plates[plate] ~= nil and Plates[plate].isflagged == true)
end)

local function anyFlagged()
    for _, p in pairs(Plates) do if p.isflagged then return true end end
    return false
end

local passing = {} -- ['src:radar'] = true while that driver is within range of that reader

--- One pass of the plate readers: every driver near a reader, their plate read from the vehicle.
function Police.RadarTick()
    if not Config.EnableRadars or not anyFlagged() then return end
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        local ped = GetPlayerPed(src)
        local veh = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
        local driving = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped
        local here = driving and GetEntityCoords(ped)
        for i, radar in ipairs(Config.Radars) do
            local key = src .. ':' .. i
            if here and Police.Distance(here, radar) <= 30.0 then
                if not passing[key] then
                    passing[key] = true
                    local plate = trimPlate(GetVehicleNumberPlateText(veh))
                    if plate and Plates[plate] and Plates[plate].isflagged then
                        Police.Alert(radar, Lang:t('info.flagged_vehicle_radar', { plate = plate }))
                    end
                end
            else
                passing[key] = nil
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(500)
        Police.RadarTick()
    end
end)

-- ── Helicopter spotlight ───────────────────────────────────────────────────

RegisterNetEvent('heli:server:spotlight', function(state)
    local src = source
    if not Police.IsCop(Core.Functions.GetPlayer(src), true) or not Police.RateLimit(src, 'spotlight', 0.5) then return end
    local ped = GetPlayerPed(src)
    local veh = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
    -- hashes can come back signed or unsigned
    if veh == 0 or GetEntityModel(veh) % 4294967296 ~= joaat(Config.PoliceHelicopter) % 4294967296 then return end
    TriggerClientEvent('heli:client:spotlight', -1, src, state == true)
end)
