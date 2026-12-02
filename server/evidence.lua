-- Evidence: bullet casings, blood drops and fingerprints, picked up into evidence bags, and the status
-- signs (gunpowder, smells...) police can check. Positions, DNA and serial numbers come from the server;
-- only on-duty police get the evidence list, pick it up or clear it, and only next to it.

local Evidence = { casing = {}, blood = {}, finger = {} } -- [kind][id] = { coords, ..., at }
local nextId = 0
local status = {} -- [src] = { [statusId] = expiresAt }

local StatusIds = {
    fight = true, widepupils = true, redeyes = true, weedsmell = true, gunpowder = true, chemicals = true,
    heavybreath = true, sweat = true, handbleed = true, confused = true, alcohol = true, heavyalcohol = true, agitated = true,
}

local function now() return Police.Now() end

local function count(list)
    local n, oldestId, oldestAt = 0, nil, math.huge
    for id, e in pairs(list) do
        n = n + 1
        if e.at < oldestAt then oldestId, oldestAt = id, e.at end
    end
    return n, oldestId
end

local function toCops(event, ...)
    for _, cop in ipairs(Police.OnDutyCops()) do TriggerClientEvent(event, cop, ...) end
end

local CLIENT = {
    casing = { add = 'evidence:client:AddCasing', remove = 'evidence:client:RemoveCasing' },
    blood = { add = 'evidence:client:AddBlooddrop', remove = 'evidence:client:RemoveBlooddrop' },
    finger = { add = 'evidence:client:AddFingerPrint', remove = 'evidence:client:RemoveFingerprint' },
}

--- Adds a piece of evidence and tells on-duty police. The oldest goes when there are too many.
local function add(kind, entry)
    local list = Evidence[kind]
    local n, oldest = count(list)
    if n >= Config.MaxEvidence and oldest then
        list[oldest] = nil
        toCops(CLIENT[kind].remove, oldest)
    end
    nextId = nextId + 1
    entry.at = now()
    list[nextId] = entry
    if kind == 'casing' then toCops(CLIENT.casing.add, nextId, entry.weapon, entry.coords, entry.serie)
    elseif kind == 'blood' then toCops(CLIENT.blood.add, nextId, entry.dna, entry.bloodtype, entry.coords)
    else toCops(CLIENT.finger.add, nextId, entry.fingerprint, entry.coords) end
    return nextId
end
Police.AddEvidence = add

local function remove(kind, id)
    if not Evidence[kind][id] then return end
    Evidence[kind][id] = nil
    toCops(CLIENT[kind].remove, id)
end

--- Somewhere near `src`: their real position with a small random offset, on the ground.
local function dropSpot(src, spread)
    local c = Police.Coords(src)
    if not c then return nil end
    return vector3(c.x + (math.random() * 2 - 1) * spread, c.y + (math.random() * 2 - 1) * spread, c.z)
end

-- ── Created by players (positions and identities come from the server) ─────

-- Shots: the shooter's client reports a shot; the casing lands next to their real position, the
-- weapon is the one the server sees in their hands, and the serial comes from their inventory.
RegisterNetEvent('evidence:server:CreateCasing', function(weapon)
    local src = source
    local P = Core.Functions.GetPlayer(src)
    if not P or not Police.RateLimit(src, 'casing', 0.25) then return end
    local ped = GetPlayerPed(src)
    local held = ped ~= 0 and GetSelectedPedWeapon(ped) or nil
    local hash = (held and held ~= 0 and Core.Shared.Weapons[held]) and held or tonumber(weapon)
    local info = hash and Core.Shared.Weapons[hash]
    if not info or info.name == 'weapon_unarmed' then return end
    local spot = dropSpot(src, 1.5)
    if not spot then return end
    local serie
    local ok, item = pcall(function() return Police.Inventory():GetItemByName(src, info.name) end)
    if ok and item and type(item.info) == 'table' then serie = item.info.serie end
    add('casing', { weapon = hash, coords = spot, serie = serie })
    -- shooting leaves gunpowder on you (the server knows you fired)
    local mine = status[src] or {}
    mine.gunpowder = now() + 200 * 1000
    status[src] = mine
end)

