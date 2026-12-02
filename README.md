# vanta-policejob

The police job for [Vanta Core](https://github.com/Vanta-Core-FiveM/vanta-core). Forked from qb-policejob.

- **Duty and station:** go on or off duty at the desk, a personal locker, the police trash, evidence lockers
  (one drawer per number), an armory and a fingerprint scanner.
- **Armory:** a vanta-inventory shop with items by grade (`Config.Armory`), and an optional citizen ID
  whitelist (`Config.ArmoryWhitelist`).
- **People:** cuff (hard with handcuffs, soft with `/sc`), escort, carry, put in and take out of a vehicle,
  search, seize cash (into a money bag) and driver licenses, take DNA, anklets with a location ping, jail
  (through vanta-prison) and fines (through vanta-banking).
- **Evidence:** bullet casings, blood drops and fingerprints show for on-duty police aiming a flashlight; `G`
  bags them into an evidence bag. Shooting leaves gunpowder on you. `/clearcasings`, `/clearblood`.
- **Roads:** cones, barriers, signs, tents and lights (`/pobject`), spike strips (`/spikestrip`), impound
  (`/impound`, `/depot [price]`) and the impound lot, flagged plates (`/flagplate`) caught by plate readers.
- **Vehicles:** police cars by grade and a helicopter with a camera, spotlight and rappelling.
- **Alerts:** alerts from other resources and `/911p` show a blip and a notification to on-duty police.
  Police and EMS on duty see each other on the map. Security cameras with `/cam [id]`.

Menus, the input dialog, the fingerprint scanner and the camera overlays use the Vanta UI. No PolyZone,
qb-menu, qb-input, progressbar, jQuery, Vue or CDNs.

Doors are not handled: there is no Vanta door lock resource yet, so the stormram does nothing on its own.

## Requirements

- [vanta-core](https://github.com/Vanta-Core-FiveM/vanta-core) and [oxmysql](https://github.com/overextended/oxmysql)
- [vanta-inventory](https://github.com/Vanta-Core-FiveM/vanta-inventory): lockers, searches, evidence bags, the armory

### Optional

- [vanta-target](https://github.com/Vanta-Core-FiveM/vanta-target): station points, garages, options on players
  and removing spike strips use target. Without it, or with `setr UseTarget false`, the station uses [E] prompts
- [vanta-prison](https://github.com/Vanta-Core-FiveM/vanta-prison): needed for `/jail` and `/unjail`
- [vanta-banking](https://github.com/Vanta-Core-FiveM/vanta-banking): fines, and `/paytow` / `/paylawyer`
  (paid from the `police` account)
- [vanta-vehiclekeys](https://github.com/Vanta-Core-FiveM/vanta-vehiclekeys): keys for police vehicles
- [vanta-smallresources](https://github.com/Vanta-Core-FiveM/vanta-smallresources): `/handsup`, so people
  with their hands up can be searched
- [vanta-ambulancejob](https://github.com/Vanta-Core-FiveM/vanta-ambulancejob): who is down, and uncuffing on respawn

## Installation

Put this folder in your `resources` directory and add, after `vanta-core` and `vanta-inventory`:

```cfg
ensure vanta-policejob
```

It also answers to the `qb-policejob` name. Settings are in `config.lua`; the jobs that count as police are in
`Config.Jobs` (just `police` by default), the locations in `Config.Locations`.

### Commands

`/cuff`, `/sc`, `/escort`, `/search`, `/seizecash`, `/takedrivinglicense`, `/takedna [id]`, `/jail`,
`/unjail [id]`, `/anklet`, `/ankletlocation [citizenid]`, `/grantlicense [id] [type]`,
`/revokelicense [id] [type]`, `/spikestrip`, `/pobject [cone|barrier|roadsign|tent|light|delete]`,
`/clearcasings`, `/clearblood`, `/impound`, `/depot [price]`, `/flagplate [plate] [reason]`,
`/unflagplate [plate]`, `/plateinfo [plate]`, `/cam [id]`, `/paytow [id]`, `/paylawyer [id]`,
`/callsign [name]`, `/911p [message]`. Fines are `/fine` in vanta-banking.

### For other resources

```lua
-- server: alert on-duty police (rate limited per player; coords optional, the player's position is used)
TriggerEvent('vanta-policejob:server:Alert', source, 'Vehicle theft', coords)

exports['vanta-policejob']:GetCopCount()          -- on-duty police
exports['vanta-policejob']:IsHandcuffed(source)   -- server
exports['vanta-policejob']:IsPolice(source)       -- on-duty police?
exports['vanta-policejob']:Alert(coords, message) -- an alert with no player behind it
```

On the client, `exports['vanta-policejob']:IsHandcuffed()`. The client events radial menus use
(`police:client:CuffPlayer`, `police:client:EscortPlayer`, `police:client:SearchPlayer`,
`police:client:spawnCone`, `police:client:SendPoliceEmergencyAlert`...) still work, and the
`police:SetCopCount` broadcast is kept.

## Security

The server decides. Every action checks the job (`Config.Jobs`), duty, grade where it matters, that the other
person is online and within a few metres (from the real ped positions), their state, and a rate limit. The cuff
state lives on the server (metadata `ishandcuffed`): a client can't uncuff itself and relogging keeps the cuffs
on. People can only be searched or have their cash seized when they're cuffed, have their hands up or are down;
only cuffed or downed people can be escorted or put in a vehicle. Placing objects, clearing evidence,
impounding and robbing are started and finished on the server, which times them. Props, spikes and police
vehicles are created by the server, and keys are given by the server. Evidence positions, DNA and serial
numbers come from the server.

### Changes from qb-policejob

Each of these let a cheater (any player sending events) do something:

1. `police:server:SetHandcuffStatus` let anyone uncuff themselves, and cuff state was decided by the cuffed
   player's own client.
2. `qb-policejob:server:evidence` opened any stash name a client sent: any officer could open anyone's
   locker or any house stash.
3. `police:server:Impound` had no job or distance check: anyone could impound any owned vehicle by plate
   from anywhere, with any depot price (even negative) and any damage values.
4. `police:server:TakeOutImpound` had no job check, and `police:GetImpoundedVehicles` listed every impounded
   car and its owner to anyone.
5. `police:server:BillPlayer` took any price (a negative fine gave money); `/fine` charged with no distance
   check. Fines now go through vanta-banking's invoices.
6. `police:server:JailPlayer` took any time (negative or years) and didn't need the person to be cuffed.
7. `police:server:SeizeCash`, `police:server:SearchPlayer` and `police:server:SeizeDriverLicense` worked on
   anyone close, cuffed or not (seizing licenses had no job check at all), and `police:server:RobPlayer`
   took all of anyone's cash with no check of their state or timing.
8. `police:server:EscortPlayer` let police drag anyone, and anyone could steal an escort.
9. `police:server:SetTracker` had no job check; `police:server:SendTrackerLocation` let anyone send any
   officer a fake location.
10. `police:server:showFingerprint` let anyone force the fingerprint screen (and mouse focus) on anyone.
11. `police:server:spawnObject` / `deleteObject` had no job check (spawn props anywhere, delete any of them);
    `police:server:SyncSpikes` sent any table to every client.
12. `evidence:server:CreateBloodDrop` took the DNA from the client (frame anyone);
    `evidence:server:CreateCasing` took any position; picking up evidence took the bag's contents (serial,
    DNA) from the client, with no job or distance check; `ClearBlooddrops` / `ClearCasings` let anyone wipe
    all evidence on the map.
13. `police:server:FlaggedPlateTriggered` let anyone send police alerts with any position and text, and
    `police:server:IsPlateFlagged` told any driver whether their plate was flagged. Plate readers now run on
    the server.
14. `police:server:policeAlert` had no rate limit; `/911p` neither.
15. Duty blips (every officer's and medic's position) were sent to every player.
16. `police:GetPlayerStatus` and `police:server:isPlayerDead` answered about anyone, from anywhere.
17. `/paytow` and `/paylawyer` created $500 from nothing, as often as anyone liked, for someone anywhere.
18. `heli:server:spotlight` was sent to everyone from anyone.
19. Anyone could set any `/callsign` (shown on duty maps), and `/takedna` had no distance check.

Other fixes: seizing a driver license also wiped the weapon license; the money bag's police check never
worked (`not job.type == 'leo'`); casings were never stored on the server, so picked-up ones came back; the
Dutch locale never loaded; the evidence-locker input and jail input needed qb-input, the garages qb-menu and PolyZone.

Removed: the qb-phone alerts and billing mail, the qb-clothing call (vanta-clothing is used), the client
plate reader (`client/anpr.lua`), Vue, jQuery, Bootstrap, the tablet image and the radar CSS left over without
any radar code.

## Testing

```sh
lua tools/test_server.lua
node --check html/app.js
```

Runs the server code against fake natives (350 checks: every hole above, cuffs, escorts, vehicles, searching,
seizing, licenses, jail, fines, robbing, the station, duty, the armory, alerts, blips, evidence, DNA,
fingerprints, anklets, objects, spikes, garage, impound, plate readers, payments, every English text, and that
the client files and locales parse).

## Credits

Based on qb-policejob by Kakarot and the QBCore Framework team; their history is kept in this repository's git log.

## License

    vanta-policejob
    Copyright (C) 2026 Vanta Core contributors

    Based on qb-policejob, QBCore Framework
    Copyright (C) 2021 Joshua Eger

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program.  If not, see <https://www.gnu.org/licenses/>
