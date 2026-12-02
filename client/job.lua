-- The station and the job: duty, locker, trash, evidence lockers, armory, fingerprint scanner, garage,
-- helipad and impound lot, impounding, and checking someone's status. Vehicles are spawned by the server
-- (it checks the job, grade and spot); menus are drawn by the page.

-- ── Vehicles ───────────────────────────────────────────────────────────────

local function vehicleFromNet(netId)
    local timeout = GetGameTimer() + 5000
    while not NetworkDoesNetworkIdExist(netId) and GetGameTimer() < timeout do Wait(10) end
    local veh = NetToVeh(netId)
    return veh ~= 0 and veh or nil
end

local function setFuel(veh, amount)
    for _, fuel in ipairs(Config.FuelResources) do
        if GetResourceState(fuel) == 'started' then
            pcall(function() exports[fuel]:SetFuel(veh, amount + 0.0) end)
            return
        end
    end
end

local function setupJobVehicle(netId, model)
    local veh = vehicleFromNet(netId)
    if not veh then return end
    local settings = Config.VehicleSettings[model]
    if settings then
        if settings.extras then Core.Shared.SetDefaultVehicleExtras(veh, settings.extras) end
        if settings.livery then SetVehicleLivery(veh, settings.livery) end
    end
    setFuel(veh, 100.0)
    SetVehicleEngineOn(veh, true, true, false)
end

local function storeVehicle()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then Core.Functions.DeleteVehicle(GetVehiclePedIsIn(ped, false)) return true end
end

