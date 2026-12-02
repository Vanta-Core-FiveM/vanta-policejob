-- Props and spike strips on the client. The server creates and deletes them; this file asks for them,
-- settles them on the ground, and bursts the tyres of the car you drive over a spike strip.

local Spikes = {} -- { { id, coords } } from the server

local function placeObject(kind)
    RunTimed('object', { kind = kind }, Lang:t('progressbar.place_object'), { dict = 'anim@narcotics@trash', clip = 'drop_front', flags = 16 })
end

RegisterNetEvent('vanta-policejob:client:PlaceObject', placeObject)
-- qb-policejob's event names (used by radial menus)
for event, kind in pairs({ spawnCone = 'cone', spawnBarrier = 'barrier', spawnRoadSign = 'roadsign', spawnTent = 'tent', spawnLight = 'light' }) do
    RegisterNetEvent('police:client:' .. event, function() placeObject(kind) end)
end

RegisterNetEvent('police:client:deleteObject', function()
    RunTimed('removeObject', {}, Lang:t('progressbar.remove_object'), { dict = 'weapons@first_person@aim_rng@generic@projectile@thermal_charge@', clip = 'plant_floor', flags = 16 })
end)

-- The server made it; settle it on the ground if we own it
RegisterNetEvent('vanta-policejob:client:PlaceOnGround', function(netId, freeze)
    local timeout = GetGameTimer() + 3000
    while not NetworkDoesNetworkIdExist(netId) and GetGameTimer() < timeout do Wait(10) end
    local obj = NetworkDoesNetworkIdExist(netId) and NetToObj(netId) or 0
    if obj == 0 then return end
    if NetworkHasControlOfEntity(obj) then
        PlaceObjectOnGroundProperly(obj)
        FreezeEntityPosition(obj, freeze == true)
    end
end)

-- ── Spike strips ───────────────────────────────────────────────────────────

RegisterNetEvent('police:client:SpawnSpikeStrip', function()
    if not IsCop(true) then return end
    TriggerServerEvent('vanta-policejob:server:PlaceSpike')
end)

RegisterNetEvent('police:client:SyncSpikes', function(list)
    Spikes = type(list) == 'table' and list or {}
end)

RegisterNetEvent('Vanta:Client:OnPlayerLoaded', function() TriggerServerEvent('vanta-policejob:server:GetSpikes') end)
AddEventHandler('onClientResourceStart', function(resource)
    if resource == GetCurrentResourceName() and LocalPlayer.state.isLoggedIn then TriggerServerEvent('vanta-policejob:server:GetSpikes') end
end)

local TIRES = {
    { bone = 'wheel_lf', index = 0 }, { bone = 'wheel_rf', index = 1 }, { bone = 'wheel_lm', index = 2 },
    { bone = 'wheel_rm', index = 3 }, { bone = 'wheel_lr', index = 4 }, { bone = 'wheel_rr', index = 5 },
}

local function closestSpike(pos)
    local best, bestDist
    for _, s in ipairs(Spikes) do
        local d = #(pos - vector3(s.coords.x, s.coords.y, s.coords.z))
        if not bestDist or d < bestDist then best, bestDist = s, d end
    end
    return best, bestDist
end

-- vanta-target on the spike strip model: same request as the [E] prompt (on-duty police on foot, within 4 m of
-- one of the server's spikes, as the server checks too)
CreateThread(function()
    if not Config.UseTarget then return end
    while GetResourceState('vanta-target') ~= 'started' do Wait(100) end
    exports['vanta-target']:AddTargetModel(Config.SpikeModel, {
        options = { {
            icon = 'fas fa-trash',
            label = Lang:t('target.remove_spike'),
            canInteract = function()
                local ped = PlayerPedId()
                if GetVehiclePedIsIn(ped, false) ~= 0 or not IsCop(true) then return false end
                local spike, dist = closestSpike(GetEntityCoords(ped))
                return spike ~= nil and dist < 4.0
            end,
            action = function() TriggerServerEvent('vanta-policejob:server:RemoveSpike') end,
        } },
        distance = 3.0,
    })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() or not Config.UseTarget then return end
    if GetResourceState('vanta-target') == 'started' then exports['vanta-target']:RemoveTargetModel(Config.SpikeModel, Lang:t('target.remove_spike')) end
end)

CreateThread(function()
    while true do
        local sleep = 1000
        if LocalPlayer.state.isLoggedIn and #Spikes > 0 then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local spike, dist = closestSpike(pos)
            if spike and dist < 50.0 then
                sleep = 0
                local vehicle = GetVehiclePedIsIn(ped, false)
                if vehicle ~= 0 and GetPedInVehicleSeat(vehicle, -1) == ped then
                    for _, tire in ipairs(TIRES) do
                        local bone = GetEntityBoneIndexByName(vehicle, tire.bone)
                        if bone ~= -1 then
                            local tirePos = GetWorldPositionOfEntityBone(vehicle, bone)
                            local obj = GetClosestObjectOfType(tirePos.x, tirePos.y, tirePos.z, 15.0, Config.SpikeModel, false, false, false)
                            if obj ~= 0 and #(tirePos - GetEntityCoords(obj)) < 1.8 and not IsVehicleTyreBurst(vehicle, tire.index, true) then
                                SetVehicleTyreBurst(vehicle, tire.index, false, 1000.0)
                            end
                        end
                    end
                elseif not Config.UseTarget and dist < 4.0 and vehicle == 0 and IsCop(true) then -- else the target offers it
                    DrawText3D(pos.x, pos.y, pos.z, Lang:t('info.delete_spike'))
                    if IsControlJustPressed(0, 38) then TriggerServerEvent('vanta-policejob:server:RemoveSpike') end
                end
            end
        end
        Wait(sleep)
    end
end)

function DrawText3D(x, y, z, text)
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