-- Bleeding (sent by vanta-ambulancejob's client): the DNA and blood type are the sender's own
RegisterNetEvent('evidence:server:CreateBloodDrop', function()
    local src = source
    local P = Core.Functions.GetPlayer(src)
    if not P or not Police.RateLimit(src, 'blood', 5) then return end
    local spot = dropSpot(src, 0.5)
    if not spot then return end
    add('blood', { dna = P.PlayerData.citizenid, bloodtype = P.PlayerData.metadata.bloodtype, coords = spot })
end)

-- Fingerprints left behind (sent by robbery resources): the sender's own print, where they stand
RegisterNetEvent('evidence:server:CreateFingerDrop', function()
    local src = source
    local P = Core.Functions.GetPlayer(src)
    if not P or not Police.RateLimit(src, 'finger', 5) then return end
    local spot = dropSpot(src, 0.3)
    if not spot then return end
    add('finger', { fingerprint = P.PlayerData.metadata.fingerprint, coords = spot })
end)

-- Everything on the map, for an officer who just went on duty
Core.Functions.CreateCallback('vanta-policejob:server:Evidence', function(source, cb)
    if not Police.IsCop(Core.Functions.GetPlayer(source), true) then return cb(nil) end
    local list = { casing = {}, blood = {}, finger = {} }
    for id, e in pairs(Evidence.casing) do list.casing[#list.casing + 1] = { id = id, weapon = e.weapon, coords = e.coords, serie = e.serie } end
    for id, e in pairs(Evidence.blood) do list.blood[#list.blood + 1] = { id = id, dna = e.dna, bloodtype = e.bloodtype, coords = e.coords } end
    for id, e in pairs(Evidence.finger) do list.finger[#list.finger + 1] = { id = id, fingerprint = e.fingerprint, coords = e.coords } end
    cb(list)
end)

-- ── Picking up evidence ────────────────────────────────────────────────────

local function street(text) return Police.Clean(text, 60) or '' end

local function bagInfo(kind, e, streetName)
    if kind == 'casing' then
        local weapon = Core.Shared.Weapons[e.weapon] or {}
        return { label = Lang:t('info.casing'), type = 'casing', street = streetName, ammotype = e.weapon,
            ammolabel = Config.AmmoLabels[weapon.ammotype] or weapon.ammotype, serie = e.serie or Lang:t('evidence.serial_not_visible') }
    elseif kind == 'blood' then
        return { label = Lang:t('info.blood'), type = 'blood', street = streetName, dnalabel = Police.DnaHash(e.dna), bloodtype = e.bloodtype }
    end
    return { label = Lang:t('info.fingerprint'), type = 'fingerprint', street = streetName, fingerprint = e.fingerprint }
end

--- Bags evidence `id` of `kind` for officer `src`. The street name is the only thing taken from the
--- client (the server has no street names); it's a label and is cleaned.
function Police.PickUpEvidence(src, kind, id, streetName)
    if not Evidence[kind] or not Police.Officer(src) or not Police.RateLimit(src, 'pickup', 0.5) then return false end
    local e = Evidence[kind][tonumber(id)]
    if not e then return false end
    if Police.Distance(Police.Coords(src), e.coords) > Config.EvidenceDistance then return false end
    local inv = Police.Inventory()
    if not inv:RemoveItem(src, 'empty_evidence_bag', 1, false, 'vanta-policejob:evidence') then
        Police.Notify(src, 'error.have_evidence_bag', 'error')
        return false
    end
    if not inv:AddItem(src, 'filled_evidence_bag', 1, false, bagInfo(kind, e, street(streetName)), 'vanta-policejob:evidence') then
        inv:AddItem(src, 'empty_evidence_bag', 1, false, nil, 'vanta-policejob:evidence-refund')
        Police.Notify(src, 'error.no_room', 'error')
        return false
    end
    Police.ItemBox(src, 'filled_evidence_bag', 'add')
    remove(kind, tonumber(id))
    return true
end

-- qb-policejob's event names; the info the client sends is ignored except the street name
RegisterNetEvent('evidence:server:AddCasingToInventory', function(id, info)
    Police.PickUpEvidence(source, 'casing', id, type(info) == 'table' and info.street)
end)
RegisterNetEvent('evidence:server:AddBlooddropToInventory', function(id, info)
    Police.PickUpEvidence(source, 'blood', id, type(info) == 'table' and info.street)
end)
RegisterNetEvent('evidence:server:AddFingerprintToInventory', function(id, info)
    Police.PickUpEvidence(source, 'finger', id, type(info) == 'table' and info.street)
end)

-- ── Clearing an area (timed, police only, around the officer's real position) ──

local function clearAction(kind)
    return {
        check = function(src)
            if not Police.Officer(src) then return nil, 'not_allowed' end
            return { kind = kind }
        end,
        duration = function() return Config.ClearTime end,
        apply = function(src)
            local here = Police.Coords(src)
            for id, e in pairs(Evidence[kind]) do
                if Police.Distance(here, e.coords) <= Config.ClearEvidenceRadius then remove(kind, id) end
            end
            Police.Notify(src, kind == 'casing' and 'success.bullet_casing_removed' or 'success.blood_clear', 'success')
        end,
    }
end
Police.Actions.clearCasings = clearAction('casing')
Police.Actions.clearBlood = clearAction('blood')

-- ── Status signs ───────────────────────────────────────────────────────────

-- The player's own client reports its status (drugs, alcohol...); only known ids, with a capped time
RegisterNetEvent('evidence:server:UpdateStatus', function(data)
    local src = source
    if type(data) ~= 'table' or not Police.RateLimit(src, 'status', 1) then return end
    local mine = {}
    for id, entry in pairs(data) do
        local seconds = type(entry) == 'table' and tonumber(entry.time) or nil
        if StatusIds[id] and seconds and seconds > 0 then mine[id] = now() + math.min(seconds, 600) * 1000 end
    end
    local old = status[src]
    if old and old.gunpowder and old.gunpowder > now() then mine.gunpowder = math.max(mine.gunpowder or 0, old.gunpowder) end
    status[src] = mine
end)

-- An officer checks the person next to them
Core.Functions.CreateCallback('police:GetPlayerStatus', function(source, cb, playerId)
    if not Police.IsCop(Core.Functions.GetPlayer(source), true) then return cb({}) end
    local T, target = Police.Near(source, playerId, 5.0)
    if not T then return cb({}) end
    local list = {}
    for id, expires in pairs(status[target] or {}) do
        if expires > now() then list[#list + 1] = Lang:t('evidence.' .. id) end
    end
    cb(list)
end)

local previousDropped = Police.OnDropped
function Police.OnDropped(src)
    if previousDropped then previousDropped(src) end
    status[src] = nil
end
