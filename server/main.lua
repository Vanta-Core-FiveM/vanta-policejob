-- vanta-policejob server: shared checks, duty, alerts, the cop count and duty blips, the station (locker,
-- trash, evidence lockers, armory, fingerprint scanner), anklets, items and timed actions.
-- Clients only ask. For every action the server checks the job, duty, grade, distance (from the real ped
-- positions), the other person's state (cuffed, hands up, down) and a rate limit.

Core = exports['vanta-core']:GetCoreObject()
AddEventHandler('Vanta:Server:UpdateObject', function() Core = exports['vanta-core']:GetCoreObject() end)

Police = {}

local function now() return GetGameTimer() end
Police.Now = now

function Police.Inventory()
    local name = Core.Config.Integrations and Core.Config.Integrations.Inventory or 'vanta-inventory'
    return exports[name], name
end

function Police.Notify(src, key, kind, subs)
    if src and src > 0 then TriggerClientEvent('Vanta:Notify', src, Lang:t(key, subs), kind or 'primary') end
end

function Police.ItemBox(src, name, kind)
    local item = Core.Shared.Items[name]
    local _, inv = Police.Inventory()
    if item then TriggerClientEvent(inv .. ':client:ItemBox', src, item, kind) end
end

--- Text from a player (or another resource) made safe to show: no markup, no control characters, short.
function Police.Clean(text, maxLength)
    if type(text) ~= 'string' and type(text) ~= 'number' then return nil end
    text = tostring(text):gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' then return nil end
    return text:sub(1, maxLength or Config.MaxAlertLength)
end

function Police.Coords(src)
    local ped = src and GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

function Police.Distance(a, b)
    if not a or not b then return math.huge end
    return #(vector3(a.x, a.y, a.z) - vector3(b.x, b.y, b.z))
end

function Police.InVehicle(src)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= 0
end

-- ── Who is police ──────────────────────────────────────────────────────────

function Police.IsCop(P, needDuty)
    local job = P and P.PlayerData.job
    return job ~= nil and Config.Jobs[job.name] == true and (not needDuty or job.onduty == true)
end

function Police.Grade(P)
    local grade = P and P.PlayerData.job.grade
    return tonumber(type(grade) == 'table' and grade.level or grade) or 0
end

function Police.IsEms(P)
    local job = P and P.PlayerData.job
    return job ~= nil and (job.name == 'ambulance' or job.type == 'ems') and job.onduty == true
end

local lastAction = {}
--- false when `src` did `kind` less than `seconds` ago.
function Police.RateLimit(src, kind, seconds)
    local t = lastAction[src] or {}
    if t[kind] and now() - t[kind] < seconds * 1000 then return false end
    t[kind] = now()
    lastAction[src] = t
    return true
end

-- ── The other person's state (all from server data) ────────────────────────

function Police.IsCuffed(src)
    local P = Core.Functions.GetPlayer(src)
    return P ~= nil and P.PlayerData.metadata.ishandcuffed == true
end

function Police.IsDown(src)
    if GetResourceState('vanta-ambulancejob') == 'started' then
        local ok, down = pcall(function() return exports['vanta-ambulancejob']:IsDown(src) end)
        if ok then return down == true end
    end
    local P = Core.Functions.GetPlayer(src)
    local meta = P and P.PlayerData.metadata or {}
    return meta.isdead == true or meta.inlaststand == true
end

-- Hands up comes from the person's own client (vanta-smallresources' /handsup, mirrored into their
-- state bag). Lying about it can only make yourself easier to search, so it's safe to trust.
function Police.HandsUp(src)
    local bag = Player(src)
    return bag ~= nil and bag.state ~= nil and bag.state.handsup == true
end

--- Whether `target` is in one of the given states ({ cuffed = true, handsup = true, down = true }).
function Police.Restrained(target, states)
    states = states or { cuffed = true, down = true }
    return (states.cuffed and Police.IsCuffed(target)) or (states.down and Police.IsDown(target))
        or (states.handsup and Police.HandsUp(target)) or false
end

