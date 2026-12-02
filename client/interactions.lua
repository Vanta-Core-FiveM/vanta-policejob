-- Interactions on the client: picking the closest person, the animations, and what being cuffed or
-- escorted feels like. Whether anything is allowed is decided by the server; the cuff state comes from it.

isHandcuffed = false
isEscorted = false
local cuffType = 16
local isCarrying = false

exports('IsHandcuffed', function() return isHandcuffed end)

local function closestId(maxDistance)
    local _, serverId = Util.ClosestPlayer(maxDistance or Config.InteractDistance)
    if not serverId then Util.Notify(Lang:t('error.none_nearby'), 'error') end
    return serverId
end

local function cuffAnimation()
    local ped = PlayerPedId()
    if not Util.LoadAnimDict('mp_arrest_paired') then return end
    TaskPlayAnim(ped, 'mp_arrest_paired', 'cop_p2_back_right', 3.0, 3.0, -1, 48, 0, false, false, false)
    TriggerServerEvent('InteractSound_SV:PlayOnSource', 'Cuff', 0.2)
    Wait(3500)
    TaskPlayAnim(ped, 'mp_arrest_paired', 'exit', 3.0, 3.0, -1, 48, 0, false, false, false)
end
RegisterNetEvent('police:client:CuffAnimation', function() CreateThread(cuffAnimation) end)

-- ── Being cuffed (the server says so) ──────────────────────────────────────

local function applyCuffs(state, by, soft)
    local ped = PlayerPedId()
    if state then
        isHandcuffed = true
        cuffType = soft and 49 or 16
        ClearPedTasksImmediately(ped)
        SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
        local cuffer = by and GetPlayerFromServerId(by) or -1
        if cuffer ~= -1 and Util.LoadAnimDict('mp_arrest_paired') then
            local cop = GetPlayerPed(cuffer)
            SetEntityCoords(ped, GetOffsetFromEntityInWorldCoords(cop, 0.0, 0.45, 0.0), false, false, false, false)
            SetEntityHeading(ped, GetEntityHeading(cop))
            TaskPlayAnim(ped, 'mp_arrest_paired', 'crook_p2_back_right', 3.0, 3.0, -1, 32, 0, false, false, false)
            Wait(2500)
        end
        Util.Notify(Lang:t(soft and 'info.cuffed_walk' or 'info.cuff'), 'primary')
    else
        isHandcuffed = false
        isEscorted = false
        TriggerEvent('hospital:client:isEscorted', false)
        DetachEntity(ped, true, false)
        ClearPedTasksImmediately(ped)
        TriggerServerEvent('InteractSound_SV:PlayOnSource', 'Uncuff', 0.2)
    end
end

RegisterNetEvent('vanta-policejob:client:SetCuffed', function(state, by, soft)
    CreateThread(function() applyCuffs(state == true, by, soft == true) end)
end)

-- Still cuffed after a relog (the server kept it)
local function loadCuffState()
    local cuffed, soft = Core.Functions.TriggerCallback('vanta-policejob:server:CuffState')
    if cuffed then applyCuffs(true, nil, soft) else isHandcuffed = false end
end
RegisterNetEvent('Vanta:Client:OnPlayerLoaded', function() SetTimeout(2000, loadCuffState) end)
AddEventHandler('onClientResourceStart', function(resource)
    if resource == GetCurrentResourceName() and LocalPlayer.state.isLoggedIn then CreateThread(loadCuffState) end
end)
RegisterNetEvent('Vanta:Client:OnPlayerUnload', function()
    isHandcuffed, isEscorted = false, false
    DetachEntity(PlayerPedId(), true, false)
end)

-- ── Asking the server ──────────────────────────────────────────────────────

local function cuffClosest(soft)
    if IsPedRagdoll(PlayerPedId()) or isHandcuffed then return end
    local id = closestId(1.5)
    if id then TriggerServerEvent('police:server:CuffPlayer', id, soft) end
end
RegisterNetEvent('police:client:CuffPlayer', function() cuffClosest(false) end)
RegisterNetEvent('police:client:CuffPlayerSoft', function() cuffClosest(true) end)

local function simple(event, serverEvent, distance)
    RegisterNetEvent(event, function()
        if isHandcuffed or isEscorted then return end
        local id = closestId(distance)
        if id then TriggerServerEvent(serverEvent, id) end
    end)
