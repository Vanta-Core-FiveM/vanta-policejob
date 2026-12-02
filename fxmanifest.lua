fx_version 'cerulean'
game 'gta5'
lua54 'yes'
name 'vanta-policejob'
author 'Vanta Core (based on qb-policejob by Kakarot)'
description 'The police job for Vanta Core: cuffs, searches, evidence, jail, impound, spikes and more, all checked by the server'
version '2.0.0'
repository 'https://github.com/Vanta-Core-FiveM/vanta-policejob'

-- Resources that use qb-policejob's exports and events keep working.
provide 'qb-policejob'

shared_scripts {
    '@vanta-core/shared/locale.lua',
    'locales/en.lua',
    'locales/*.lua',
    'config.lua',
}

-- No PolyZone, qb-menu or qb-input: lib/zones.lua does the box checks and the menus are in the page.
client_scripts {
    'lib/client.lua',
    'lib/zones.lua',
    'client/main.lua',
    'client/interactions.lua',
    'client/job.lua',
    'client/evidence.lua',
    'client/objects.lua',
    'client/camera.lua',
    'client/heli.lua',
    'client/tracker.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/interactions.lua',
    'server/evidence.lua',
    'server/objects.lua',
    'server/vehicle.lua',
    'server/commands.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/vanta.css',
    'html/police.css',
    'html/icons.js',
    'html/app.js',
}

dependencies {
    'vanta-core',
    'oxmysql',
}
