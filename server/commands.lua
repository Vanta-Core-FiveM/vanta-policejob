-- Commands. Each checks the job and duty here before anything happens; commands that need a nearby
-- person or vehicle hand over to the client, which asks the server again (and is checked again).
-- /fine lives in vanta-banking.

local function officerCommand(name, help, args, argsRequired, fn, minGrade)
    Core.Commands.Add(name, help, args, argsRequired, function(source, a)
        if not Police.Officer(source, minGrade) then return end
        fn(source, a)
    end)
end

local function clientCommand(name, help, event, ...)
    local extra = table.pack(...)
    officerCommand(name, help, {}, false, function(source)
        TriggerClientEvent(event, source, table.unpack(extra, 1, extra.n))
    end)
end

-- ── Licenses ───────────────────────────────────────────────────────────────

local function validLicense(kind)
    for _, v in ipairs(Config.Licenses) do if v == kind then return true end end
    return false
end

local function setLicense(source, args, grant)
    local kind = tostring(args[2] or ''):lower()
    if not validLicense(kind) then return Police.Notify(source, 'error.error_license_type', 'error') end
    local T = Core.Functions.GetPlayer(tonumber(args[1]) or -1)
    if not T then return Police.Notify(source, 'error.not_online', 'error') end
    local licences = {}
    for k, v in pairs(T.PlayerData.metadata['licences'] or {}) do licences[k] = v end
    if grant and licences[kind] then return Police.Notify(source, 'error.license_already', 'error') end
    if not grant and not licences[kind] then return Police.Notify(source, 'error.error_license', 'error') end
    licences[kind] = grant
    T.Functions.SetMetaData('licences', licences)
    Police.Notify(T.PlayerData.source, grant and 'success.granted_license' or 'error.revoked_license', grant and 'success' or 'error')
    Police.Notify(source, grant and 'success.grant_license' or 'success.revoke_license', 'success')
end

local licenseArgs = { { name = 'id', help = Lang:t('info.player_id') }, { name = 'license', help = Lang:t('info.license_type') } }
officerCommand('grantlicense', Lang:t('commands.license_grant'), licenseArgs, true, function(source, args) setLicense(source, args, true) end, Config.LicenseRank)
officerCommand('revokelicense', Lang:t('commands.license_revoke'), licenseArgs, true, function(source, args) setLicense(source, args, false) end, Config.LicenseRank)

clientCommand('takedrivinglicense', Lang:t('commands.drivinglicense'), 'police:client:SeizeDriverLicense')

-- ── Objects ────────────────────────────────────────────────────────────────

clientCommand('spikestrip', Lang:t('commands.place_spike'), 'police:client:SpawnSpikeStrip')

officerCommand('pobject', Lang:t('commands.place_object'), { { name = 'type', help = Lang:t('info.poobject_object') } }, true, function(source, args)
    local kind = tostring(args[1] or ''):lower()
    if kind == 'delete' then return TriggerClientEvent('police:client:deleteObject', source) end
    if not Config.Objects[kind] then return Police.Notify(source, 'error.no_object_type', 'error') end
    TriggerClientEvent('vanta-policejob:client:PlaceObject', source, kind)
end)

-- ── Interactions ───────────────────────────────────────────────────────────

clientCommand('cuff', Lang:t('commands.cuff_player'), 'police:client:CuffPlayer')
clientCommand('sc', Lang:t('commands.softcuff'), 'police:client:CuffPlayerSoft')
clientCommand('jail', Lang:t('commands.jail_player'), 'police:client:JailPlayer')
clientCommand('seizecash', Lang:t('commands.seizecash'), 'police:client:SeizeCash')
clientCommand('anklet', Lang:t('commands.anklet'), 'police:client:CheckDistance')
clientCommand('search', Lang:t('commands.search'), 'police:client:SearchPlayer')

-- Escorting someone who is cuffed or down isn't police-only
Core.Commands.Add('escort', Lang:t('commands.escort'), {}, false, function(source)
    TriggerClientEvent('police:client:EscortPlayer', source)
end)

-- Callsigns show on the duty map of police and EMS
Core.Commands.Add('callsign', Lang:t('commands.callsign'), { { name = 'name', help = Lang:t('info.callsign_name') } }, false, function(source, args)
    local P = Core.Functions.GetPlayer(source)
    if not P or not (Police.IsCop(P, false) or P.PlayerData.job.name == 'ambulance' or P.PlayerData.job.type == 'ems') then
        return Police.Notify(source, 'error.on_duty_police_only', 'error')
    end
    local callsign = Police.Clean(table.concat(args, ' '), 16)
    if not callsign then return end
    P.Functions.SetMetaData('callsign', callsign)
end)