local function garage()
    if storeVehicle() then return end
    local allowed = Core.Functions.TriggerCallback('vanta-policejob:server:Garage')
    if not allowed then return end
    local models, items = {}, {}
    for model, label in pairs(allowed) do
        models[#models + 1] = model
        items[#items + 1] = { label = label, sub = model }
    end
    OpenMenu(Lang:t('menu.garage_title'), items, function(index)
        local model = models[index]
        local netId = model and Core.Functions.TriggerCallback('vanta-policejob:server:TakeVehicle', model)
        if netId then setupJobVehicle(netId, model) end
    end)
end

local function helicopter()
    if storeVehicle() then return end
    local netId = Core.Functions.TriggerCallback('vanta-policejob:server:TakeHelicopter')
    if not netId then return end
    local veh = vehicleFromNet(netId)
    if veh then
        SetVehicleLivery(veh, 0)
        SetVehicleMod(veh, 0, 48, false)
        setFuel(veh, 100.0)
    end
end

local function impoundLot()
    if storeVehicle() then return end
    local list = Core.Functions.TriggerCallback('police:GetImpoundedVehicles') or {}
    if #list == 0 then return Util.Notify(Lang:t('error.no_impound'), 'error') end
    local items = {}
    for i, v in ipairs(list) do
        local shared = Core.Shared.Vehicles[v.vehicle]
        items[i] = { label = ('%s [%s]'):format(shared and shared.name or v.vehicle, v.plate),
            sub = Lang:t('info.vehicle_info', { value = math.floor((tonumber(v.engine) or 0) / 10), value2 = tonumber(v.fuel) or 0 }) }
    end
    OpenMenu(Lang:t('menu.impound'), items, function(index)
        local v = list[index]
        local res = v and Core.Functions.TriggerCallback('vanta-policejob:server:TakeOutImpound', v.plate)
        if not res then return end
        local veh = vehicleFromNet(res.netId)
        if not veh then return end
        local mods = type(res.mods) == 'string' and json.decode(res.mods) or res.mods
        if type(mods) == 'table' then Core.Functions.SetVehicleProperties(veh, mods) end
        SetVehicleEngineHealth(veh, math.max(200.0, (tonumber(res.engine) or 1000) + 0.0))
        SetVehicleBodyHealth(veh, math.max(150.0, (tonumber(res.body) or 1000) + 0.0))
        setFuel(veh, tonumber(res.fuel) or 100)
    end)
end

-- Impound the closest vehicle (timed by the server, which deletes it)
RegisterNetEvent('police:client:ImpoundVehicle', function(fullImpound, price)
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return end
    local vehicle = Core.Functions.GetClosestVehicle()
    if not vehicle or vehicle == 0 or #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) > Config.VehicleDistance then
        return Util.Notify(Lang:t('error.no_vehicle'), 'error')
    end
    local fuel
    for _, res in ipairs(Config.FuelResources) do
        if GetResourceState(res) == 'started' then
            local ok, value = pcall(function() return exports[res]:GetFuel(vehicle) end)
            if ok then fuel = value end
            break
        end
    end
    RunTimed('impound', { netId = VehToNet(vehicle), full = fullImpound == true, price = tonumber(price) or 0, fuel = fuel },
        Lang:t('progressbar.impound'), { dict = 'missheistdockssetup1clipboard@base', clip = 'base', flags = 1 })
end)

-- ── Station ────────────────────────────────────────────────────────────────

local function toggleDuty() TriggerServerEvent('vanta-policejob:server:ToggleDuty') end
RegisterNetEvent('qb-policejob:ToggleDuty', toggleDuty)

local function openStash() TriggerServerEvent('qb-policejob:server:stash') end
local function openTrash() TriggerServerEvent('qb-policejob:server:trash') end
local function openArmory() TriggerServerEvent('vanta-policejob:server:OpenArmory') end

local function evidenceLocker()
    OpenInput({ title = Lang:t('info.evidence_stash_prompt'), label = Lang:t('info.slot'), type = 'number', min = 1, max = Config.EvidenceDrawers, submit = Lang:t('info.open') }, function(value)
        local drawer = tonumber(value)
        if drawer then TriggerServerEvent('qb-policejob:server:evidence', math.floor(drawer)) end
    end)
end
RegisterNetEvent('police:client:EvidenceStashDrawer', evidenceLocker)

-- ── Fingerprint scanner ────────────────────────────────────────────────────

local function scanFingerprint()
    local _, id = Util.ClosestPlayer(Config.InteractDistance)
    if not id then return Util.Notify(Lang:t('error.none_nearby'), 'error') end
    TriggerServerEvent('police:server:showFingerprint', id)
end
RegisterNetEvent('qb-police:client:scanFingerPrint', scanFingerprint)

RegisterNetEvent('police:client:showFingerprint', function()
    SetNuiFocus(true, true)
    Util.Ui('fingerprint', { show = true })
end)

RegisterNetEvent('police:client:showFingerprintId', function(fid)
    Util.Ui('fingerprint', { show = true, id = fid })
    PlaySound(-1, 'Event_Start_Text', 'GTAO_FM_Events_Soundset', false, 0, true)
end)

RegisterNUICallback('doFingerScan', function(_, cb)
    TriggerServerEvent('police:server:showFingerprintId')
    cb('ok')
end)

RegisterNUICallback('closeFingerprint', function(_, cb)
    SetNuiFocus(false, false)
    Util.Ui('fingerprint', { show = false })
    cb('ok')
end)

-- ── Checking someone's status (gunpowder, smells...) ───────────────────────

RegisterNetEvent('police:client:CheckStatus', function()
    if not IsCop(true) then return end
    local _, id = Util.ClosestPlayer(5.0)
    if not id then return Util.Notify(Lang:t('error.none_nearby'), 'error') end
    local list = Core.Functions.TriggerCallback('police:GetPlayerStatus', id) or {}
    if #list == 0 then return Util.Notify(Lang:t('info.no_signs'), 'primary') end
    for _, text in ipairs(list) do Util.Notify(text, 'primary') end
end)

-- ── Zones ──────────────────────────────────────────────────────────────────

local prompt = nil

CreateThread(function()
    while true do
        if prompt and IsCop(false) and not isHandcuffed then
            if IsControlJustPressed(0, 38) then CreateThread(prompt) end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

local function zone(center, size, textFn, action, needDuty)
    Zones.AddBox(center, size, size, { minZ = center.z - 2, maxZ = center.z + 2 }, function()
        if not IsCop(needDuty) then return end
        prompt = action
        exports['vanta-core']:DrawText(textFn(), 'left')
    end, function()
        prompt = nil
        exports['vanta-core']:HideText()
    end)
end

local function target(name, center, size, label, icon, action, needDuty, distance)
    exports['vanta-target']:AddBoxZone(name, vector3(center.x, center.y, center.z), size, size, { name = name, heading = 0, minZ = center.z - 2, maxZ = center.z + 2 }, {
        options = { {
            icon = icon,
            label = label,
            action = function() CreateThread(action) end,
            canInteract = function() return IsCop(needDuty) and not isHandcuffed end,
        } },
        distance = distance or 2.0,
    })
end

local function point(name, spot, size, labelKey, promptFn, icon, action, needDuty, distance)
    if Config.UseTarget then target(name, spot, size, Lang:t(labelKey), icon, action, needDuty, distance)
    else zone(spot, size, promptFn, action, needDuty) end
end

CreateThread(function()
    if Config.UseTarget then while GetResourceState('vanta-target') ~= 'started' do Wait(100) end end
    local L = Config.Locations
    for i, v in ipairs(L['duty']) do
        point('vanta_police_duty' .. i, v, 1.5, 'target.sign_in', function() return Lang:t(PlayerJob.onduty and 'info.off_duty' or 'info.on_duty') end, 'fas fa-clipboard', toggleDuty, false)
    end
    for i, v in ipairs(L['stash']) do
        point('vanta_police_stash' .. i, v, 1.5, 'target.open_personal_stash', function() return Lang:t('info.stash_enter') end, 'fas fa-box', openStash, true)
    end
    for i, v in ipairs(L['trash']) do
        point('vanta_police_trash' .. i, v, 1.5, 'target.open_trash', function() return Lang:t('info.trash_enter') end, 'fas fa-trash', openTrash, true)
    end
    for i, v in ipairs(L['armory']) do
        point('vanta_police_armory' .. i, v, 1.5, 'target.open_armory', function() return Lang:t('info.enter_armory') end, 'fas fa-gun', openArmory, true)
    end
    for i, v in ipairs(L['fingerprint']) do
        point('vanta_police_fingerprint' .. i, v, 2.0, 'target.open_fingerprint', function() return Lang:t('info.scan_fingerprint') end, 'fas fa-fingerprint', scanFingerprint, true)
    end
    for i, v in ipairs(L['evidence']) do
        point('vanta_police_evidence' .. i, v, 2.0, 'target.open_evidence_stash', function() return Lang:t('info.evidence_stash_prompt') end, 'fas fa-box-archive', evidenceLocker, true)
    end
    -- garage spots: on foot to take a car out, from the driver's seat to store it
    for i, v in ipairs(L['vehicle']) do
        point('vanta_police_vehicle' .. i, v, 5.0, 'target.garage', function() return Lang:t(IsPedInAnyVehicle(PlayerPedId(), false) and 'info.store_veh' or 'info.garage') end, 'fas fa-car', garage, true, 4.0)
    end
    for i, v in ipairs(L['helicopter']) do
        point('vanta_police_heli' .. i, v, 8.0, 'target.helicopter', function() return Lang:t(IsPedInAnyVehicle(PlayerPedId(), false) and 'info.store_heli' or 'info.take_heli') end, 'fas fa-helicopter', helicopter, true, 6.0)
    end
    for i, v in ipairs(L['impound']) do
        point('vanta_police_impound' .. i, v, 4.0, 'target.impound', function() return Lang:t(IsPedInAnyVehicle(PlayerPedId(), false) and 'info.store_veh' or 'menu.pol_impound') end, 'fas fa-warehouse', impoundLot, true, 4.0)
    end
end)
