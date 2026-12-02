Config = {}

-- ── General ────────────────────────────────────────────────────────────────
Config.UseTarget = GetConvar('UseTarget', 'true') ~= 'false' and GetResourceState('vanta-target') ~= 'missing' -- vanta-target interactions (on by default; `setr UseTarget false` in server.cfg for [E] prompts)
Config.Jobs = { police = true }   -- Jobs that count as police (add 'sheriff' etc. here). Checked on the server for every action.
Config.FuelResources = { 'vanta-fuel', 'LegacyFuel', 'cdn-fuel', 'ps-fuel', 'qb-fuel' } -- the first one running fills job vehicles

-- ── Distances (checked on the server) ──────────────────────────────────────
Config.InteractDistance = 2.5     -- cuff, escort, search, seize, jail, bill, anklet, DNA, fingerprint
Config.VehicleDistance = 5.0      -- putting someone in or taking them out of a vehicle, impounding
Config.LocationDistance = 3.0     -- duty, stash, trash, evidence lockers, armory, fingerprint scanner
Config.GarageDistance = 10.0      -- garage, helipad and impound spots
Config.EvidenceDistance = 2.5     -- picking up a casing, blood drop or fingerprint
Config.ClearEvidenceRadius = 10.0 -- /clearcasings and /clearblood clear this far around you

-- ── Restraints ─────────────────────────────────────────────────────────────
Config.HandCuffItem = 'handcuffs'  -- Needed for a hard cuff (/cuff), and by anyone who isn't on-duty police to cuff at all
Config.CiviliansCanCuff = true     -- Anyone with handcuffs can cuff someone who has their hands up or is down
Config.SearchStates = { cuffed = true, handsup = true, down = true } -- What a person must be for police to search them or seize their cash
Config.AnkletNeedsCuffs = true     -- Only put an anklet on (or take one off) someone who is cuffed

-- ── Ranks ──────────────────────────────────────────────────────────────────
Config.LicenseRank = 2             -- Grade needed to grant or revoke licenses
Config.Licenses = { 'driver', 'weapon' } -- License types that can be granted or revoked
Config.ImpoundRank = 0             -- Grade needed to impound (/impound, /depot) and release impounded vehicles
Config.HelicopterRank = 0          -- Grade needed to take the helicopter

-- ── Jail, fines, payments ──────────────────────────────────────────────────
Config.MaxJailTime = 120           -- Most months (minutes) one sentence can be
Config.JailNeedsCuffs = true       -- The person must be cuffed to be jailed
Config.MaxFine = 50000             -- Most a single fine from the fine menu can be (sent as a vanta-banking fine)
Config.FineAccount = 'police'      -- vanta-banking account fines are paid into
Config.MaxDepotPrice = 10000       -- Most a /depot price can be
Config.TowPay = 500                -- /paytow amount (paid from the police account in vanta-banking)
Config.LawyerPay = 500             -- /paylawyer amount (paid from the police account in vanta-banking)
Config.PayCooldown = 600           -- Seconds before the same tow driver or lawyer can be paid again

-- ── Alerts ─────────────────────────────────────────────────────────────────
Config.AlertCooldown = 30          -- Seconds between alerts one player can send (/911p, police:server:policeAlert, panic button)
Config.ServerAlertCooldown = 5     -- Seconds between alerts other resources raise about the same player
Config.MaxAlertLength = 150        -- Longest alert text

-- ── Objects, spikes, timed actions ─────────────────────────────────────────
Config.MaxSpikes = 5               -- Spike strips one officer can have out
Config.SpikeItem = nil             -- Item a spike strip uses up (e.g. 'spikestrip'); nil: none needed
Config.MaxObjects = 10             -- Cones, barriers... one officer can have out
Config.PlaceTime = 2500            -- Milliseconds to place or remove an object
Config.ClearTime = 5000            -- Milliseconds to clear casings or blood
Config.ImpoundTime = 5000          -- Milliseconds to impound a vehicle
Config.RobTime = { 5000, 7000 }    -- Milliseconds to rob someone (picked by the server)
Config.MaxEvidence = 300           -- Most casings / blood drops / fingerprints kept at once (the oldest go first)

Config.Objects = {
    cone = { model = `prop_roadcone02a`, freeze = false },
    barrier = { model = `prop_barrier_work06a`, freeze = true },
    roadsign = { model = `prop_snow_sign_road_06g`, freeze = true },
    tent = { model = `prop_gazebo_03`, freeze = true },
    light = { model = `prop_worklight_03b`, freeze = true },
}
Config.SpikeModel = `p_ld_stinger_s`

