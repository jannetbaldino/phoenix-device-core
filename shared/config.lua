Config = {}

-- Keybinds / commands
Config.PhoneCommand = 'phone'
Config.TabletCommand = 'tablet'
Config.PhoneKeybind = 'F7'
Config.TabletKeybind = 'F2'

-- If you want the phone number to come from another system later, you can.
-- For now we generate/assign one if missing.
Config.PhoneNumberPrefix = '420'
Config.PhoneNumberDigits = 7

-- Notifications
Config.MaxUnreadNotifications = 50

-- Messaging
Config.MaxMessagesPerConversation = 200

-- Permissions example (tablet job apps)
Config.TabletAllowedJobs = {
  police = true,
  sheriff = true,
  ambulance = true,
  mechanic = true,
}

Config.Ringtones = {
  { id = 'default', label = 'Default' },
  { id = 'classic', label = 'Classic' },
  { id = 'beep', label = 'Beep' },
  { id = 'vibrate', label = 'Vibrate Only' },
}

Config.TextTones = {
  { id = 'default', label = 'Default' },
  { id = 'ping', label = 'Ping' },
  { id = 'pop', label = 'Pop' },
  { id = 'none', label = 'Silent' },
}

