-- Cones, barriers and other props, and spike strips. All created and deleted by the server (qb-policejob
-- let any client spawn props, delete any of them and send everyone a made-up spike list).

local Objects = {} -- [id] = { entity, owner, kind, coords }
local Spikes = {}  -- [id] = { entity, owner, coords }
local nextId = 0

local function count(list, owner)
    local n = 0
    for _, o in pairs(list) do if o.owner == owner then n = n + 1 end end
    return n
end

--- A spot `dist` metres in front of `src`, on the ground (the ped's position is about 1 m up).
local function inFront(src, dist)
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local r = math.rad(h)
    return vector3(c.x - math.sin(r) * dist, c.y + math.cos(r) * dist, c.z - 1.0), h
end

local function spawnProp(src, model, dist, freeze)
    local spot, heading = inFront(src, dist)
    local entity = CreateObjectNoOffset(model, spot.x, spot.y, spot.z, true, true, false)
    if not entity or entity == 0 then return nil end
    SetEntityHeading(entity, heading)
    if freeze then FreezeEntityPosition(entity, true) end
    return entity, spot
end

local function closest(list, src, maxDist)
    local here = Police.Coords(src)
    local best, bestDist
    for id, o in pairs(list) do
        local d = Police.Distance(here, o.coords)
        if d <= maxDist and (not bestDist or d < bestDist) then best, bestDist = id, d end
    end
    return best
end

local function deleteEntity(entity)
    if entity and DoesEntityExist(entity) then DeleteEntity(entity) end
end

-- ── Props (timed: place / remove) ──────────────────────────────────────────

Police.Actions.object = {
    check = function(src, args)
        if not Police.Officer(src) then return nil, 'not_allowed' end
        local kind = type(args.kind) == 'string' and args.kind or nil
        if not kind or not Config.Objects[kind] then return nil, 'not_allowed' end
        if count(Objects, src) >= Config.MaxObjects then return nil, 'too_many_objects' end
        if Police.InVehicle(src) then return nil, 'not_allowed' end
        return { kind = kind }
    end,
    duration = function() return Config.PlaceTime end,
    apply = function(src, data)
        local def = Config.Objects[data.kind]
        local entity, spot = spawnProp(src, def.model, 0.5, def.freeze)
        if not entity then return end
        nextId = nextId + 1
        Objects[nextId] = { entity = entity, owner = src, kind = data.kind, coords = spot }
        TriggerClientEvent('vanta-policejob:client:PlaceOnGround', src, NetworkGetNetworkIdFromEntity(entity), def.freeze)
    end,
}

Police.Actions.removeObject = {
    check = function(src)
        if not Police.Officer(src) then return nil, 'not_allowed' end
        local id = closest(Objects, src, 5.0)
        if not id then return nil, 'no_object' end
        return { id = id }
    end,
    duration = function() return Config.PlaceTime end,
    apply = function(_, data)
        local o = Objects[data.id]
        if not o then return end
        Objects[data.id] = nil
        deleteEntity(o.entity)
    end,
}

-- ── Spike strips ───────────────────────────────────────────────────────────

local function syncSpikes()
    local list = {}
    for id, s in pairs(Spikes) do list[#list + 1] = { id = id, coords = s.coords } end
    TriggerClientEvent('police:client:SyncSpikes', -1, list)
end

RegisterNetEvent('vanta-policejob:server:PlaceSpike', function()
    local src = source
    if not Police.Officer(src) or not Police.RateLimit(src, 'spike', 2) then return end
    if Police.InVehicle(src) then return end
    if count(Spikes, src) >= Config.MaxSpikes then return Police.Notify(src, 'error.no_spikestripe', 'error') end
    if Config.SpikeItem and not Police.Inventory():RemoveItem(src, Config.SpikeItem, 1, false, 'vanta-policejob:spike') then
        return Police.Notify(src, 'error.no_spike_item', 'error')
    end
    local entity, spot = spawnProp(src, Config.SpikeModel, 2.0, true)
    if not entity then return end
    nextId = nextId + 1
    Spikes[nextId] = { entity = entity, owner = src, coords = spot }
    TriggerClientEvent('vanta-policejob:client:PlaceOnGround', src, NetworkGetNetworkIdFromEntity(entity), true)
    syncSpikes()
end)

RegisterNetEvent('vanta-policejob:server:RemoveSpike', function()
    local src = source
    if not Police.Officer(src) or not Police.RateLimit(src, 'spike', 1) then return end
    local id = closest(Spikes, src, 4.0)
    if not id then return end
    local s = Spikes[id]
    Spikes[id] = nil
    deleteEntity(s.entity)
    if Config.SpikeItem then Police.Inventory():AddItem(src, Config.SpikeItem, 1, false, nil, 'vanta-policejob:spike-pickup') end
    syncSpikes()
end)

-- A client that just loaded asks for the spikes already out
RegisterNetEvent('vanta-policejob:server:GetSpikes', function()
    local src = source
    if not Police.RateLimit(src, 'getSpikes', 5) then return end
    local list = {}
    for id, s in pairs(Spikes) do list[#list + 1] = { id = id, coords = s.coords } end
    TriggerClientEvent('police:client:SyncSpikes', src, list)
end)

-- ── Cleanup ────────────────────────────────────────────────────────────────

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, o in pairs(Objects) do deleteEntity(o.entity) end
    for _, s in pairs(Spikes) do deleteEntity(s.entity) end
end)

function Police.ObjectCount(owner) return count(Objects, owner), count(Spikes, owner) end