-- ── Vehicles ───────────────────────────────────────────────────────────────
Config.PoliceHelicopter = 'polmav'
Config.PlatePrefix = 'LSPD'        -- Job vehicle plates: prefix + 4 digits (8 characters at most)
Config.HeliPlatePrefix = 'ZULU'

-- Put in the trunk of every police car taken from the garage (needs vanta-inventory)
Config.CarItems = {
    { name = 'heavyarmor', amount = 2 },
    { name = 'empty_evidence_bag', amount = 10 },
    { name = 'police_stormram', amount = 1 },
}
Config.TrunkSize = { maxweight = 120000, slots = 40 }

Config.AuthorizedVehicles = {
    -- Grade 0 and higher
    [0] = {
        police = 'Police Car 1',
        police2 = 'Police Car 2',
        police3 = 'Police Car 3',
        police4 = 'Police Car 4',
        policeb = 'Police Car 5',
        policet = 'Police Car 6',
        sheriff = 'Sheriff Car 1',
        sheriff2 = 'Sheriff Car 2',
    },
}

-- Extras and livery per model (applied by the client that takes the vehicle out)
Config.VehicleSettings = {
    -- police = { extras = { ['1'] = true, ['2'] = false }, livery = 1 },
}

-- ── Armory: a vanta-inventory shop; every purchase checks job, duty, grade and place on the server ──
Config.ArmoryWhitelist = {}        -- Citizen IDs allowed to use the armory; empty: every officer
Config.Armory = {
    { name = 'weapon_pistol', price = 0, amount = 250, grade = 0 },
    { name = 'weapon_stungun', price = 0, amount = 250, grade = 0 },
    { name = 'weapon_nightstick', price = 0, amount = 250, grade = 0 },
    { name = 'weapon_flashlight', price = 0, amount = 250, grade = 0 },
    { name = 'pistol_ammo', price = 0, amount = 1000, grade = 0 },
    { name = 'handcuffs', price = 0, amount = 250, grade = 0 },
    { name = 'empty_evidence_bag', price = 0, amount = 1000, grade = 0 },
    { name = 'radio', price = 0, amount = 250, grade = 0 },
    { name = 'ifaks', price = 0, amount = 250, grade = 0 },
    { name = 'bandage', price = 0, amount = 250, grade = 0 },
    { name = 'armor', price = 0, amount = 250, grade = 0 },
    { name = 'heavyarmor', price = 0, amount = 250, grade = 1 },
    { name = 'weapon_pumpshotgun', price = 0, amount = 100, grade = 1 },
    { name = 'shotgun_ammo', price = 0, amount = 500, grade = 1 },
    { name = 'weapon_smg', price = 0, amount = 100, grade = 2 },
    { name = 'smg_ammo', price = 0, amount = 500, grade = 2 },
    { name = 'weapon_carbinerifle', price = 0, amount = 100, grade = 3 },
    { name = 'rifle_ammo', price = 0, amount = 500, grade = 3 },
}

Config.AmmoLabels = {
    AMMO_PISTOL = '9x19mm parabellum bullet',
    AMMO_SMG = '9x19mm parabellum bullet',
    AMMO_RIFLE = '7.62x39mm bullet',
    AMMO_MG = '7.92x57mm mauser bullet',
    AMMO_SHOTGUN = '12-gauge bullet',
    AMMO_SNIPER = 'Large caliber bullet',
}

-- ── Locations ──────────────────────────────────────────────────────────────
Config.EvidenceDrawers = 999       -- Drawers per evidence locker
Config.Locations = {
    duty = {
        vector3(440.085, -974.924, 30.689),
        vector3(-449.811, 6012.909, 31.815),
    },
    vehicle = {
        vector4(448.159, -1017.41, 28.562, 90.654),
        vector4(471.13, -1024.05, 28.17, 274.5),
        vector4(-455.39, 6002.02, 31.34, 87.93),
    },
    stash = {
        vector3(453.075, -980.124, 30.889),
    },
    impound = {
        vector4(436.68, -1007.42, 27.32, 180.0),
        vector4(-436.14, 5982.63, 31.34, 136.0),
    },
    helicopter = {
        vector4(449.168, -981.325, 43.691, 87.234),
        vector4(-475.43, 5988.353, 31.716, 31.34),
    },
    armory = {
        vector3(462.23, -981.12, 30.68),
    },
    trash = {
        vector3(439.0907, -976.746, 30.776),
    },
    fingerprint = {
        vector3(460.9667, -989.180, 24.92),
    },
    evidence = {
        vector3(442.1722, -996.067, 30.689),
        vector3(451.7031, -973.232, 30.689),
        vector3(455.1456, -985.462, 30.689),
    },
    stations = {
        { label = 'Police Station', coords = vector4(428.23, -984.28, 29.76, 3.5) },
        { label = 'Prison', coords = vector4(1845.903, 2585.873, 45.672, 272.249) },
        { label = 'Police Station Paleto', coords = vector4(-451.55, 6014.25, 31.716, 223.81) },
    },
}


