-- Ankle trackers: the anklet's look on the wearer, and the location blip an officer gets
-- (/ankletlocation; the position is read by the server).

local function showAnklet(on)
    local event = GetResourceState('vanta-clothing') == 'started' and 'vanta-clothing:client:loadOutfit' or 'qb-clothing:client:loadOutfit'
    TriggerEvent(event, { outfitData = { ['accessory'] = { item = on and 13 or -1, texture = 0 } } })
end

RegisterNetEvent('police:client:SetTracker', function(on) showAnklet(on == true) end)

RegisterNetEvent('Vanta:Client:OnPlayerLoaded', function()
    SetTimeout(2000, function()
        local data = Core.Functions.GetPlayerData() or {}
        if data.metadata and data.metadata.tracker then showAnklet(true) end
    end)
end)

RegisterNetEvent('police:client:TrackerMessage', function(msg, coords)
    PlaySound(-1, 'Lose_1st', 'GTAO_FM_Events_Soundset', false, 0, true)
    Util.Notify(msg, 'police')
    local alpha = 250
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, 458)
    SetBlipColour(blip, 1)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 1.0)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Lang:t('info.ankle_location'))
    EndTextCommandSetBlipName(blip)
    while alpha > 0 do
        Wait(720)
        alpha = alpha - 1
        SetBlipAlpha(blip, alpha)
    end
    RemoveBlip(blip)
end)