--- Whether `src` can act at all (not cuffed, down or being escorted).
function Police.CanAct(src)
    return Core.Functions.GetPlayer(src) ~= nil and not Police.IsCuffed(src) and not Police.IsDown(src)
        and not (Police.EscortedBy and Police.EscortedBy(src))
end

--- The on-duty officer behind `src`, or nil (with a message).
function Police.Officer(src, minGrade)
    local P = Core.Functions.GetPlayer(src)
    if not Police.IsCop(P, true) then
        Police.Notify(src, 'error.on_duty_police_only', 'error')
        return nil
    end
    if minGrade and Police.Grade(P) < minGrade then
        Police.Notify(src, 'error.rank', 'error')
        return nil
    end
    if not Police.CanAct(src) then return nil end
    return P
end

--- The player `target` if they're online, not `src`, and within `maxDist` of `src`.
function Police.Near(src, target, maxDist)
    target = tonumber(target)
    if not target or target == src then return nil end
    local T = Core.Functions.GetPlayer(target)
    if not T then return nil end
    if Police.Distance(Police.Coords(src), Police.Coords(target)) > maxDist then return nil end
    return T, target
end

--- The closest other player to `src` within `maxDist`, as (Player, source).
function Police.Closest(src, maxDist)
    local here = Police.Coords(src)
    local best, bestDist
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= src and Core.Functions.GetPlayer(id) then
            local d = Police.Distance(here, Police.Coords(id))
            if d <= maxDist and (not bestDist or d < bestDist) then best, bestDist = id, d end
        end
    end
    if best then return Core.Functions.GetPlayer(best), best end
end

--- Index of the first spot in `list` within `maxDist` of `src`.
function Police.NearSpot(src, list, maxDist)
    local here = Police.Coords(src)
    for i, spot in ipairs(list or {}) do
        if Police.Distance(here, spot) <= maxDist then return i end
    end
end

-- ── Cops on duty, the count and duty blips ─────────────────────────────────

