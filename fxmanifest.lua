fx_version 'cerulean'
game 'gta5'
name 'rsg-fuel'
author 'RexShack'
version '1.0.0'
repository 'https://github.com/Rexshack-FiveM/rsg-fuel'
description 'RSG fuel for FiveM for GTA V Enhanced: fuel use for every vehicle, pump props, petrol can and prices through rsg-economy'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua' }
client_scripts { 'client/main.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/main.lua' }
files { 'locales/*.json' }
dependencies { 'rsg-core', 'rsg-target', 'oxmysql' }
