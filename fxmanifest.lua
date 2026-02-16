fx_version 'cerulean'
game 'gta5'

lua54 'yes'

description 'PRP Device Core (shared backend for phone + tablet)'

shared_scripts {
  '@ox_lib/init.lua',
  'shared/config.lua'
}

server_scripts {
  --'@oxmysql/lib/MySQL.lua',
  'server/db.lua',
  'server/services/notifications.lua',
  'server/services/messages.lua',
  'server/services/calls.lua',
  'server/api.lua',
  --'server/ensure_user.lua'
}

client_scripts {
  'client/bridge.lua',
  'client/events.lua',
  'client/voice.lua'
}

dependencies {
  'ox_lib',
  'oxmysql',
  'qbx_core',
  'Renewed-Banking'
}