function Police.OnDutyCops()
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local P = Core.Functions.GetPlayer(tonumber(id))
        if Police.IsCop(P, true) then list[#list + 1] = P.PlayerData.source end
    end
    return list
end

function Police.CopCount() return #Police.OnDutyCops() end

local lastCount = -1
function Police.BroadcastCount()
    local count = Police.CopCount()
    if count ~= lastCount then
        lastCount = count
        TriggerClientEvent('police:SetCopCount', -1, count)
    end
end

-- Blips of on-duty police and EMS go only to on-duty police and EMS (qb-policejob sent everyone's
-- position to every player on the server).
function Police.UpdateBlips()
    local units, viewers = {}, {}
    for _, id in ipairs(GetPlayers()) do
        local P = Core.Functions.GetPlayer(tonumber(id))
        if P and (Police.IsCop(P, true) or Police.IsEms(P)) then
            local src = P.PlayerData.source
            local coords = Police.Coords(src)
            if coords then
                units[#units + 1] = {
                    source = src,
                    label = Police.Clean(P.PlayerData.metadata.callsign, 16) or '',
                    job = P.PlayerData.job.name,
                    location = { x = coords.x, y = coords.y, z = coords.z, w = GetEntityHeading(GetPlayerPed(src)) },
                }
                viewers[#viewers + 1] = src
            end
        end
    end
    for _, src in ipairs(viewers) do TriggerClientEvent('police:client:UpdateBlips', src, units) end
end

CreateThread(function()
    while true do
        Wait(5000)
        Police.UpdateBlips()
        Police.BroadcastCount()
    end
end)

AddEventHandler('Vanta:Server:SetDuty', function() SetTimeout(500, Police.BroadcastCount) end)

Core.Functions.CreateCallback('police:GetCops', function(_, cb) cb(Police.CopCount()) end)

Core.Functions.CreateCallback('police:server:IsPoliceForcePresent', function(_, cb)
    for _, src in ipairs(Police.OnDutyCops()) do
        if Police.Grade(Core.Functions.GetPlayer(src)) >= 2 then return cb(true) end
    end
    cb(false)
end)

-- Only police and EMS see who is on duty
Core.Functions.CreateCallback('police:GetDutyPlayers', function(source, cb)
    local P = Core.Functions.GetPlayer(source)
    if not (Police.IsCop(P, true) or Police.IsEms(P)) then return cb({}) end
    local list = {}
    for _, src in ipairs(Police.OnDutyCops()) do
        local Cop = Core.Functions.GetPlayer(src)
        list[#list + 1] = { source = src, label = Police.Clean(Cop.PlayerData.metadata.callsign, 16) or '', job = Cop.PlayerData.job.name }
    end
    cb(list)
end)

-- Was used by the client to check a person before robbing them; now only answers for someone close by
Core.Functions.CreateCallback('police:server:isPlayerDead', function(source, cb, playerId)
    if not Police.Near(source, playerId, 5.0) then return cb(false) end
    cb(Police.IsDown(tonumber(playerId)))
end)

-- Whether the caller's own weapon has a suppressor (asked about the caller only)
Core.Functions.CreateCallback('police:IsSilencedWeapon', function(source, cb, weapon)
    local info = Core.Shared.Weapons[tonumber(weapon) or weapon]
    if not info then return cb(false) end
    local ok, item = pcall(function() return Police.Inventory():GetItemByName(source, info.name) end)
    local attachments = ok and item and type(item.info) == 'table' and item.info.attachments or {}
    for _, a in pairs(attachments) do
        if type(a) == 'table' and type(a.component) == 'string' and a.component:find('_SUPP') then return cb(true) end
    end
    cb(false)
end)

-- ── Alerts ─────────────────────────────────────────────────────────────────

--- Sends an alert (blip + notification) to every on-duty officer.
function Police.Alert(coords, text, title)
    if not coords then return end
    coords = vector3(coords.x, coords.y, coords.z)
    for _, cop in ipairs(Police.OnDutyCops()) do
        TriggerClientEvent('police:client:policeAlert', cop, coords, text, title)
    end
end

-- Other resources raise alerts from their server code:
--   TriggerEvent('vanta-policejob:server:Alert', src, message, coords)
-- A local event (never registered as a net event, so clients can't send it). coords are optional
-- (the player's position is used); the same player can only cause one every few seconds.
AddEventHandler('vanta-policejob:server:Alert', function(src, message, coords)
    src = tonumber(src)
    local text = Police.Clean(message) or Lang:t('info.new_call')
    if src and src > 0 then
        if not Police.RateLimit(src, 'serverAlert', Config.ServerAlertCooldown) then return end
        coords = coords or Police.Coords(src)
    end
    if type(coords) ~= 'table' and type(coords) ~= 'vector3' and type(coords) ~= 'vector4' then return end
    Police.Alert(coords, text)
end)

-- qb-policejob's alert event, kept for resources that send it from a client: rate limited, and the
-- position is the sender's real one (never one the client names).
RegisterNetEvent('police:server:policeAlert', function(text)
    local src = source
    if not Core.Functions.GetPlayer(src) then return end
    if not Police.RateLimit(src, 'alert', Config.AlertCooldown) then return end
    Police.Alert(Police.Coords(src), Police.Clean(text) or Lang:t('commands.civilian_call'))
end)

-- Panic button: only officers; the text is made here
RegisterNetEvent('vanta-policejob:server:Panic', function()
    local src = source
    local P = Core.Functions.GetPlayer(src)
    if not Police.IsCop(P, true) or not Police.RateLimit(src, 'alert', Config.AlertCooldown) then return end
    local coords = Police.Coords(src)
    local text = Lang:t('info.officer_down', { lastname = Police.Clean(P.PlayerData.charinfo.lastname, 30) or '', callsign = Police.Clean(P.PlayerData.metadata.callsign, 16) or '' })
    Police.Alert(coords, text)
    for _, id in ipairs(GetPlayers()) do
        local E = Core.Functions.GetPlayer(tonumber(id))
        if Police.IsEms(E) then TriggerClientEvent('hospital:client:ambulanceAlert', E.PlayerData.source, coords, text) end
    end
end)

-- ── Duty ───────────────────────────────────────────────────────────────────

RegisterNetEvent('vanta-policejob:server:ToggleDuty', function()
    local src = source
    local P = Core.Functions.GetPlayer(src)
    if not Police.IsCop(P, false) or not Police.RateLimit(src, 'duty', 2) then return end
    if not Police.NearSpot(src, Config.Locations['duty'], Config.LocationDistance) then return end
    local duty = not P.PlayerData.job.onduty
    P.Functions.SetJobDuty(duty)
    Police.Notify(src, duty and 'info.now_on_duty' or 'info.now_off_duty', 'primary')
    TriggerEvent('Vanta:Server:SetDuty', src, duty)
    TriggerClientEvent('Vanta:Client:SetDuty', src, duty)
end)

-- ── Station: locker, trash, evidence lockers ───────────────────────────────

RegisterNetEvent('qb-policejob:server:stash', function()
    local src = source
    local P = Police.Officer(src)
    if not P or not Police.NearSpot(src, Config.Locations['stash'], Config.LocationDistance) then return end
    Police.Inventory():OpenInventory(src, 'policestash_' .. P.PlayerData.citizenid)
end)

RegisterNetEvent('qb-policejob:server:trash', function()
    local src = source
    if not Police.Officer(src) or not Police.NearSpot(src, Config.Locations['trash'], Config.LocationDistance) then return end
    Police.Inventory():OpenInventory(src, 'policetrash', { maxweight = 4000000, slots = 300 })
end)

-- The client sends the drawer number; the stash name is made here (qb-policejob opened any stash
-- name a client sent, so any officer could open anyone's stash)
RegisterNetEvent('qb-policejob:server:evidence', function(drawer)
    local src = source
    if not Police.Officer(src) then return end
    local locker = Police.NearSpot(src, Config.Locations['evidence'], Config.LocationDistance)
    drawer = math.tointeger(tonumber(drawer))
    if not locker or not drawer or drawer < 1 or drawer > Config.EvidenceDrawers then return end
    Police.Inventory():OpenInventory(src, ('%d | Drawer %d'):format(locker, drawer), { maxweight = 4000000, slots = 500 })
end)

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    -- the trash is emptied on every start
    pcall(function() Police.Inventory():ClearStash('policetrash') end)
    if MySQL then MySQL.query("DELETE FROM inventories WHERE identifier = 'policetrash'") end
end)

-- ── Armory: a vanta-inventory shop per armory and grade; purchases are checked by a hook ──

local ARMORY = 'policearmory_'
local armoryHook

local function armoryShopName(spot, grade) return ('%s%d_%d'):format(ARMORY, spot, grade) end

local function whitelisted(P)
    if not next(Config.ArmoryWhitelist) then return true end
    for _, cid in ipairs(Config.ArmoryWhitelist) do
        if cid == P.PlayerData.citizenid then return true end
    end
    return false
end

local function maxGrade()
    local top = 0
    for _, item in ipairs(Config.Armory) do top = math.max(top, item.grade or 0) end
    return top
end

--- Whether `src` may buy from the armory shop called `shopName` right now.
function Police.CanUseArmory(src, shopName)
    local spot, grade = tostring(shopName):match('^' .. ARMORY .. '(%d+)_(%d+)$')
    if not spot then return true end -- not ours
    local P = Core.Functions.GetPlayer(tonumber(src))
    if not Police.IsCop(P, true) or not whitelisted(P) then return false end
    if Police.Grade(P) < tonumber(grade) then return false end
    local where = Config.Locations['armory'][tonumber(spot)]
    return where ~= nil and Police.Distance(Police.Coords(tonumber(src)), where) <= Config.LocationDistance
end

local function setupArmory()
    local inv = Police.Inventory()
    for spot, coords in ipairs(Config.Locations['armory']) do
        for grade = 0, maxGrade() do
            local items = {}
            for _, item in ipairs(Config.Armory) do
                if (item.grade or 0) <= grade then
                    items[#items + 1] = { name = item.name, price = item.price or 0, amount = item.amount or 100, info = item.info }
                end
            end
            pcall(function() inv:CreateShop({ name = armoryShopName(spot, grade), label = Lang:t('menu.pol_armory'), coords = coords, items = items }) end)
        end
    end
    pcall(function()
        -- vanta-inventory calls hooks as fn(shopType, data)
        armoryHook = inv:AddHook('ItemBought', function(shopType, data)
            if type(shopType) == 'table' and data == nil then data = shopType end -- older inventories pass only the data
            if type(data) ~= 'table' or type(data.shop) ~= 'table' then return end
            if not Police.CanUseArmory(data.toId, data.shop.name) then return false end
        end)
    end)
end
Police.SetupArmory = setupArmory

CreateThread(function()
    local _, name = Police.Inventory()
    while GetResourceState(name) ~= 'started' do Wait(500) end
    setupArmory()
end)

AddEventHandler('onResourceStart', function(resource)
    local _, name = Police.Inventory()
    if resource == name then SetTimeout(1000, setupArmory) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and armoryHook then
        pcall(function() Police.Inventory():RemoveHook('ItemBought', armoryHook) end)
    end
end)

RegisterNetEvent('vanta-policejob:server:OpenArmory', function()
    local src = source
    local P = Police.Officer(src)
    if not P then return end
    local spot = Police.NearSpot(src, Config.Locations['armory'], Config.LocationDistance)
    if not spot then return end
    if not whitelisted(P) then return Police.Notify(src, 'error.not_whitelisted', 'error') end
    local grade = math.min(Police.Grade(P), maxGrade())
    Police.Inventory():OpenShop(src, armoryShopName(spot, grade))
end)

-- ── Fingerprint scanner ────────────────────────────────────────────────────

local scans = {} -- [officer] = { target, at }

local function scanOf(src)
    for officer, scan in pairs(scans) do
        if (officer == src or scan.target == src) and now() - scan.at < 120000 then return officer, scan.target end
    end
end

-- An officer at the scanner starts a scan of the person next to them
RegisterNetEvent('police:server:showFingerprint', function(playerId)
    local src = source
    if not Police.Officer(src) or not Police.RateLimit(src, 'fingerprint', 3) then return end
    if not Police.NearSpot(src, Config.Locations['fingerprint'], Config.LocationDistance) then return end
    local T, target = Police.Near(src, playerId, Config.InteractDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    scans[src] = { target = target, at = now() }
    TriggerClientEvent('police:client:showFingerprint', target, src)
    TriggerClientEvent('police:client:showFingerprint', src, target)
end)

-- Either of them presses the pad: the result is the scanned person's real fingerprint
RegisterNetEvent('police:server:showFingerprintId', function()
    local src = source
    local officer, target = scanOf(src)
    if not officer or not Police.RateLimit(src, 'fingerprintId', 1) then return end
    if Police.Distance(Police.Coords(officer), Police.Coords(target)) > Config.InteractDistance + 1.0 then return end
    local T = Core.Functions.GetPlayer(target)
    if not T then return end
    local fid = T.PlayerData.metadata.fingerprint
    TriggerClientEvent('police:client:showFingerprintId', officer, fid)
    TriggerClientEvent('police:client:showFingerprintId', target, fid)
    scans[officer] = nil
end)

-- ── Ankle trackers ─────────────────────────────────────────────────────────

RegisterNetEvent('police:server:SetTracker', function(targetId)
    local src = source
    if not Police.Officer(src) or not Police.RateLimit(src, 'anklet', 2) then return end
    local T, target = Police.Near(src, targetId, Config.InteractDistance)
    if not T then return Police.Notify(src, 'error.none_nearby', 'error') end
    if Config.AnkletNeedsCuffs and not Police.IsCuffed(target) then return Police.Notify(src, 'error.not_cuffed', 'error') end
    local name = { firstname = T.PlayerData.charinfo.firstname, lastname = T.PlayerData.charinfo.lastname }
    local on = not T.PlayerData.metadata.tracker
    T.Functions.SetMetaData('tracker', on)
    Police.Notify(target, on and 'success.put_anklet' or 'success.anklet_taken_off', 'success')
    Police.Notify(src, on and 'success.put_anklet_on' or 'success.took_anklet_from', 'success', name)
    TriggerClientEvent('police:client:SetTracker', target, on)
end)

--- Marks the anklet wearer's real position (read here) on the officer's map.
function Police.TrackAnklet(src, citizenid)
    local T = Core.Functions.GetPlayerByCitizenId(tostring(citizenid or ''))
    if not T then return Police.Notify(src, 'error.not_online', 'error') end
    if not T.PlayerData.metadata.tracker then return Police.Notify(src, 'error.no_anklet', 'error') end
    local coords = Police.Coords(T.PlayerData.source)
    if not coords then return end
    local msg = Lang:t('info.target_location', { firstname = T.PlayerData.charinfo.firstname, lastname = T.PlayerData.charinfo.lastname })
    TriggerClientEvent('police:client:TrackerMessage', src, msg, vector3(coords.x, coords.y, coords.z))
end

-- ── Items ──────────────────────────────────────────────────────────────────

Core.Functions.CreateUseableItem(Config.HandCuffItem, function(source)
    TriggerClientEvent('police:client:CuffPlayerSoft', source)
end)

-- A money bag holds the cash seized into it (the amount was set by the server when it was filled)
Core.Functions.CreateUseableItem('moneybag', function(source, item)
    local P = Core.Functions.GetPlayer(source)
    if not P or type(item) ~= 'table' or type(item.info) ~= 'table' then return end
    local cash = math.floor(tonumber(item.info.cash) or 0)
    if cash <= 0 then return end
    if not Police.Inventory():RemoveItem(source, 'moneybag', 1, item.slot, 'vanta-policejob:moneybag') then return end
    P.Functions.AddMoney('cash', cash, 'vanta-policejob:moneybag')
end)

-- ── Timed actions (start here, progress bar on the client, finish here) ────
-- Each action: check(src, args) -> data or nil, errorKey (run at the start and again at the finish),
-- duration(data) -> ms, apply(src, data).

Police.Actions = {}
local pending = {}

Core.Functions.CreateCallback('vanta-policejob:server:Start', function(source, cb, kind, args)
    local action = Police.Actions[kind]
    if not action then return cb(nil) end
    if not Police.RateLimit(source, 'start', 1) then return cb({ error = 'slow_down' }) end
    args = type(args) == 'table' and args or {}
    local data, err = action.check(source, args)
    if not data then return cb({ error = err or 'not_allowed' }) end
    local duration = action.duration(data)
    pending[source] = { kind = kind, args = args, started = now(), duration = duration }
    cb({ duration = duration })
end)

RegisterNetEvent('vanta-policejob:server:Finish', function(kind, completed)
    local src = source
    local job = pending[src]
    pending[src] = nil
    if not job or job.kind ~= kind or completed ~= true then return end
    if now() - job.started < job.duration - 500 then return end
    local action = Police.Actions[kind]
    local data, err = action.check(src, job.args) -- still allowed after the wait?
    if not data then return Police.Notify(src, 'error.' .. (err or 'not_allowed'), 'error') end
    action.apply(src, data)
end)

-- ── Cleanup and exports ────────────────────────────────────────────────────

AddEventHandler('playerDropped', function()
    local src = source
    lastAction[src], pending[src], scans[src] = nil, nil, nil
    if Police.OnDropped then Police.OnDropped(src) end
end)

exports('GetCopCount', Police.CopCount)
exports('IsHandcuffed', function(src) return Police.IsCuffed(src) end)
-- other resources (vanta-radialmenu putting someone in a trunk) let go of an escort first
exports('ReleaseEscort', function(target) if Police.ReleaseEscort then Police.ReleaseEscort(tonumber(target)) end end)
exports('IsPolice', function(src, needDuty) return Police.IsCop(Core.Functions.GetPlayer(src), needDuty ~= false) end)
exports('Alert', function(coords, message) Police.Alert(coords, Police.Clean(message) or Lang:t('info.new_call')) end)
