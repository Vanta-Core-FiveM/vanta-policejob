-- Evidence on the client: reporting your own shots, the status signs other resources set on you, and for
-- on-duty police, showing casings, blood and fingerprints (aim a flashlight) and bagging them (G).
-- The server decides where evidence is, whose it is and who may pick it up.

local Casings, Blooddrops, Fingerprints = {}, {}, {}
local CurrentStatusList = {}

local StatusIds = {
    fight = true, widepupils = true, redeyes = true, weedsmell = true, gunpowder = true, chemicals = true,
    heavybreath = true, sweat = true, handbleed = true, confused = true, alcohol = true, heavyalcohol = true, agitated = true,
}

local NoCasing = {
    [`weapon_unarmed`] = true, [`weapon_snowball`] = true, [`weapon_stungun`] = true, [`weapon_petrolcan`] = true,
    [`weapon_hazardcan`] = true, [`weapon_fireextinguisher`] = true,
}

local function DrawText3D(x, y, z, text)
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(true)
    SetTextColour(255, 255, 255, 215)
    BeginTextCommandDisplayText('STRING')
    SetTextCentre(true)
    AddTextComponentSubstringPlayerName(text)
    SetDrawOrigin(x, y, z, 0)
    EndTextCommandDisplayText(0.0, 0.0)
    DrawRect(0.0, 0.0125, 0.017 + #text / 370, 0.03, 0, 0, 0, 75)
    ClearDrawOrigin()
end

local function dnaHash(s)
    return (tostring(s):gsub('.', function(c) return ('%02x'):format(c:byte()) end))
end

local function onGround(coords) return vector3(coords.x, coords.y, coords.z - 0.9) end

-- ── Status signs (set by other resources on this client) ───────────────────

RegisterNetEvent('evidence:client:SetStatus', function(statusId, time)
    if not StatusIds[statusId] then return end
    time = tonumber(time) or 0
    if time > 0 then
        if not CurrentStatusList[statusId] or CurrentStatusList[statusId].time < 20 then
            CurrentStatusList[statusId] = { time = time }
            Util.Notify(Lang:t('evidence.' .. statusId), 'error')
        end
    else
        CurrentStatusList[statusId] = nil
    end
    TriggerServerEvent('evidence:server:UpdateStatus', CurrentStatusList)
end)

CreateThread(function()
    while true do
        Wait(10000)
        if LocalPlayer.state.isLoggedIn and next(CurrentStatusList) then
            for id, s in pairs(CurrentStatusList) do
                s.time = s.time - 10
                if s.time <= 0 then CurrentStatusList[id] = nil end
            end
            TriggerServerEvent('evidence:server:UpdateStatus', CurrentStatusList)
        end
    end
end)

-- ── Shots (the server places the casing and adds gunpowder) ────────────────

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        if IsPedShooting(ped) then
            local weapon = GetSelectedPedWeapon(ped)
            if not NoCasing[weapon] then TriggerServerEvent('evidence:server:CreateCasing', weapon) end
            Wait(300)
        else
            Wait(0)
        end
    end
end)

-- ── Evidence list (only on-duty police receive it) ─────────────────────────

RegisterNetEvent('evidence:client:AddCasing', function(id, weapon, coords, serie)
    Casings[id] = { type = weapon, serie = serie, coords = onGround(coords) }
end)
RegisterNetEvent('evidence:client:RemoveCasing', function(id) Casings[id] = nil end)
RegisterNetEvent('evidence:client:AddBlooddrop', function(id, citizenid, bloodtype, coords)
    Blooddrops[id] = { dna = dnaHash(citizenid), bloodtype = bloodtype, coords = onGround(coords) }
end)
RegisterNetEvent('evidence:client:RemoveBlooddrop', function(id) Blooddrops[id] = nil end)
RegisterNetEvent('evidence:client:AddFingerPrint', function(id, fingerprint, coords)
    Fingerprints[id] = { fingerprint = fingerprint, coords = onGround(coords) }
end)
RegisterNetEvent('evidence:client:RemoveFingerprint', function(id) Fingerprints[id] = nil end)

-- Going on duty: fetch what is already out there
AddEventHandler('vanta-policejob:client:WentOnDuty', function()
    local list = Core.Functions.TriggerCallback('vanta-policejob:server:Evidence')
    if not list then return end
    Casings, Blooddrops, Fingerprints = {}, {}, {}
    for _, e in ipairs(list.casing) do Casings[e.id] = { type = e.weapon, serie = e.serie, coords = onGround(e.coords) } end
    for _, e in ipairs(list.blood) do Blooddrops[e.id] = { dna = dnaHash(e.dna), bloodtype = e.bloodtype, coords = onGround(e.coords) } end
    for _, e in ipairs(list.finger) do Fingerprints[e.id] = { fingerprint = e.fingerprint, coords = onGround(e.coords) } end
end)

-- ── Clearing an area (timed by the server) ─────────────────────────────────

RegisterNetEvent('evidence:client:ClearCasingsInArea', function()
    RunTimed('clearCasings', {}, Lang:t('progressbar.bullet_casing'))
end)
RegisterNetEvent('evidence:client:ClearBlooddropsInArea', function()
    RunTimed('clearBlood', {}, Lang:t('progressbar.blood_clear'))
end)

-- ── Finding and bagging evidence with a flashlight ─────────────────────────

local function streetAt(c)
    local s1, s2 = GetStreetNameAtCoord(c.x, c.y, c.z)
    local label = GetStreetNameFromHashKey(s1)
    if s2 ~= 0 then label = label .. ' | ' .. GetStreetNameFromHashKey(s2) end
    return label
end

local function nearest(list, pos)
    local best, bestDist
    for id, e in pairs(list) do
        local d = #(pos - e.coords)
        if d < 1.5 and (not bestDist or d < bestDist) then best, bestDist = id, d end
    end
    return best
end

CreateThread(function()
    while true do
        local sleep = 250
        if LocalPlayer.state.isLoggedIn and IsCop(true) and IsPlayerFreeAiming(PlayerId()) and GetSelectedPedWeapon(PlayerPedId()) == `WEAPON_FLASHLIGHT` then
            sleep = 0
            local pos = GetEntityCoords(PlayerPedId())
            local casing, blood, print = nearest(Casings, pos), nearest(Blooddrops, pos), nearest(Fingerprints, pos)
            if casing then
                local c = Casings[casing]
                local weapon = Core.Shared.Weapons[c.type]
                DrawText3D(c.coords.x, c.coords.y, c.coords.z, Lang:t('info.bullet_casing', { value = weapon and weapon.label or c.type }))
                if IsControlJustReleased(0, 47) then TriggerServerEvent('evidence:server:AddCasingToInventory', casing, { street = streetAt(c.coords) }) end
            elseif blood then
                local b = Blooddrops[blood]
                DrawText3D(b.coords.x, b.coords.y, b.coords.z, Lang:t('info.blood_text', { value = b.dna }))
                if IsControlJustReleased(0, 47) then TriggerServerEvent('evidence:server:AddBlooddropToInventory', blood, { street = streetAt(b.coords) }) end
            elseif print then
                local f = Fingerprints[print]
                DrawText3D(f.coords.x, f.coords.y, f.coords.z, Lang:t('info.fingerprint_text'))
                if IsControlJustReleased(0, 47) then TriggerServerEvent('evidence:server:AddFingerprintToInventory', print, { street = streetAt(f.coords) }) end
            end
        end
        Wait(sleep)
    end
end)