end
simple('police:client:EscortPlayer', 'police:server:EscortPlayer')
simple('police:client:KidnapPlayer', 'police:server:KidnapPlayer')
simple('police:client:PutPlayerInVehicle', 'police:server:PutPlayerInVehicle', Config.VehicleDistance)
simple('police:client:SetPlayerOutVehicle', 'police:server:SetPlayerOutVehicle', Config.VehicleDistance)
simple('police:client:SearchPlayer', 'police:server:SearchPlayer')
simple('police:client:SeizeCash', 'police:server:SeizeCash')
simple('police:client:SeizeDriverLicense', 'police:server:SeizeDriverLicense')
simple('police:client:CheckDistance', 'police:server:SetTracker')

RegisterNetEvent('police:client:RobPlayer', function()
    if isHandcuffed or isEscorted then return end
    local id = closestId()
    if id then RunTimed('rob', { target = id }, Lang:t('progressbar.robbing'), { dict = 'random@shop_robbery', clip = 'robbery_action_b', flags = 16 }) end
end)

RegisterNetEvent('police:client:JailPlayer', function()
    local id = closestId()
    if not id then return end
    OpenInput({ title = Lang:t('info.jail_time_input'), label = Lang:t('info.time_months'), type = 'number', min = 1, max = Config.MaxJailTime, submit = Lang:t('info.submit') }, function(value)
        local minutes = tonumber(value)
        if not minutes or minutes < 1 then return Util.Notify(Lang:t('error.time_higher'), 'error') end
        TriggerServerEvent('police:server:JailPlayer', id, math.floor(minutes))
    end)
end)

RegisterNetEvent('police:client:BillPlayer', function()
    local id = closestId()
    if not id then return end
    OpenInput({ title = Lang:t('info.bill'), label = Lang:t('info.amount'), type = 'number', min = 1, max = Config.MaxFine, submit = Lang:t('info.submit') }, function(value)
        local amount = tonumber(value)
        if not amount or amount < 1 then return Util.Notify(Lang:t('error.amount_higher'), 'error') end
        TriggerServerEvent('police:server:BillPlayer', id, math.floor(amount))
    end)
end)

-- ── Timed actions: the server starts the clock, the bar runs here, the server finishes it ──

--- Runs a server-timed action: asks to start, shows the progress bar, reports the finish.
function RunTimed(kind, args, label, anim, onDone)
    local res = Core.Functions.TriggerCallback('vanta-policejob:server:Start', kind, args)
    if not res or res.error then return Util.Notify(Lang:t('error.' .. ((res and res.error) or 'not_allowed')), 'error') end
    Util.Progress({ name = 'police_' .. kind, label = label, duration = res.duration, anim = anim, disableMovement = true, disableCarMovement = true }, function()
        TriggerServerEvent('vanta-policejob:server:Finish', kind, true)
        if onDone then onDone() end
    end, function()
        TriggerServerEvent('vanta-policejob:server:Finish', kind, false)
        Util.Notify(Lang:t('error.canceled'), 'error')
    end)
end

-- ── Vehicles (on the person being put in or taken out) ─────────────────────

RegisterNetEvent('police:client:PutInVehicle', function(netId)
    local ped = PlayerPedId()
    local vehicle = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
    if vehicle == 0 or not DoesEntityExist(vehicle) then return end
    for seat = GetVehicleMaxNumberOfPassengers(vehicle) - 1, 0, -1 do
        if IsVehicleSeatFree(vehicle, seat) then
            isEscorted = false
            TriggerEvent('hospital:client:isEscorted', false)
            ClearPedTasks(ped)
            DetachEntity(ped, true, false)
            Wait(100)
            SetPedIntoVehicle(ped, vehicle, seat)
            return
        end
    end
end)

RegisterNetEvent('police:client:SetOutVehicle', function()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then TaskLeaveVehicle(ped, GetVehiclePedIsIn(ped, false), 16) end
end)

-- ── Being escorted or carried ──────────────────────────────────────────────

