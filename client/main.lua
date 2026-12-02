-- Job state, duty blips, alerts, station blips, the cop count and the page's menu and input dialog.

PlayerJob = {}
CopCount = 0
local DutyBlips = {}

function IsCop(needDuty)
    return PlayerJob ~= nil and Config.Jobs[PlayerJob.name] == true and (not needDuty or PlayerJob.onduty == true)
end

local function clearDutyBlips()
    for _, blip in pairs(DutyBlips) do RemoveBlip(blip) end
    DutyBlips = {}
end

local function setJob(job)
    local wasOnDuty = IsCop(true)
    PlayerJob = job or {}
    if not IsCop(true) and not (PlayerJob.type == 'ems' and PlayerJob.onduty) then clearDutyBlips() end
    if IsCop(true) and not wasOnDuty then TriggerEvent('vanta-policejob:client:WentOnDuty') end
end

local function refreshJob()
    local data = Core.Functions.GetPlayerData() or {}
    setJob(data.job)
end

RegisterNetEvent('Vanta:Client:OnPlayerLoaded', function() SetTimeout(1000, refreshJob) end)
RegisterNetEvent('Vanta:Client:OnJobUpdate', function(job) setJob(job) end)
RegisterNetEvent('Vanta:Client:SetDuty', function(duty)
    local job = {}
    for k, v in pairs(PlayerJob or {}) do job[k] = v end
    job.onduty = duty == true
    setJob(job)
end)
RegisterNetEvent('Vanta:Client:OnPlayerUnload', function()
    PlayerJob = {}
    clearDutyBlips()
end)
AddEventHandler('onClientResourceStart', function(resource)
    if resource == GetCurrentResourceName() and LocalPlayer.state.isLoggedIn then refreshJob() end
end)

RegisterNetEvent('police:SetCopCount', function(amount) CopCount = tonumber(amount) or 0 end)

-- ── Menus and input (drawn by the page) ────────────────────────────────────

local menuCallback, inputCallback = nil, nil

--- Opens a list menu. items = { { label, sub } }; onSelect(index) runs when one is picked.
function OpenMenu(title, items, onSelect)
    menuCallback = onSelect
    SetNuiFocus(true, true)
    Util.Ui('menu', { show = true, title = title, items = items })
end

--- Asks for one value. opts = { title, label, type = 'number'|'text', min, max, submit }; onSubmit(value).
function OpenInput(opts, onSubmit)
    inputCallback = onSubmit
    SetNuiFocus(true, true)
    opts.show = true
    Util.Ui('input', opts)
end

local function closeUi()
    menuCallback, inputCallback = nil, nil
    SetNuiFocus(false, false)
    Util.Ui('menu', { show = false })
    Util.Ui('input', { show = false })
end
CloseUi = closeUi

RegisterNUICallback('menuSelect', function(data, cb)
    local fn = menuCallback
    closeUi()
    cb('ok')
    if fn and type(data) == 'table' and tonumber(data.index) then CreateThread(function() fn(tonumber(data.index)) end) end
end)

RegisterNUICallback('inputSubmit', function(data, cb)
    local fn = inputCallback
    closeUi()
    cb('ok')
    if fn and type(data) == 'table' then CreateThread(function() fn(data.value) end) end
end)

RegisterNUICallback('close', function(_, cb)
    closeUi()
    cb('ok')
end)

-- ── Hands up, mirrored into our state bag so the server can see it ─────────

CreateThread(function()
    local last = nil
    while true do
        local up = false
        if GetResourceState('vanta-smallresources') == 'started' then
            local ok, result = pcall(function() return exports['vanta-smallresources']:getHandsup() end)
            up = ok and result == true
        end
        up = up or IsEntityPlayingAnim(PlayerPedId(), 'missminuteman_1ig_2', 'handsup_base', 3)
        if up ~= last then
            last = up
            LocalPlayer.state:set('handsup', up, true)
        end
        Wait(500)
    end
end)

-- ── Duty blips (only sent to on-duty police and EMS) ───────────────────────

RegisterNetEvent('police:client:UpdateBlips', function(units)
    clearDutyBlips()
    if type(units) ~= 'table' then return end
    local me = GetPlayerServerId(PlayerId())
    for _, data in ipairs(units) do
        if data.source ~= me then
            local player = GetPlayerFromServerId(data.source)
            local blip
            if player ~= -1 and NetworkIsPlayerActive(player) then
                blip = AddBlipForEntity(GetPlayerPed(player))
            else
                blip = AddBlipForCoord(data.location.x, data.location.y, data.location.z)
            end
            SetBlipSprite(blip, 1)
            ShowHeadingIndicatorOnBlip(blip, true)
            SetBlipRotation(blip, math.ceil(data.location.w or 0))
            SetBlipScale(blip, 1.0)
            SetBlipColour(blip, Config.Jobs[data.job] and 38 or 5)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(data.label ~= '' and data.label or (Config.Jobs[data.job] and 'Police' or 'EMS'))
            EndTextCommandSetBlipName(blip)
            DutyBlips[#DutyBlips + 1] = blip
        end
    end
end)

-- ── Alerts ─────────────────────────────────────────────────────────────────

RegisterNetEvent('police:client:policeAlert', function(coords, text, title)
    if not coords then return end
    local street1, street2 = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local streetLabel = GetStreetNameFromHashKey(street1)
    if street2 ~= 0 then streetLabel = streetLabel .. ' | ' .. GetStreetNameFromHashKey(street2) end
    Core.Functions.Notify({ text = text, caption = (title and (title .. ' · ') or '') .. streetLabel }, 'police')
    PlaySound(-1, 'Lose_1st', 'GTAO_FM_Events_Soundset', false, 0, true)
    local alpha = 250
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    local pulse = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, 60)
    SetBlipSprite(pulse, 161)
    SetBlipColour(blip, 1)
    SetBlipColour(pulse, 1)
    SetBlipDisplay(blip, 4)
    SetBlipDisplay(pulse, 8)
    SetBlipScale(blip, 0.8)
    SetBlipScale(pulse, 2.0)
    SetBlipAsShortRange(blip, false)
    SetBlipAsShortRange(pulse, false)
    PulseBlip(pulse)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Lang:t('info.blip_text', { value = text }))
    EndTextCommandSetBlipName(blip)
    while alpha > 0 do
        Wait(720)
        alpha = alpha - 1
        SetBlipAlpha(blip, alpha)
        SetBlipAlpha(pulse, alpha)
    end
    RemoveBlip(blip)
    RemoveBlip(pulse)
end)

-- Panic button (radial menus send this): the server builds the message
RegisterNetEvent('police:client:SendPoliceEmergencyAlert', function()
    TriggerServerEvent('vanta-policejob:server:Panic')
end)

-- ── Station blips ──────────────────────────────────────────────────────────

CreateThread(function()
    for _, station in ipairs(Config.Locations['stations']) do
        local blip = AddBlipForCoord(station.coords.x, station.coords.y, station.coords.z)
        SetBlipSprite(blip, 60)
        SetBlipAsShortRange(blip, true)
        SetBlipScale(blip, 0.8)
        SetBlipColour(blip, 29)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(station.label)
        EndTextCommandSetBlipName(blip)
    end
end)