officerCommand('unjail', Lang:t('commands.unjail_player'), { { name = 'id', help = Lang:t('info.player_id') } }, true, function(source, args)
    local target = tonumber(args[1])
    if not target or not Core.Functions.GetPlayer(target) then return Police.Notify(source, 'error.not_online', 'error') end
    if GetResourceState('vanta-prison') ~= 'started' then return Police.Notify(source, 'error.no_prison', 'error') end
    if exports['vanta-prison']:Release(target) == false then return Police.Notify(source, 'error.not_in_prison', 'error') end
    Police.Notify(source, 'success.released', 'success')
end)

-- ── Evidence ───────────────────────────────────────────────────────────────

clientCommand('clearcasings', Lang:t('commands.clear_casign'), 'evidence:client:ClearCasingsInArea')
clientCommand('clearblood', Lang:t('commands.clearblood'), 'evidence:client:ClearBlooddropsInArea')

Core.Commands.Add('takedna', Lang:t('commands.takedna'), { { name = 'id', help = Lang:t('info.player_id') } }, true, function(source, args)
    Police.TakeDna(source, args[1])
end)

officerCommand('ankletlocation', Lang:t('commands.ankletlocation'), { { name = 'cid', help = Lang:t('info.citizen_id') } }, true, function(source, args)
    if not Police.RateLimit(source, 'ankletlocation', 5) then return end
    Police.TrackAnklet(source, args[1])
end)

-- ── Vehicles ───────────────────────────────────────────────────────────────

officerCommand('depot', Lang:t('commands.depot'), { { name = 'price', help = Lang:t('info.impound_price') } }, false, function(source, args)
    TriggerClientEvent('police:client:ImpoundVehicle', source, false, tonumber(args[1]) or 0)
end, Config.ImpoundRank)

officerCommand('impound', Lang:t('commands.impound'), {}, false, function(source)
    TriggerClientEvent('police:client:ImpoundVehicle', source, true)
end, Config.ImpoundRank)

local plateArg = { name = 'plate', help = Lang:t('info.plate_number') }
officerCommand('flagplate', Lang:t('commands.flagplate'), { plateArg, { name = 'reason', help = Lang:t('info.flag_reason') } }, true, function(source, args)
    Police.FlagPlate(source, args[1], table.concat(args, ' ', 2))
end)
officerCommand('unflagplate', Lang:t('commands.unflagplate'), { plateArg }, true, function(source, args) Police.UnflagPlate(source, args[1]) end)
officerCommand('plateinfo', Lang:t('commands.plateinfo'), { plateArg }, true, function(source, args) Police.PlateInfo(source, args[1]) end)

-- ── Misc ───────────────────────────────────────────────────────────────────

officerCommand('cam', Lang:t('commands.camera'), { { name = 'camid', help = Lang:t('info.camera_id') } }, false, function(source, args)
    TriggerClientEvent('police:client:ActiveCamera', source, tonumber(args[1]) or 0)
end)

-- Paying a tow driver or lawyer: from the police account (it used to create the money), to someone
-- nearby with that job, once per Config.PayCooldown per person
local function payCommand(name, help, job, amount, successKey, errorKey)
    Core.Commands.Add(name, help, { { name = 'id', help = Lang:t('info.player_id') } }, true, function(source, args)
        local P = Core.Functions.GetPlayer(source)
        local allowed = Police.IsCop(P, true) or (name == 'paylawyer' and P and P.PlayerData.job.name == 'judge')
        if not allowed then return Police.Notify(source, 'error.on_duty_police_only', 'error') end
        local T, target = Police.Near(source, args[1], 10.0)
        if not T then return Police.Notify(source, 'error.none_nearby', 'error') end
        if T.PlayerData.job.name ~= job then return Police.Notify(source, errorKey, 'error') end
        if GetResourceState('vanta-banking') ~= 'started' then return Police.Notify(source, 'error.no_banking', 'error') end
        if not Police.RateLimit(target, 'paid:' .. name, Config.PayCooldown) then return Police.Notify(source, 'error.paid_recently', 'error') end
        if not exports['vanta-banking']:RemoveMoney(Config.FineAccount, amount, name) then
            return Police.Notify(source, 'error.no_funds', 'error')
        end
        T.Functions.AddMoney('bank', amount, 'police-' .. name)
        Police.Notify(target, 'success.paid', 'success', { amount = amount })
        Police.Notify(source, successKey, 'primary')
    end)
end
payCommand('paytow', Lang:t('commands.paytow'), 'tow', Config.TowPay, 'info.tow_driver_paid', 'error.not_towdriver')
payCommand('paylawyer', Lang:t('commands.paylawyer'), 'lawyer', Config.LawyerPay, 'info.paid_lawyer', 'error.not_lawyer')

-- 911 for anyone: rate limited, from where they really are
Core.Commands.Add('911p', Lang:t('commands.police_report'), { { name = 'message', help = Lang:t('commands.message_sent') } }, false, function(source, args)
    if not Police.RateLimit(source, 'alert', Config.AlertCooldown) then return Police.Notify(source, 'error.slow_down', 'error') end
    Police.Alert(Police.Coords(source), Police.Clean(table.concat(args, ' ')) or Lang:t('commands.civilian_call'), Lang:t('commands.emergency_call'))
end)
