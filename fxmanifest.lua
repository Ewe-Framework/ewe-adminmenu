-- CFX Settings
fx_version 'cerulean'
game 'gta5'

-- Resource Information
author 'Ewe Framework'
description 'Admin Menu'
url 'https://www.eweframework.dev'
version '0.0.1'

-- Manifest
shared_scripts {
    'config.lua'
}

client_scripts {
    'locales/*.lua',
    'client/main.lua',
    'client/menu.lua',
    'client/menu_players.lua',
    'client/menu_vehicles.lua',
    'client/world.lua',
    'client/movement.lua',
    'client/noclip.lua',
    'client/teleport.lua',
    'client/vehicles.lua',
    'client/tools.lua',
    'client/modifications.lua'
}

server_scripts {
    'locales/*.lua',
    'server/actions.lua',
    'server/world.lua',
    'server/main.lua',
    'server/commands.lua'
}

dependencies {
    'ewe-core',
    'ewe-ui'
}