RegisterNetEvent('police:client:GetEscorted', function(dragger)
    local ped = PlayerPedId()
    local player = GetPlayerFromServerId(dragger)
    if player == -1 then return end
    isEscorted = true
    local cop = GetPlayerPed(player)
    SetEntityCoords(ped, GetOffsetFromEntityInWorldCoords(cop, 0.0, 0.45, 0.0), false, false, false, false)
    AttachEntityToEntity(ped, cop, 11816, 0.45, 0.45, 0.0, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
    TriggerEvent('hospital:client:isEscorted', true)
end)

RegisterNetEvent('police:client:GetKidnappedTarget', function(dragger)
    local ped = PlayerPedId()
    local player = GetPlayerFromServerId(dragger)
    if player == -1 then return end
    isEscorted = true
    AttachEntityToEntity(ped, GetPlayerPed(player), 0, 0.27, 0.15, 0.63, 0.5, 0.5, 0.0, false, false, false, false, 2, false)
    if Util.LoadAnimDict('nm') then TaskPlayAnim(ped, 'nm', 'firemans_carry', 8.0, -8.0, 100000, 33, 0, false, false, false) end
    TriggerEvent('hospital:client:isEscorted', true)
end)

RegisterNetEvent('police:client:DeEscort', function()
    isEscorted = false
    TriggerEvent('hospital:client:isEscorted', false)
    DetachEntity(PlayerPedId(), true, false)
    if not isHandcuffed then ClearPedTasks(PlayerPedId()) end
end)

RegisterNetEvent('vanta-policejob:client:SetCarrying', function(state)
    local ped = PlayerPedId()
    isCarrying = state == true
    if isCarrying then
        if Util.LoadAnimDict('missfinale_c2mcs_1') then
            TaskPlayAnim(ped, 'missfinale_c2mcs_1', 'fin_c2_mcs_1_camman', 8.0, -8.0, 100000, 49, 0, false, false, false)
        end
    else
        ClearPedSecondaryTask(ped)
        ClearPedTasks(ped)
    end
    TriggerEvent('hospital:client:SetEscortingState', isCarrying)
end)

-- ── Restrictions while cuffed or escorted (the server also refuses actions from them) ──

CreateThread(function()
    while true do
        if isEscorted then
            DisableAllControlActions(0)
            for _, c in ipairs({ 1, 2, 245, 38, 322, 249, 46 }) do EnableControlAction(0, c, true) end
        end
        if isHandcuffed then
            for _, c in ipairs({ 24, 257, 25, 263, 45, 22, 44, 37, 23, 288, 289, 170, 167, 26, 73, 59, 71, 72, 264, 140, 141, 142, 143, 75 }) do
                DisableControlAction(0, c, true)
            end
            DisableControlAction(2, 199, true)
            DisableControlAction(2, 36, true)
            DisableControlAction(27, 75, true)
            local ped = PlayerPedId()
            local meta = (Core.Functions.GetPlayerData() or {}).metadata or {}
            if not IsEntityPlayingAnim(ped, 'mp_arresting', 'idle', 3) and not IsEntityPlayingAnim(ped, 'mp_arrest_paired', 'crook_p2_back_right', 3)
                and not meta.isdead and not meta.inlaststand and Util.LoadAnimDict('mp_arresting') then
                TaskPlayAnim(ped, 'mp_arresting', 'idle', 8.0, -8, -1, cuffType, 0, false, false, false)
            end
        end
        Wait((isHandcuffed or isEscorted) and 0 or 500)
    end
end)

-- ── Target options on players (police on duty) ─────────────────────────────

local function serverIdOf(entity)
    local player = NetworkGetPlayerIndexFromPed(entity)
    return player ~= -1 and GetPlayerServerId(player) or nil
end

CreateThread(function()
    if not Config.UseTarget then return end
    while GetResourceState('vanta-target') ~= 'started' do Wait(100) end
    local function option(label, icon, serverEvent, extra)
        return {
            icon = icon,
            label = label,
            action = function(entity)
                local id = serverIdOf(entity)
                if id then TriggerServerEvent(serverEvent, id, extra) end
            end,
            canInteract = function() return IsCop(true) and not isHandcuffed and not isEscorted end,
        }
    end
    exports['vanta-target']:AddGlobalPlayer({
        options = {
            option(Lang:t('target.cuff'), 'fas fa-handcuffs', 'police:server:CuffPlayer', false),
            option(Lang:t('target.escort'), 'fas fa-user-group', 'police:server:EscortPlayer'),
            option(Lang:t('target.search'), 'fas fa-magnifying-glass', 'police:server:SearchPlayer'),
            option(Lang:t('target.put_in_vehicle'), 'fas fa-car-side', 'police:server:PutPlayerInVehicle'),
            option(Lang:t('target.take_out_vehicle'), 'fas fa-car-side', 'police:server:SetPlayerOutVehicle'),
        },
        distance = Config.InteractDistance,
    })
end)
