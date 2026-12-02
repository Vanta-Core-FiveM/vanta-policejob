-- Interactions between players: cuffing, escorting and carrying, vehicles, searching, seizing cash and
-- licenses, robbing, jail, fines and DNA. The cuff state lives here (metadata 'ishandcuffed'), so a
-- client can't uncuff itself; each action checks who asks, the distance and the other person's state.

local cuffs = {}    -- [target] = { soft = bool, by = src }
local escorts = {}  -- [target] = { by = src, carry = bool }
local searches = {} -- [officer] = target (an open search, closed when they walk apart)

-- ── Cuffs ──────────────────────────────────────────────────────────────────

--- Cuffs or uncuffs a player (the only place the cuff state changes).
function Police.SetCuffed(target, state, by, soft)
    local T = Core.Functions.GetPlayer(target)
    if not T then return end
    T.Functions.SetMetaData('ishandcuffed', state == true)
    if state then
        cuffs[target] = { soft = soft == true, by = by }
    else
        cuffs[target] = nil
        Police.ReleaseEscort(target)
    end
    TriggerClientEvent('vanta-policejob:client:SetCuffed', target, state == true, by, soft == true)
end

local function cuffer(target) return cuffs[target] and cuffs[target].by end

RegisterNetEvent('police:server:CuffPlayer', function(playerId, isSoftcuff)
    local src = source
    local P = Core.Functions.GetPlayer(src)
    if not P or not Police.CanAct(src) or not Police.RateLimit(src, 'cuff', 2) then return end
    local T, target = Police.Near(src, playerId, Config.InteractDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    if Police.InVehicle(src) or Police.InVehicle(target) then return Police.Notify(src, 'error.vehicle_cuff', 'error') end

    local cop = Police.IsCop(P, true)
    local hasCuffs = Police.Inventory():HasItem(src, Config.HandCuffItem, 1)

    if Police.IsCuffed(target) then
        -- uncuff: police, whoever put them on, or anyone with cuffs once that person is gone
        local by = cuffer(target)
        if not (cop or by == src or (hasCuffs and (not by or not Core.Functions.GetPlayer(by)))) then
            return Police.Notify(src, 'error.cant_uncuff', 'error')
        end
        TriggerClientEvent('police:client:CuffAnimation', src)
        Police.SetCuffed(target, false, src)
        return Police.Notify(target, 'success.uncuffed', 'success')
    end

    if cop then
        if not isSoftcuff and not hasCuffs then return Police.Notify(src, 'error.no_cuff', 'error') end
    else
        if not Config.CiviliansCanCuff or not hasCuffs then return Police.Notify(src, 'error.no_cuff', 'error') end
        if not (Police.HandsUp(target) or Police.IsDown(target)) then return Police.Notify(src, 'error.not_handsup', 'error') end
        isSoftcuff = true
    end
    TriggerClientEvent('police:client:CuffAnimation', src)
    Police.SetCuffed(target, true, src, isSoftcuff == true)
end)

-- Released on respawn at the hospital (vanta-ambulancejob raises this on the server)
AddEventHandler('police:server:UnCuffOnRespawn', function(src)
    src = tonumber(src)
    if src and Police.IsCuffed(src) then Police.SetCuffed(src, false) end
    if src then Police.ReleaseEscort(src) end
end)

-- After a relog the client asks how it's cuffed (the metadata kept it cuffed)
Core.Functions.CreateCallback('vanta-policejob:server:CuffState', function(source, cb)
    cb(Police.IsCuffed(source), cuffs[source] and cuffs[source].soft or false)
end)

-- ── Escorting and carrying ─────────────────────────────────────────────────

function Police.EscortedBy(target) return escorts[target] and escorts[target].by end

local function escorting(src)
    for target, e in pairs(escorts) do
        if e.by == src then return target end
    end
end

function Police.ReleaseEscort(target)
    local e = escorts[target]
    if not e then return end
    escorts[target] = nil
    TriggerClientEvent('police:client:DeEscort', target)
    if e.carry then TriggerClientEvent('vanta-policejob:client:SetCarrying', e.by, false) end
end

local function escort(src, playerId, carry)
    if not Police.CanAct(src) or not Police.RateLimit(src, 'escort', 1) then return end
    local T, target = Police.Near(src, playerId, Config.InteractDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    local e = escorts[target]
    if e then
        if e.by ~= src then return Police.Notify(src, 'error.already_escorted', 'error') end
        return Police.ReleaseEscort(target)
    end
    if escorting(src) then return Police.Notify(src, 'error.already_escorting', 'error') end
    if not Police.Restrained(target, { cuffed = true, down = true }) then return Police.Notify(src, 'error.not_cuffed_dead', 'error') end
    if Police.InVehicle(target) or Police.InVehicle(src) then return end
    escorts[target] = { by = src, carry = carry }
    if carry then
        TriggerClientEvent('police:client:GetKidnappedTarget', target, src)
        TriggerClientEvent('vanta-policejob:client:SetCarrying', src, true)
    else
        TriggerClientEvent('police:client:GetEscorted', target, src)
    end
end

RegisterNetEvent('police:server:EscortPlayer', function(playerId) escort(source, playerId, false) end)
RegisterNetEvent('police:server:KidnapPlayer', function(playerId) escort(source, playerId, true) end)

-- ── Vehicles ───────────────────────────────────────────────────────────────

--- The vehicle closest to `src` within `maxDist`.
function Police.ClosestVehicle(src, maxDist)
    local here = Police.Coords(src)
    local best, bestDist
    for _, veh in ipairs(GetAllVehicles()) do
        local d = Police.Distance(here, GetEntityCoords(veh))
        if d <= maxDist and (not bestDist or d < bestDist) then best, bestDist = veh, d end
    end
    return best
end

RegisterNetEvent('police:server:PutPlayerInVehicle', function(playerId)
    local src = source
    if not Police.CanAct(src) or not Police.RateLimit(src, 'vehicle', 1) then return end
    local T, target = Police.Near(src, playerId, Config.VehicleDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    if not Police.Restrained(target, { cuffed = true, down = true }) then return Police.Notify(src, 'error.not_cuffed_dead', 'error') end
    if Police.InVehicle(target) then return end
    local veh = Police.ClosestVehicle(src, Config.VehicleDistance)
    if not veh then return Police.Notify(src, 'error.no_vehicle', 'error') end
    Police.ReleaseEscort(target)
    TriggerClientEvent('police:client:PutInVehicle', target, NetworkGetNetworkIdFromEntity(veh))
end)

RegisterNetEvent('police:server:SetPlayerOutVehicle', function(playerId)
    local src = source
    if not Police.CanAct(src) or not Police.RateLimit(src, 'vehicle', 1) then return end
    local T, target = Police.Near(src, playerId, Config.VehicleDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    if not Police.Restrained(target, { cuffed = true, down = true }) then return Police.Notify(src, 'error.not_cuffed_dead', 'error') end
    if not Police.InVehicle(target) then return end
    TriggerClientEvent('police:client:SetOutVehicle', target)
end)

-- ── Searching and seizing ──────────────────────────────────────────────────

local function searchable(target) return Police.Restrained(target, Config.SearchStates) end

--- The person an officer asked about (or the closest one), if close enough and searchable.
local function suspect(src, playerId)
    local T, target
    if playerId then T, target = Police.Near(src, playerId, Config.InteractDistance)
    else T, target = Police.Closest(src, Config.InteractDistance) end
    if not T then return nil, 'none_nearby' end
    if not searchable(target) then return nil, 'not_searchable' end
    return T, target
end

RegisterNetEvent('police:server:SearchPlayer', function(playerId)
    local src = source
    if not Police.Officer(src) or not Police.RateLimit(src, 'search', 3) then return end
    local T, target = suspect(src, playerId)
    if not T then return Police.Notify(src, 'error.' .. target, 'error') end
    searches[src] = target
    Police.Notify(src, 'info.cash_found', 'primary', { cash = T.PlayerData.money['cash'] or 0 })
    Police.Notify(target, 'info.being_searched', 'primary')
    Police.Inventory():OpenInventoryById(src, target)
end)

RegisterNetEvent('police:server:SeizeCash', function(playerId)
    local src = source
    if not Police.Officer(src) or not Police.RateLimit(src, 'seize', 3) then return end
    local T, target = suspect(src, playerId)
    if not T then return Police.Notify(src, 'error.' .. target, 'error') end
    local cash = math.floor(tonumber(T.PlayerData.money['cash']) or 0)
    if cash <= 0 then return Police.Notify(src, 'error.no_cash', 'error') end
    if not T.Functions.RemoveMoney('cash', cash, 'police-cash-seized') then return end
    if not Police.Inventory():AddItem(src, 'moneybag', 1, false, { cash = cash }, 'vanta-policejob:SeizeCash') then
        T.Functions.AddMoney('cash', cash, 'police-cash-seize-failed') -- no room: give it back
        return Police.Notify(src, 'error.no_room', 'error')
    end
    Police.ItemBox(src, 'moneybag', 'add')
    Police.Notify(target, 'info.cash_confiscated', 'primary')
end)

RegisterNetEvent('police:server:SeizeDriverLicense', function(playerId)
    local src = source
    if not Police.Officer(src) or not Police.RateLimit(src, 'license', 3) then return end
    local T, target = Police.Near(src, playerId, Config.InteractDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    local licences = T.PlayerData.metadata['licences'] or {}
    if not licences['driver'] then return Police.Notify(src, 'error.no_driver_license', 'error') end
    local changed = {}
    for k, v in pairs(licences) do changed[k] = v end -- keep the other licenses (qb-policejob dropped the weapon license)
    changed['driver'] = false
    T.Functions.SetMetaData('licences', changed)
    Police.Notify(target, 'info.driving_license_confiscated', 'primary')
    Police.Notify(src, 'success.license_seized', 'success')
end)

-- Closes a search when the officer and the person move apart; drops escorts that came apart
CreateThread(function()
    while true do
        Wait(1000)
        for officer, target in pairs(searches) do
            if Police.Distance(Police.Coords(officer), Police.Coords(target)) > Config.InteractDistance + 2.5 then
                searches[officer] = nil
                pcall(function() Police.Inventory():CloseInventory(officer, 'otherplayer-' .. target) end)
            end
        end
        for target, e in pairs(escorts) do
            if Police.Distance(Police.Coords(e.by), Police.Coords(target)) > 10.0 then Police.ReleaseEscort(target) end
        end
    end
end)

-- ── Robbing (anyone; the person must have their hands up, be cuffed or be down) ──

Police.Actions.rob = {
    check = function(src, args)
        if not Police.CanAct(src) then return nil, 'not_allowed' end
        local T, target = Police.Near(src, args.target, Config.InteractDistance)
        if not T then return nil, 'none_nearby' end
        if not Police.Restrained(target, { cuffed = true, handsup = true, down = true }) then return nil, 'not_robbable' end
        return { target = target }
    end,
    duration = function() return math.random(Config.RobTime[1], Config.RobTime[2]) end,
    apply = function(src, data)
        local P, T = Core.Functions.GetPlayer(src), Core.Functions.GetPlayer(data.target)
        local cash = math.floor(tonumber(T.PlayerData.money['cash']) or 0)
        if cash > 0 and T.Functions.RemoveMoney('cash', cash, 'police-player-robbed') then
            P.Functions.AddMoney('cash', cash, 'police-player-robbed')
        end
        Police.Notify(data.target, 'info.cash_robbed', 'primary', { money = cash })
        Police.Notify(src, 'info.stolen_money', 'primary', { stolen = cash })
        Police.Inventory():OpenInventoryById(src, data.target)
    end,
}

-- ── Jail ───────────────────────────────────────────────────────────────────

--- Sends `target` to prison for `minutes` through vanta-prison (it takes the items, teleports and counts
--- the time on its server). The caller has already checked the officer and the distance.
function Police.Jail(officer, target, minutes)
    local T = Core.Functions.GetPlayer(target)
    if not T then return false end
    if GetResourceState('vanta-prison') ~= 'started' then
        Police.Notify(officer, 'error.no_prison', 'error')
        return false
    end
    if Police.IsCuffed(target) then Police.SetCuffed(target, false, officer) end
    Police.ReleaseEscort(target)
    local ok, jailed = pcall(function() return exports['vanta-prison']:Jail(target, minutes, officer) end)
    if not ok or jailed == false then return false end
    local date = os.date('*t')
    if date.day == 31 then date.day = 30 end
    T.Functions.SetMetaData('criminalrecord', { hasRecord = true, date = date })
    return true
end

RegisterNetEvent('police:server:JailPlayer', function(playerId, time)
    local src = source
    if not Police.Officer(src) or not Police.RateLimit(src, 'jail', 3) then return end
    local T, target = Police.Near(src, playerId, Config.InteractDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    local minutes = math.tointeger(tonumber(time))
    if not minutes or minutes < 1 or minutes > Config.MaxJailTime then
        return Police.Notify(src, 'error.time_range', 'error', { max = Config.MaxJailTime })
    end
    if Config.JailNeedsCuffs and not Police.IsCuffed(target) then return Police.Notify(src, 'error.not_cuffed', 'error') end
    if Police.Jail(src, target, minutes) then Police.Notify(src, 'info.sent_jail_for', 'primary', { time = minutes }) end
end)

-- ── Fines (sent through vanta-banking; /fine itself lives there) ───────────

RegisterNetEvent('police:server:BillPlayer', function(playerId, price)
    local src = source
    local P = Police.Officer(src)
    if not P or not Police.RateLimit(src, 'bill', 5) then return end
    local T = Police.Near(src, playerId, Config.InteractDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    local amount = math.tointeger(tonumber(price))
    if not amount or amount < 1 or amount > Config.MaxFine then return Police.Notify(src, 'error.amount_range', 'error', { max = Config.MaxFine }) end
    if GetResourceState('vanta-banking') ~= 'started' then return Police.Notify(src, 'error.no_banking', 'error') end
    local id = exports['vanta-banking']:CreateInvoice({
        kind = 'fine', senderType = 'job', sender = Config.FineAccount,
        senderName = P.PlayerData.job.label or P.PlayerData.job.name,
        recipient = T.PlayerData.citizenid, amount = amount, reason = Lang:t('info.fine_reason'),
    })
    if id then Police.Notify(src, 'info.fine_issued', 'success') end
end)

-- ── DNA ────────────────────────────────────────────────────────────────────

function Police.DnaHash(s)
    return (tostring(s):gsub('.', function(c) return ('%02x'):format(c:byte()) end))
end

function Police.TakeDna(src, playerId)
    if not Police.Officer(src) or not Police.RateLimit(src, 'dna', 3) then return end
    local T = Police.Near(src, playerId, Config.InteractDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    local inv = Police.Inventory()
    if not inv:RemoveItem(src, 'empty_evidence_bag', 1, false, 'vanta-policejob:takedna') then
        return Police.Notify(src, 'error.have_evidence_bag', 'error')
    end
    local info = { label = Lang:t('info.dna_sample'), type = 'dna', dnalabel = Police.DnaHash(T.PlayerData.citizenid) }
    if not inv:AddItem(src, 'filled_evidence_bag', 1, false, info, 'vanta-policejob:takedna') then
        inv:AddItem(src, 'empty_evidence_bag', 1, false, nil, 'vanta-policejob:takedna-refund')
        return Police.Notify(src, 'error.no_room', 'error')
    end
    Police.ItemBox(src, 'filled_evidence_bag', 'add')
end

-- ── Cleanup ────────────────────────────────────────────────────────────────

local previousDropped = Police.OnDropped
function Police.OnDropped(src)
    if previousDropped then previousDropped(src) end
    searches[src] = nil
    Police.ReleaseEscort(src)
    local target = escorting(src)
    if target then Police.ReleaseEscort(target) end
    -- the cuffs stay on (in the metadata): logging out doesn't get you out of them
    cuffs[src] = nil
end
