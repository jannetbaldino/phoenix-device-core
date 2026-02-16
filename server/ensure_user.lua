local cached = {}

local function getCitizenId(src)
  local player = exports.qbx_core:GetPlayer(src)
  if not player or not player.PlayerData or not player.PlayerData.citizenid then
    return nil
  end
  return tostring(player.PlayerData.citizenid)
end

local function randomPhone()
  return tostring(math.random(1000000, 9999999))
end

local function phoneExists(phone)
  local rows = exports.oxmysql:executeSync(
    'SELECT 1 FROM device_users WHERE phone_number = ? LIMIT 1',
    { phone }
  )
  return rows and rows[1] ~= nil
end

local function generateUniquePhone()
  for _ = 1, 50 do
    local p = randomPhone()
    if not phoneExists(p) then
      return p
    end
  end
  return tostring(7000000 + (os.time() % 2000000))
end

local function ensureTable()
  exports.oxmysql:executeSync([[
    CREATE TABLE IF NOT EXISTS device_users (
      character_id VARCHAR(64) NOT NULL,
      phone_number VARCHAR(32) NOT NULL,
      settings LONGTEXT NULL,
      PRIMARY KEY (character_id),
      UNIQUE KEY uniq_phone (phone_number)
    )
  ]])
end

local function EnsureUser(src)
  ensureTable()

  local citizenid = getCitizenId(src)
  if not citizenid then return nil end

  if cached[citizenid] then
    return cached[citizenid]
  end

  local rows = exports.oxmysql:executeSync(
    'SELECT character_id, phone_number, settings FROM device_users WHERE character_id = ? LIMIT 1',
    { citizenid }
  )

  local row = rows and rows[1] or nil

  if not row then
    local phone = generateUniquePhone()
    local settings = json.encode({ ringtone = 'default', text_tone = 'default' })

    exports.oxmysql:insertSync(
      'INSERT INTO device_users (character_id, phone_number, settings) VALUES (?, ?, ?)',
      { citizenid, phone, settings }
    )

    row = {
      character_id = citizenid,
      phone_number = phone,
      settings = settings
    }
  end

  cached[citizenid] = row
  return row
end

exports('EnsureUser', EnsureUser)

AddEventHandler('playerDropped', function()
  local src = source
  local citizenid = getCitizenId(src)
  if citizenid then
    cached[citizenid] = nil
  end
end)
