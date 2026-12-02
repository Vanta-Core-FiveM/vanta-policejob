-- Security and behaviour tests for vanta-policejob's server code, run with stock Lua 5.4 against fake
-- FiveM natives, a fake Vanta Core, inventory, banking, prison and MySQL.
-- Usage (from the repo root): lua tools/test_server.lua
local failures, passes = 0, 0
local realPrint = print
local function check(name, cond, detail)
    if cond then passes = passes + 1 else
        failures = failures + 1
        realPrint('FAIL ' .. name .. (detail ~= nil and (': ' .. tostring(detail)) or ''))
    end
end
print = function() end

local function loadFile(path)
    local f = assert(io.open(path, 'rb'))
    local src = f:read('a'):gsub('`([^`\n]*)`', "joaat('%1')"):gsub('([%w_%.%[%]\'"]+)%s*([%+%-%*/])=%s*', '%1 = %1 %2 ')
    f:close()
    assert(load(src, '@' .. path, 't', _G))()
end

-- ── vectors and natives ──
local V = {}
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
vec3 = vector3
function joaat(s) local h = 0 for i = 1, #s do h = (h * 31 + s:lower():byte(i)) % 4294967296 end return h end

local now, timeouts = 100000, {}
function GetGameTimer() return now end
local function advance(ms) now = now + ms end
function SetTimeout(_, fn) timeouts[#timeouts + 1] = fn end
function CreateThread() end
function Wait() end
function GetConvar(_, d) return d end
local started = { ['vanta-inventory'] = true, ['vanta-banking'] = true, ['vanta-prison'] = true, ['vanta-vehiclekeys'] = true }
function GetResourceState(name) return started[name] and 'started' or 'missing' end
function GetCurrentResourceName() return 'vanta-policejob' end
function GetInvokingResource() return nil end
function GetPlayerName(src) return 'P' .. src end
math.random = function(a, b) if a and b then return a end if a then return 1 end return 0.5 end

local ents = {} -- peds use the player's source as their id; vehicles and objects from 1000
local nextEnt = 1000
function GetPlayerPed(src) return (ents[tonumber(src)] and ents[tonumber(src)].type == 1) and tonumber(src) or 0 end
function GetEntityCoords(e) return ents[e] and ents[e].coords end
function GetEntityHeading(e) return ents[e] and ents[e].heading or 0.0 end
function DoesEntityExist(e) return e ~= nil and ents[e] ~= nil end
function GetEntityType(e) return ents[e] and ents[e].type or 0 end
function GetEntityModel(e) return ents[e] and ents[e].model end
function DeleteEntity(e) ents[e] = nil end
function NetworkGetNetworkIdFromEntity(e) return e end
function NetworkGetEntityFromNetworkId(n) return ents[n] and n or 0 end
function GetVehiclePedIsIn(ped) return ents[ped] and ents[ped].vehicle or 0 end
function GetPedInVehicleSeat(veh) return ents[veh] and ents[veh].driver or 0 end
function GetVehicleNumberPlateText(veh) return ents[veh].plate end
function SetVehicleNumberPlateText(veh, plate) ents[veh].plate = plate end
function GetVehicleBodyHealth() return 900.4 end
function GetVehicleEngineHealth() return 800.2 end
function GetSelectedPedWeapon(ped) return ents[ped] and ents[ped].weapon or 0 end
function GetAllVehicles() local l = {} for id, e in pairs(ents) do if e.type == 2 then l[#l + 1] = id end end return l end
function SetEntityHeading() end
function FreezeEntityPosition() end
function CreateObjectNoOffset(model, x, y, z)
    nextEnt = nextEnt + 1
    ents[nextEnt] = { type = 3, model = model, coords = vector3(x, y, z) }
    return nextEnt
end
local function vehicle(coords, plate, model)
    nextEnt = nextEnt + 1
    ents[nextEnt] = { type = 2, coords = coords, plate = plate, model = model and joaat(model) or joaat('sultan') }
    return nextEnt
end
function GetPlayers() local l = {} for id, e in pairs(ents) do if e.type == 1 then l[#l + 1] = tostring(id) end end return l end
local bags = {}
function Player(src) bags[src] = bags[src] or {} return { state = bags[src] } end
function Entity() return { state = {} } end

local sent = {}
function TriggerClientEvent(name, target, ...) sent[#sent + 1] = { name = name, target = target, args = { ... } } end
local net, localH = {}, {}
function RegisterNetEvent(name, fn) net[name] = fn localH[name] = localH[name] or {} table.insert(localH[name], fn) end
function AddEventHandler(name, fn) localH[name] = localH[name] or {} table.insert(localH[name], fn) end
function TriggerEvent(name, ...) for _, fn in ipairs(localH[name] or {}) do fn(...) end end
local function from(src, name, ...) _G.source = src; net[name](...); _G.source = nil end
local function lastSent(name, target)
    for i = #sent, 1, -1 do if sent[i].name == name and (target == nil or sent[i].target == target) then return sent[i] end end
end
local function count(name, target)
    local n = 0
    for _, e in ipairs(sent) do if e.name == name and (target == nil or e.target == target) then n = n + 1 end end
    return n
end

-- ── fake MySQL ──
local vehiclesDb = {
    OWNED1 = { plate = 'OWNED1', vehicle = 'sultan', state = 1, mods = '{}', fuel = 80, engine = 1000, body = 1000 },
    LOT1 = { plate = 'LOT1', vehicle = 'adder', state = 2, mods = '{}', fuel = 50, engine = 700, body = 600 },
}
local dbWrites = {}
MySQL = {
    scalar = { await = function(_, p) return vehiclesDb[p[1]] and 1 or nil end },
    single = { await = function(_, p) local v = vehiclesDb[p[1]] return v and v.state == p[2] and v or nil end },
    query = setmetatable({ await = function(_, p) local l = {} for _, v in pairs(vehiclesDb) do if v.state == p[1] then l[#l + 1] = v end end return l end },
        { __call = function() end }),
    update = function(q, p)
        dbWrites[#dbWrites + 1] = { q = q, p = p }
        local plate = p[#p]
        if vehiclesDb[plate] then vehiclesDb[plate].state = p[1] if q:find('depotprice') then vehiclesDb[plate].depotprice = p[2] end end
    end,
}

-- ── fake inventory, banking, prison, keys ──
local items, opened, viewing, shops, hooks, closed = {}, {}, {}, {}, {}, {}
local inv = {}
function inv:HasItem(src, item, n) return ((items[src] or {})[item] or 0) >= (n or 1) end
function inv:RemoveItem(src, item, n)
    if not inv:HasItem(src, item, n) then return false end
    items[src][item] = items[src][item] - (n or 1)
    return true
end
local added = {}
function inv:AddItem(id, item, n, _, info)
    items[id] = items[id] or {}
    items[id][item] = (items[id][item] or 0) + (n or 1)
    added[#added + 1] = { id = id, item = item, info = info }
    return true
end
function inv:OpenInventory(src, name, data) opened[src] = { name = name, data = data } end
function inv:OpenInventoryById(src, target) viewing[src] = target end
function inv:CloseInventory(src) closed[src] = true end
function inv:CreateShop(shop) shops[shop.name] = shop end
function inv:OpenShop(src, name) opened[src] = { shop = name } end
function inv:AddHook(kind, fn) hooks[kind] = fn return 1 end
function inv:RemoveHook() end
function inv:ClearStash() end
function inv:CreateInventory() end
function inv:GetItemByName(src, name) return (items[src] or {})['@' .. name] end

local invoices, accounts, jailed, released, keysGiven = {}, { police = 10000 }, {}, {}, {}
local banking = {
    CreateInvoice = function(_, opts) invoices[#invoices + 1] = opts return #invoices end,
    RemoveMoney = function(_, account, amount) if (accounts[account] or 0) < amount then return false end accounts[account] = accounts[account] - amount return true end,
}
local prison = {
    Jail = function(_, target, minutes, officer) jailed[#jailed + 1] = { target = target, minutes = minutes, officer = officer } return true end,
    Release = function(_, target) released[#released + 1] = target return true end,
}
local vehiclekeys = { GiveKeys = function(_, src, plate) keysGiven[#keysGiven + 1] = { src = src, plate = plate } end }

local players, callbacks, useable, commands = {}, {}, {}, {}
local spawned = {}
local Weapons = {
    [joaat('weapon_pistol')] = { name = 'weapon_pistol', label = 'Pistol', ammotype = 'AMMO_PISTOL' },
    [joaat('weapon_unarmed')] = { name = 'weapon_unarmed', label = 'Fists' },
}
local Core = {
    Config = { Integrations = { Inventory = 'vanta-inventory' } },
    Shared = { Items = setmetatable({}, { __index = function(_, k) return { name = k } end }), Weapons = Weapons, Vehicles = {} },
    Functions = {}, Commands = {},
}
function Core.Functions.GetPlayer(src) return players[tonumber(src)] end
function Core.Functions.GetPlayerByCitizenId(cid) for _, p in pairs(players) do if p.PlayerData.citizenid == cid then return p end end end
function Core.Functions.CreateCallback(name, fn) callbacks[name] = fn end
function Core.Functions.CreateUseableItem(name, fn) useable[name] = fn end
function Core.Functions.SpawnVehicle(src, model, spot)
    local veh = vehicle(vector3(spot.x, spot.y, spot.z), 'TEMP', model)
    spawned[#spawned + 1] = { src = src, model = model, veh = veh }
    return veh
end
function Core.Commands.Add(name, _, _, _, fn, perm) commands[name] = { fn = fn, perm = perm } end

local exported = {}
exports = setmetatable({}, {
    __call = function(_, name, fn) exported[name] = fn end,
    __index = function(_, name)
        if name == 'vanta-core' then return { GetCoreObject = function() return Core end } end
        if name == 'vanta-inventory' then return inv end
        if name == 'vanta-banking' then return banking end
        if name == 'vanta-prison' then return prison end
        if name == 'vanta-vehiclekeys' then return vehiclekeys end
    end,
})
local function cb(src, name, ...)
    local r1, r2
    callbacks[name](src, function(a, b) r1, r2 = a, b end, ...)
    return r1, r2
end

local function newPlayer(src, pos, job, opts)
    opts = opts or {}
    local p = { PlayerData = {
        source = src, citizenid = 'CID' .. src,
        charinfo = { firstname = 'F' .. src, lastname = 'L' .. src, phone = '555' .. src },
        metadata = { fingerprint = 'FP' .. src, bloodtype = 'O+', licences = { driver = true, weapon = true, business = false }, callsign = 'C-' .. src },
        job = { name = job or 'unemployed', label = job or 'Civ', type = job == 'police' and 'leo' or 'none', onduty = opts.duty ~= false, grade = { level = opts.grade or 0 } },
        money = { cash = opts.cash or 0, bank = 1000 },
    }, Functions = {} }
    function p.Functions.SetMetaData(k, v) p.PlayerData.metadata[k] = v end
    function p.Functions.RemoveMoney(kind, n) if p.PlayerData.money[kind] < n then return false end p.PlayerData.money[kind] = p.PlayerData.money[kind] - n return true end
    function p.Functions.AddMoney(kind, n) p.PlayerData.money[kind] = p.PlayerData.money[kind] + n return true end
    function p.Functions.SetJobDuty(d) p.PlayerData.job.onduty = d end
    players[src] = p
    ents[src] = { type = 1, coords = pos }
    items[src] = {}
    bags[src] = {}
    return p
end
local function moveTo(src, pos) ents[src].coords = pos end

if io.open('../vanta-core/shared/locale.lua') then loadFile('../vanta-core/shared/locale.lua') else
    Locale = { new = function() return { t = function(_, k) return k end } end }
end
loadFile('locales/en.lua')
loadFile('config.lua')
for _, file in ipairs({ 'server/main.lua', 'server/interactions.lua', 'server/evidence.lua', 'server/objects.lua', 'server/vehicle.lua', 'server/commands.lua' }) do
    loadFile(file)
end

local L = Config.Locations
local function at(spot, dx) return vector3(spot.x + (dx or 0), spot.y, spot.z) end
local ORIGIN = vector3(0, 0, 0)
local FAR = vector3(3000, 3000, 30)
local function start(src, kind, args) return cb(src, 'vanta-policejob:server:Start', kind, args) end
local function finish(src, kind) from(src, 'vanta-policejob:server:Finish', kind, true) end

-- ── the old holes are gone ──
for _, name in ipairs({ 'police:server:SetHandcuffStatus', 'police:server:SendTrackerLocation', 'police:server:SyncSpikes',
    'police:server:Impound', 'police:server:TakeOutImpound', 'police:server:FlaggedPlateTriggered', 'evidence:server:ClearBlooddrops',
    'evidence:server:ClearCasings', 'police:server:spawnObject', 'police:server:deleteObject', 'police:server:UpdateCurrentCops',
    'vanta-policejob:server:Alert', 'police:server:UnCuffOnRespawn' }) do
    check('no client event ' .. name, net[name] == nil)
end
check('/fine is left to vanta-banking', commands['fine'] == nil)

-- ── people ──
local cop = newPlayer(1, ORIGIN, 'police', { grade = 4 })
local civ = newPlayer(2, vector3(1, 0, 0), 'unemployed', { cash = 500 })
local bystander = newPlayer(3, vector3(1.5, 0, 0), 'unemployed', { cash = 200 })
local offduty = newPlayer(4, vector3(0, 1, 0), 'police', { duty = false })
local rookie = newPlayer(5, FAR, 'police', { grade = 0 })
local ems = newPlayer(6, FAR, 'ambulance')
items[1] = { handcuffs = 1, empty_evidence_bag = 5 }

check('cop count export counts on-duty police', exported.GetCopCount() == 2)

-- ── cuffs (server state) ──
from(3, 'police:server:CuffPlayer', 2, false)
check('a civilian without cuffs can\'t cuff', civ.PlayerData.metadata.ishandcuffed ~= true)
items[3] = { handcuffs = 1 }
from(3, 'police:server:CuffPlayer', 2, false)
check('a civilian with cuffs can\'t cuff someone whose hands are down', civ.PlayerData.metadata.ishandcuffed ~= true)
from(4, 'police:server:CuffPlayer', 2, false)
check('off-duty police without cuffs can\'t cuff', civ.PlayerData.metadata.ishandcuffed ~= true)
moveTo(2, vector3(10, 0, 0))
from(1, 'police:server:CuffPlayer', 2, false)
check('cuffing from 10 m away is refused', civ.PlayerData.metadata.ishandcuffed ~= true)
moveTo(2, vector3(1, 0, 0))
items[1].handcuffs = 0
advance(3000)
from(1, 'police:server:CuffPlayer', 2, false)
check('a hard cuff needs the handcuffs item', civ.PlayerData.metadata.ishandcuffed ~= true)
items[1].handcuffs = 1
advance(3000)
from(1, 'police:server:CuffPlayer', 2, false)
check('police cuff someone next to them', civ.PlayerData.metadata.ishandcuffed == true and lastSent('vanta-policejob:client:SetCuffed', 2).args[1] == true)
advance(3000)
from(2, 'police:server:CuffPlayer', 3, true)
check('a cuffed person can\'t cuff anyone', bystander.PlayerData.metadata.ishandcuffed ~= true)
advance(3000)
from(3, 'police:server:CuffPlayer', 2, false)
check('a civilian with cuffs can\'t take police cuffs off', civ.PlayerData.metadata.ishandcuffed == true)
local state = cb(2, 'vanta-policejob:server:CuffState')
check('a relogging player is told they are still cuffed', state == true)

-- ── escort ──
from(3, 'police:server:EscortPlayer', 1)
check('you can\'t escort someone who isn\'t cuffed or down', lastSent('police:client:GetEscorted', 1) == nil)
from(1, 'police:server:EscortPlayer', 2)
check('escorting a cuffed person', lastSent('police:client:GetEscorted', 2) ~= nil and Police.EscortedBy(2) == 1)
advance(2000)
from(3, 'police:server:EscortPlayer', 2)
check('someone else can\'t take over an escort', Police.EscortedBy(2) == 1)
advance(2000)
from(1, 'police:server:EscortPlayer', 2)
check('the escort lets go on a second press', Police.EscortedBy(2) == nil and lastSent('police:client:DeEscort', 2) ~= nil)

-- ── vehicles ──
local car = vehicle(vector3(3, 0, 0), 'CAR1')
advance(2000)
from(1, 'police:server:PutPlayerInVehicle', 2)
local put = lastSent('police:client:PutInVehicle', 2)
check('put in the vehicle next to the officer (chosen by the server)', put and put.args[1] == car)
advance(2000)
from(1, 'police:server:PutPlayerInVehicle', 3)
check('only cuffed or downed people can be put in a vehicle', lastSent('police:client:PutInVehicle', 3) == nil)
ents[2].vehicle = car
advance(2000)
from(1, 'police:server:SetPlayerOutVehicle', 2)
check('taking a cuffed person out', lastSent('police:client:SetOutVehicle', 2) ~= nil)
ents[2].vehicle = nil

-- ── search ──
from(3, 'police:server:SearchPlayer', 2)
check('civilians can\'t search', viewing[3] == nil)
from(4, 'police:server:SearchPlayer', 2)
check('off-duty police can\'t search', viewing[4] == nil)
from(1, 'police:server:SearchPlayer', 3)
check('police can\'t search someone who isn\'t cuffed, hands up or down', viewing[1] == nil)
advance(4000)
from(1, 'police:server:SearchPlayer', 2)
check('police search a cuffed person next to them', viewing[1] == 2)
viewing[1] = nil
bags[3].handsup = true
advance(4000)
from(1, 'police:server:SearchPlayer', 3)
check('police search someone with their hands up', viewing[1] == 3)
bags[3].handsup = nil

-- ── seize cash ──
from(3, 'police:server:SeizeCash', 2)
check('civilians can\'t seize cash', civ.PlayerData.money.cash == 500)
advance(4000)
from(1, 'police:server:SeizeCash', 2)
local bag = added[#added]
check('seized cash goes into a money bag with the real amount', civ.PlayerData.money.cash == 0 and bag.item == 'moneybag' and bag.info.cash == 500)
useable['moneybag'](3, { slot = 1, info = { cash = 999999 } })
check('a money bag you don\'t carry gives nothing', bystander.PlayerData.money.cash == 200)

-- ── licenses ──
advance(4000)
from(1, 'police:server:SeizeDriverLicense', 2)
check('seizing the driver license keeps the weapon license', civ.PlayerData.metadata.licences.driver == false and civ.PlayerData.metadata.licences.weapon == true)
commands.grantlicense.fn(5, { '2', 'driver' })
check('a low rank can\'t grant licenses', civ.PlayerData.metadata.licences.driver == false)
commands.grantlicense.fn(1, { '2', 'driver' })
check('a high enough rank can', civ.PlayerData.metadata.licences.driver == true)
commands.grantlicense.fn(1, { '2', 'pilot' })
check('only known license types', civ.PlayerData.metadata.licences.pilot == nil)

-- ── jail ──
from(1, 'police:server:JailPlayer', 2, 99999)
check('a sentence longer than the max is refused', #jailed == 0)
advance(4000)
from(1, 'police:server:JailPlayer', 2, -5)
check('a negative sentence is refused', #jailed == 0)
advance(4000)
from(3, 'police:server:JailPlayer', 2, 10)
check('civilians can\'t jail', #jailed == 0)
moveTo(2, vector3(20, 0, 0))
advance(4000)
from(1, 'police:server:JailPlayer', 2, 10)
check('jailing from far away is refused (vanta-prison doesn\'t check the distance)', #jailed == 0)
moveTo(2, vector3(1, 0, 0))
advance(4000)
from(1, 'police:server:JailPlayer', 3, 10)
check('jailing someone who isn\'t cuffed is refused', #jailed == 0)
advance(4000)
from(1, 'police:server:JailPlayer', 2, 10)
check('jail goes through vanta-prison', jailed[1] and jailed[1].target == 2 and jailed[1].minutes == 10 and jailed[1].officer == 1)
check('jailing takes the cuffs off and sets a record', civ.PlayerData.metadata.ishandcuffed == false and civ.PlayerData.metadata.criminalrecord.hasRecord)
check('jail doesn\'t set injail itself', civ.PlayerData.metadata.injail == nil)
commands.unjail.fn(1, { '2' })
check('/unjail releases through vanta-prison', released[1] == 2)
started['vanta-prison'] = nil
advance(4000)
civ.PlayerData.metadata.ishandcuffed = true
from(1, 'police:server:JailPlayer', 2, 10)
check('without vanta-prison nothing happens', #jailed == 1)
started['vanta-prison'] = true

-- ── fines ──
from(1, 'police:server:BillPlayer', 2, -500)
check('a negative fine is refused', #invoices == 0)
advance(6000)
from(1, 'police:server:BillPlayer', 2, Config.MaxFine + 1)
check('a fine over the max is refused', #invoices == 0)
advance(6000)
from(3, 'police:server:BillPlayer', 2, 100)
check('civilians can\'t fine', #invoices == 0)
advance(6000)
from(1, 'police:server:BillPlayer', 2, 250)
check('fines go to vanta-banking as a fine', invoices[1] and invoices[1].kind == 'fine' and invoices[1].amount == 250 and invoices[1].recipient == 'CID2')

-- ── robbing (timed by the server) ──
local before = civ.PlayerData.money.cash
civ.PlayerData.metadata.ishandcuffed = false
civ.PlayerData.money.cash = 300
local res = start(3, 'rob', { target = 2 })
check('robbing someone with their hands down is refused', res and res.error == 'not_robbable')
bags[2].handsup = true
advance(2000)
res = start(3, 'rob', { target = 2 })
check('robbing someone with their hands up starts', res and res.duration == Config.RobTime[1])
finish(3, 'rob')
check('finishing a robbery early does nothing', civ.PlayerData.money.cash == 300)
advance(2000)
start(3, 'rob', { target = 2 })
advance(Config.RobTime[1])
finish(3, 'rob')
check('a finished robbery takes the cash', civ.PlayerData.money.cash == 0 and bystander.PlayerData.money.cash == 500)
bags[2].handsup = nil
local _ = before

-- ── station ──
from(1, 'qb-policejob:server:stash')
check('the locker only opens at the locker', opened[1] == nil)
moveTo(1, at(L['stash'][1]))
from(4, 'qb-policejob:server:stash')
check('off-duty police can\'t open the locker', opened[4] == nil)
from(1, 'qb-policejob:server:stash')
check('the locker opens for an officer there', opened[1] and opened[1].name == 'policestash_CID1')
opened[1] = nil
moveTo(1, at(L['evidence'][1]))
from(1, 'qb-policejob:server:evidence', 'policestash_CID9')
check('evidence lockers ignore stash names from the client', opened[1] == nil)
from(1, 'qb-policejob:server:evidence', 0)
check('a drawer out of range is refused', opened[1] == nil)
from(1, 'qb-policejob:server:evidence', 12)
check('an evidence drawer opens by number', opened[1] and opened[1].name == '1 | Drawer 12')
opened[1] = nil
moveTo(1, at(L['trash'][1]))
from(2, 'qb-policejob:server:trash')
check('civilians can\'t open the police trash', opened[2] == nil)
from(1, 'qb-policejob:server:trash')
check('the trash opens at the trash', opened[1] and opened[1].name == 'policetrash')

-- ── duty ──
moveTo(4, FAR)
from(4, 'vanta-policejob:server:ToggleDuty')
check('going on duty away from the desk is refused', offduty.PlayerData.job.onduty == false)
moveTo(4, at(L['duty'][1]))
advance(3000)
from(4, 'vanta-policejob:server:ToggleDuty')
check('going on duty at the desk', offduty.PlayerData.job.onduty == true)
offduty.PlayerData.job.onduty = false
moveTo(4, vector3(0, 1, 0))

-- ── armory ──
Police.SetupArmory()
local hook = hooks['ItemBought']
check('armory shops are made per grade', shops['policearmory_1_0'] ~= nil and shops['policearmory_1_3'] ~= nil)
local function shopHas(name, item) for _, i in ipairs(shops[name].items) do if i.name == item then return true end end return false end
check('low grades don\'t get rifles', not shopHas('policearmory_1_0', 'weapon_carbinerifle') and shopHas('policearmory_1_3', 'weapon_carbinerifle'))
moveTo(2, at(L['armory'][1]))
check('civilians can\'t buy from the armory', hook('shop', { toId = 2, shop = { name = 'policearmory_1_0' } }) == false)
moveTo(5, at(L['armory'][1]))
check('a recruit can\'t buy from a higher grade\'s shop', hook('shop', { toId = 5, shop = { name = 'policearmory_1_3' } }) == false)
check('a recruit can buy from their own', hook('shop', { toId = 5, shop = { name = 'policearmory_1_0' } }) ~= false)
moveTo(5, FAR)
check('nobody buys from the armory away from it', hook('shop', { toId = 5, shop = { name = 'policearmory_1_0' } }) == false)
check('other shops are left alone', hook('shop', { toId = 2, shop = { name = 'normalshop' } }) ~= false)
moveTo(1, at(L['armory'][1]))
from(1, 'vanta-policejob:server:OpenArmory')
check('the armory opens the shop for the officer\'s grade', opened[1] and opened[1].shop == 'policearmory_1_3')
Config.ArmoryWhitelist = { 'CID99' }
opened[1] = nil
from(1, 'vanta-policejob:server:OpenArmory')
check('the whitelist is enforced', opened[1] == nil)
Config.ArmoryWhitelist = {}
moveTo(2, vector3(1, 0, 0))

-- ── alerts ──
moveTo(1, ORIGIN)
sent = {}
TriggerEvent('vanta-policejob:server:Alert', 2, 'Vehicle theft <script>', vector3(5, 5, 5))
local alert = lastSent('police:client:policeAlert', 1)
check('server alerts reach on-duty police', alert and alert.args[1].x == 5 and count('police:client:policeAlert') == 2)
check('alert text is cleaned', alert and not alert.args[2]:find('<'))
check('off-duty police and civilians get no alert', lastSent('police:client:policeAlert', 4) == nil and lastSent('police:client:policeAlert', 3) == nil)
TriggerEvent('vanta-policejob:server:Alert', 2, 'again', vector3(5, 5, 5))
check('server alerts about one player are rate limited', count('police:client:policeAlert') == 2)
sent = {}
from(3, 'police:server:policeAlert', 'help')
alert = lastSent('police:client:policeAlert', 1)
check('a client alert uses the sender\'s real position', alert and alert.args[1].x == 1.5)
from(3, 'police:server:policeAlert', 'spam')
check('client alerts are rate limited', count('police:client:policeAlert', 1) == 1)
sent = {}
from(3, 'vanta-policejob:server:Panic')
check('only police can press the panic button', count('police:client:policeAlert') == 0)

-- ── blips ──
sent = {}
Police.UpdateBlips()
check('duty blips go to police and EMS', lastSent('police:client:UpdateBlips', 1) ~= nil and lastSent('police:client:UpdateBlips', 6) ~= nil)
check('civilians never get duty blips', lastSent('police:client:UpdateBlips', 2) == nil and lastSent('police:client:UpdateBlips', 3) == nil)

-- ── evidence ──
ents[3].weapon = joaat('weapon_pistol')
items[3]['@weapon_pistol'] = { info = { serie = 'SER123' } }
sent = {}
from(3, 'evidence:server:CreateCasing', joaat('weapon_pistol'), vector3(9999, 9999, 0))
local casing = lastSent('evidence:client:AddCasing', 1)
check('a casing lands where the shooter really is', casing and math.abs(casing.args[3].x - 1.5) <= 1.5)
check('casings go only to on-duty police', lastSent('evidence:client:AddCasing', 2) == nil)
local casingId = casing and casing.args[1]
from(2, 'evidence:server:CreateBloodDrop', 'CID1', 'AB-', vector3(9999, 0, 0))
local blood = lastSent('evidence:client:AddBlooddrop', 1)
check('blood carries the bleeder\'s own DNA, not one the client names', blood and blood.args[2] == 'CID2')
local status = cb(1, 'police:GetPlayerStatus', 3)
check('shooting leaves gunpowder (set by the server)', status and status[1] == Lang:t('evidence.gunpowder'))
check('civilians can\'t check status', #cb(2, 'police:GetPlayerStatus', 3) == 0)
from(2, 'evidence:server:UpdateStatus', { ['<b>x</b>'] = { time = 100 }, alcohol = { time = 100 } })
local st = cb(1, 'police:GetPlayerStatus', 2)
check('only known status ids are kept', #st == 1 and st[1] == Lang:t('evidence.alcohol'))

from(2, 'evidence:server:AddCasingToInventory', casingId, { serie = 'FAKE' })
check('civilians can\'t bag evidence', items[2].filled_evidence_bag == nil)
moveTo(1, FAR)
from(1, 'evidence:server:AddCasingToInventory', casingId, { serie = 'FAKE' })
check('bagging evidence from far away is refused', items[1].filled_evidence_bag == nil)
moveTo(1, vector3(1.5, 0, 0))
advance(1000)
from(1, 'evidence:server:AddCasingToInventory', casingId, { serie = 'FAKE', street = 'Main <St>' })
local bagged = added[#added]
check('the bag holds the server\'s serial number, not the client\'s', bagged.item == 'filled_evidence_bag' and bagged.info.serie == 'SER123')
check('the street label is cleaned', bagged.info.street == 'Main St')
check('the casing is gone for everyone', lastSent('evidence:client:RemoveCasing', 1) ~= nil)
advance(1000)
from(1, 'evidence:server:AddCasingToInventory', casingId)
check('the same casing can\'t be bagged twice', items[1].filled_evidence_bag == 1)

res = start(2, 'clearBlood', {})
check('civilians can\'t clear blood', res and res.error)
advance(2000)
res = start(1, 'clearBlood', {})
advance(Config.ClearTime)
finish(1, 'clearBlood')
check('police clear the blood around them', lastSent('evidence:client:RemoveBlooddrop', 1) ~= nil)
local list = cb(1, 'vanta-policejob:server:Evidence')
check('the evidence list is for police', cb(2, 'vanta-policejob:server:Evidence') == nil and list and #list.blood == 0)

-- ── DNA and fingerprints ──
moveTo(1, ORIGIN)
commands.takedna.fn(1, { '2' })
check('taking DNA from the person next to you', added[#added].info.dnalabel == Police.DnaHash('CID2'))
moveTo(5, FAR)
advance(4000)
items[5] = { empty_evidence_bag = 1 }
commands.takedna.fn(5, { '2' })
check('DNA from across the map is refused', items[5].empty_evidence_bag == 1)
from(1, 'police:server:showFingerprint', 2)
check('the scanner only works at the scanner', lastSent('police:client:showFingerprint', 2) == nil)
from(3, 'police:server:showFingerprintId')
check('no scan, no fingerprint', lastSent('police:client:showFingerprintId') == nil)
moveTo(1, at(L['fingerprint'][1]))
moveTo(2, at(L['fingerprint'][1], 1))
advance(4000)
from(1, 'police:server:showFingerprint', 2)
from(2, 'police:server:showFingerprintId')
local fp = lastSent('police:client:showFingerprintId', 1)
check('a scan shows the scanned person\'s real fingerprint', fp and fp.args[1] == 'FP2')

-- ── anklets ──
moveTo(1, ORIGIN)
moveTo(2, vector3(1, 0, 0))
civ.PlayerData.metadata.ishandcuffed = true
from(3, 'police:server:SetTracker', 2)
check('civilians can\'t put on anklets', not civ.PlayerData.metadata.tracker)
from(1, 'police:server:SetTracker', 2)
check('police put an anklet on a cuffed person', civ.PlayerData.metadata.tracker == true)
sent = {}
commands.ankletlocation.fn(1, { 'CID2' })
local tr = lastSent('police:client:TrackerMessage', 1)
check('the anklet location is read by the server', tr and tr.args[2].x == 1)

-- ── objects and spikes ──
res = start(2, 'object', { kind = 'cone' })
check('civilians can\'t place objects', res and res.error)
advance(2000)
res = start(1, 'object', { kind = 'nuke' })
check('only configured objects', res and res.error)
advance(2000)
start(1, 'object', { kind = 'cone' })
advance(Config.PlaceTime)
finish(1, 'object')
check('a cone is placed by the server', Police.ObjectCount(1) == 1)
advance(2000)
start(1, 'removeObject', {})
advance(Config.PlaceTime)
moveTo(1, FAR)
finish(1, 'removeObject')
check('an object can\'t be removed from far away', Police.ObjectCount(1) == 1)
moveTo(1, ORIGIN)
advance(2000)
start(1, 'removeObject', {})
advance(Config.PlaceTime)
finish(1, 'removeObject')
check('an officer next to it removes it', Police.ObjectCount(1) == 0)
from(2, 'vanta-policejob:server:PlaceSpike')
check('civilians can\'t place spikes', select(2, Police.ObjectCount(2)) == 0)
for _ = 1, Config.MaxSpikes + 2 do advance(3000) from(1, 'vanta-policejob:server:PlaceSpike') end
check('spikes are capped per officer', select(2, Police.ObjectCount(1)) == Config.MaxSpikes)
advance(3000)
from(1, 'vanta-policejob:server:RemoveSpike')
check('an officer picks up a spike next to them', select(2, Police.ObjectCount(1)) == Config.MaxSpikes - 1)

-- ── vehicles ──
check('civilians get no garage', cb(2, 'vanta-policejob:server:Garage') == nil)
moveTo(1, at(L['vehicle'][1]))
check('a model that isn\'t allowed is refused', cb(1, 'vanta-policejob:server:TakeVehicle', 'rhino') == nil)
advance(6000)
local netId = cb(1, 'vanta-policejob:server:TakeVehicle', 'police')
check('a police car is spawned by the server with keys', netId and keysGiven[#keysGiven].src == 1 and keysGiven[#keysGiven].plate == ents[netId].plate)
moveTo(2, at(L['vehicle'][1]))
check('civilians can\'t take police cars', cb(2, 'vanta-policejob:server:TakeVehicle', 'police') == nil)
moveTo(1, ORIGIN)
advance(6000)
check('the helicopter only at the helipad', cb(1, 'vanta-policejob:server:TakeHelicopter') == nil)

-- impound
local owned = vehicle(vector3(2, 0, 0), 'OWNED1')
moveTo(2, vector3(1, 0, 0))
res = start(2, 'impound', { netId = owned, full = true })
check('civilians can\'t impound', res and res.error)
advance(2000)
res = start(1, 'impound', { netId = owned, full = false, price = Config.MaxDepotPrice + 1 })
check('a depot price over the max is refused', res and res.error == 'depot_price')
advance(2000)
local farCar = vehicle(vector3(50, 0, 0), 'OWNED1')
res = start(1, 'impound', { netId = farCar, full = true })
check('a vehicle far away can\'t be impounded', res and res.error == 'no_vehicle')
advance(2000)
start(1, 'impound', { netId = owned, full = true })
advance(Config.ImpoundTime)
finish(1, 'impound')
check('impounding: the server reads the plate and deletes the car', vehiclesDb.OWNED1.state == 2 and ents[owned] == nil)
check('the impound lot is for officers at the lot', #cb(2, 'police:GetImpoundedVehicles') == 0 and #cb(1, 'police:GetImpoundedVehicles') == 0)
moveTo(1, at(L['impound'][1]))
check('officers at the lot see it', #cb(1, 'police:GetImpoundedVehicles') == 2)
advance(6000)
local out = cb(1, 'vanta-policejob:server:TakeOutImpound', 'LOT1')
check('taking a car out of the lot', out and out.netId and vehiclesDb.LOT1.state == 0)
moveTo(2, at(L['impound'][1]))
check('civilians can\'t take cars out of the lot', cb(2, 'vanta-policejob:server:TakeOutImpound', 'OWNED1') == nil)

-- plates and radar
commands.flagplate.fn(2, { 'BAD1', 'stolen' })
check('civilians can\'t flag plates', not cb(1, 'police:server:IsPlateFlagged', 'BAD1'))
commands.flagplate.fn(1, { 'bad1', 'stolen' })
check('police flag plates', cb(1, 'police:server:IsPlateFlagged', 'BAD1') == true)
check('drivers can\'t ask whether their plate is flagged', cb(2, 'police:server:IsPlateFlagged', 'BAD1') == false)
local badCar = vehicle(Config.Radars[1], 'BAD1')
moveTo(3, Config.Radars[1])
ents[3].vehicle = badCar
ents[badCar].driver = 3
sent = {}
Police.RadarTick()
check('a flagged plate passing a reader alerts police', lastSent('police:client:policeAlert', 1) ~= nil)
Police.RadarTick()
check('one alert per pass', count('police:client:policeAlert', 1) == 1)
ents[3].vehicle = nil

-- spotlight
sent = {}
from(1, 'heli:server:spotlight', true)
check('the spotlight needs the police helicopter', lastSent('heli:client:spotlight') == nil)

-- ── pay tow / lawyer ──
local tow = newPlayer(7, vector3(2, 0, 0), 'tow')
moveTo(1, ORIGIN)
commands.paytow.fn(2, { '7' })
check('civilians can\'t pay the tow driver', tow.PlayerData.money.bank == 1000)
commands.paytow.fn(1, { '7' })
check('the tow driver is paid from the police account', tow.PlayerData.money.bank == 1000 + Config.TowPay and accounts.police == 10000 - Config.TowPay)
commands.paytow.fn(1, { '7' })
check('paying the same person again is on cooldown', tow.PlayerData.money.bank == 1000 + Config.TowPay)
started['vanta-banking'] = nil
local tow2 = newPlayer(8, vector3(2, 1, 0), 'tow')
commands.paytow.fn(1, { '8' })
check('no banking: no money appears from nowhere', tow2.PlayerData.money.bank == 1000)
started['vanta-banking'] = true

-- ── respawn and drop ──
civ.PlayerData.metadata.ishandcuffed = true
TriggerEvent('police:server:UnCuffOnRespawn', 2)
check('respawning at the hospital takes the cuffs off', civ.PlayerData.metadata.ishandcuffed == false)
check('callbacks for duty players: police and EMS only', #cb(2, 'police:GetDutyPlayers') == 0 and #cb(1, 'police:GetDutyPlayers') >= 1)
check('commands that change things check duty', (function() commands.cuff.fn(4, {}) return lastSent('police:client:CuffPlayer', 4) == nil end)())

-- ── every text key exists ──
for _, dir in ipairs({ 'server', 'client' }) do
    for _, name in ipairs({ 'main', 'interactions', 'evidence', 'objects', 'vehicle', 'commands', 'job', 'tracker', 'camera', 'heli' }) do
        local f = io.open(dir .. '/' .. name .. '.lua', 'rb')
        if f then
            local src = f:read('a')
            f:close()
            for key in src:gmatch("Lang:t%('([%w_%.]+)'") do
                if key:sub(-1) ~= '.' then check('English has ' .. key, Lang:t(key) ~= key) end
            end
            for key in src:gmatch("Notify%([%w_%.]+, '([%w_]+%.[%w_]+)'") do check('English has ' .. key, Lang:t(key) ~= key) end
        end
    end
end


-- ── client files and locales parse (loaded, not run) ──
for _, file in ipairs({ 'lib/client.lua', 'lib/zones.lua', 'client/main.lua', 'client/interactions.lua', 'client/job.lua', 'client/evidence.lua',
    'client/objects.lua', 'client/camera.lua', 'client/heli.lua', 'client/tracker.lua', 'fxmanifest.lua' }) do
    local f = assert(io.open(file, 'rb'))
    local src = f:read('a'):gsub('`([^`\n]*)`', "joaat('%1')")
    f:close()
    local fn, err = load(src, '@' .. file, 't')
    check('parses: ' .. file, fn ~= nil, err)
end
for _, lang in ipairs({ 'ar', 'da', 'de', 'es', 'et', 'fi', 'fr', 'it', 'lt', 'nl', 'pt', 'pt-br', 'ro', 'sk', 'th', 'tr' }) do
    local f = io.open('locales/' .. lang .. '.lua', 'rb')
    if f then
        local fn, err = load(f:read('a'), '@' .. lang, 't')
        f:close()
        check('parses: locales/' .. lang .. '.lua', fn ~= nil, err)
    end
end
realPrint(('%d passed, %d failed'):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