Config.SecurityCameras = {
    hideradar = false,
    cameras = {
        [1] = { label = 'Pacific Bank CAM#1', coords = vector3(257.45, 210.07, 109.08), r = { x = -25.0, y = 0.0, z = 28.05 }, canRotate = false, isOnline = true },
        [2] = { label = 'Pacific Bank CAM#2', coords = vector3(232.86, 221.46, 107.83), r = { x = -25.0, y = 0.0, z = -140.91 }, canRotate = false, isOnline = true },
        [3] = { label = 'Pacific Bank CAM#3', coords = vector3(252.27, 225.52, 103.99), r = { x = -35.0, y = 0.0, z = -74.87 }, canRotate = false, isOnline = true },
        [4] = { label = 'Limited Ltd Grove St. CAM#1', coords = vector3(-53.1433, -1746.714, 31.546), r = { x = -35.0, y = 0.0, z = -168.9182 }, canRotate = false, isOnline = true },
        [5] = { label = "Rob's Liqour Prosperity St. CAM#1", coords = vector3(-1482.9, -380.463, 42.363), r = { x = -35.0, y = 0.0, z = 79.53281 }, canRotate = false, isOnline = true },
        [6] = { label = "Rob's Liqour San Andreas Ave. CAM#1", coords = vector3(-1224.874, -911.094, 14.401), r = { x = -35.0, y = 0.0, z = -6.778894 }, canRotate = false, isOnline = true },
        [7] = { label = 'Limited Ltd Ginger St. CAM#1', coords = vector3(-718.153, -909.211, 21.49), r = { x = -35.0, y = 0.0, z = -137.1431 }, canRotate = false, isOnline = true },
        [8] = { label = '24/7 Supermarkt Innocence Blvd. CAM#1', coords = vector3(23.885, -1342.441, 31.672), r = { x = -35.0, y = 0.0, z = -142.9191 }, canRotate = false, isOnline = true },
        [9] = { label = "Rob's Liqour El Rancho Blvd. CAM#1", coords = vector3(1133.024, -978.712, 48.515), r = { x = -35.0, y = 0.0, z = -137.302 }, canRotate = false, isOnline = true },
        [10] = { label = 'Limited Ltd West Mirror Drive CAM#1', coords = vector3(1151.93, -320.389, 71.33), r = { x = -35.0, y = 0.0, z = -119.4468 }, canRotate = false, isOnline = true },
        [11] = { label = '24/7 Supermarkt Clinton Ave CAM#1', coords = vector3(383.402, 328.915, 105.541), r = { x = -35.0, y = 0.0, z = 118.585 }, canRotate = false, isOnline = true },
        [12] = { label = 'Limited Ltd Banham Canyon Dr CAM#1', coords = vector3(-1832.057, 789.389, 140.436), r = { x = -35.0, y = 0.0, z = -91.481 }, canRotate = false, isOnline = true },
        [13] = { label = "Rob's Liqour Great Ocean Hwy CAM#1", coords = vector3(-2966.15, 387.067, 17.393), r = { x = -35.0, y = 0.0, z = 32.92229 }, canRotate = false, isOnline = true },
        [14] = { label = '24/7 Supermarkt Ineseno Road CAM#1', coords = vector3(-3046.749, 592.491, 9.808), r = { x = -35.0, y = 0.0, z = -116.673 }, canRotate = false, isOnline = true },
        [15] = { label = '24/7 Supermarkt Barbareno Rd. CAM#1', coords = vector3(-3246.489, 1010.408, 14.705), r = { x = -35.0, y = 0.0, z = -135.2151 }, canRotate = false, isOnline = true },
        [16] = { label = '24/7 Supermarkt Route 68 CAM#1', coords = vector3(539.773, 2664.904, 44.056), r = { x = -35.0, y = 0.0, z = -42.947 }, canRotate = false, isOnline = true },
        [17] = { label = "Rob's Liqour Route 68 CAM#1", coords = vector3(1169.855, 2711.493, 40.432), r = { x = -35.0, y = 0.0, z = 127.17 }, canRotate = false, isOnline = true },
        [18] = { label = '24/7 Supermarkt Senora Fwy CAM#1', coords = vector3(2673.579, 3281.265, 57.541), r = { x = -35.0, y = 0.0, z = -80.242 }, canRotate = false, isOnline = true },
        [19] = { label = '24/7 Supermarkt Alhambra Dr. CAM#1', coords = vector3(1966.24, 3749.545, 34.143), r = { x = -35.0, y = 0.0, z = 163.065 }, canRotate = false, isOnline = true },
        [20] = { label = '24/7 Supermarkt Senora Fwy CAM#2', coords = vector3(1729.522, 6419.87, 37.262), r = { x = -35.0, y = 0.0, z = -160.089 }, canRotate = false, isOnline = true },
        [21] = { label = 'Fleeca Bank Hawick Ave CAM#1', coords = vector3(309.341, -281.439, 55.88), r = { x = -35.0, y = 0.0, z = -146.1595 }, canRotate = false, isOnline = true },
        [22] = { label = 'Fleeca Bank Legion Square CAM#1', coords = vector3(144.871, -1043.044, 31.017), r = { x = -35.0, y = 0.0, z = -143.9796 }, canRotate = false, isOnline = true },
        [23] = { label = 'Fleeca Bank Hawick Ave CAM#2', coords = vector3(-355.7643, -52.506, 50.746), r = { x = -35.0, y = 0.0, z = -143.8711 }, canRotate = false, isOnline = true },
        [24] = { label = 'Fleeca Bank Del Perro Blvd CAM#1', coords = vector3(-1214.226, -335.86, 39.515), r = { x = -35.0, y = 0.0, z = -97.862 }, canRotate = false, isOnline = true },
        [25] = { label = 'Fleeca Bank Great Ocean Hwy CAM#1', coords = vector3(-2958.885, 478.983, 17.406), r = { x = -35.0, y = 0.0, z = -34.69595 }, canRotate = false, isOnline = true },
        [26] = { label = 'Paleto Bank CAM#1', coords = vector3(-102.939, 6467.668, 33.424), r = { x = -35.0, y = 0.0, z = 24.66 }, canRotate = false, isOnline = true },
        [27] = { label = 'Del Vecchio Liquor Paleto Bay', coords = vector3(-163.75, 6323.45, 33.424), r = { x = -35.0, y = 0.0, z = 260.00 }, canRotate = false, isOnline = true },
        [28] = { label = "Don's Country Store Paleto Bay CAM#1", coords = vector3(166.42, 6634.4, 33.69), r = { x = -35.0, y = 0.0, z = 32.00 }, canRotate = false, isOnline = true },
        [29] = { label = "Don's Country Store Paleto Bay CAM#2", coords = vector3(163.74, 6644.34, 33.69), r = { x = -35.0, y = 0.0, z = 168.00 }, canRotate = false, isOnline = true },
        [30] = { label = "Don's Country Store Paleto Bay CAM#3", coords = vector3(169.54, 6640.89, 33.69), r = { x = -35.0, y = 0.0, z = 5.78 }, canRotate = false, isOnline = true },
        [31] = { label = 'Vangelico Jewelery CAM#1', coords = vector3(-627.54, -239.74, 40.33), r = { x = -35.0, y = 0.0, z = 5.78 }, canRotate = true, isOnline = true },
        [32] = { label = 'Vangelico Jewelery CAM#2', coords = vector3(-627.51, -229.51, 40.24), r = { x = -35.0, y = 0.0, z = -95.78 }, canRotate = true, isOnline = true },
        [33] = { label = 'Vangelico Jewelery CAM#3', coords = vector3(-620.3, -224.31, 40.23), r = { x = -35.0, y = 0.0, z = 165.78 }, canRotate = true, isOnline = true },
        [34] = { label = 'Vangelico Jewelery CAM#4', coords = vector3(-622.57, -236.3, 40.31), r = { x = -35.0, y = 0.0, z = 5.78 }, canRotate = true, isOnline = true },
    },
}

Config.EnableRadars = true -- Plate readers: a flagged plate driving past one alerts the police (worked out by the server)
Config.Radars = {
    vector3(1051.42, 331.11, 84.00),
    vector3(544.43, -373.24, 33.14),
    vector3(-2612.10, 2940.81, 16.67),
    vector3(287.94, -517.44, 42.89),
    vector3(2792.73, 4407.68, 48.44),
    vector3(577.11, -1028.32, 37.07),
    vector3(114.83, -797.89, 30.97),
    vector3(74.33, -163.30, 54.67),
    vector3(28.19, -971.05, 28.96),
}
