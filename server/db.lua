-- server/db.lua
-- oxmysql-only wrapper + table setup + EnsureUser / GetCharacterId

DB = DB or {}

local function oxAwait(fn, sql, params)
  local p = promise.new()
  params = params or {}

  local ok, err = pcall(function()
    exports.oxmysql[fn](exports.oxmysql, sql, params, function(result)
      p:resolve(result)
    end)
  end)

  if not ok then
    p:reject(err)
  end

  return Citizen.Await(p)
end

function DB.query(sql, params)
  return oxAwait('query', sql, params)
end

function DB.execute(sql, params)
  return oxAwait('execute', sql, params)
end

function DB.single(sql, params)
  local rows = oxAwait('query', sql, params) or {}
  return rows[1]
end

function DB.scalar(sql, params)
  return oxAwait('scalar', sql, params)
end

function DB.insert(sql, params)
  return oxAwait('insert', sql, params)
end

function DB.update(sql, params)
  return oxAwait('update', sql, params)
end

local function ensureTables()
  -- Users
  DB.query([[ 
    CREATE TABLE IF NOT EXISTS device_users (
      character_id VARCHAR(64) NOT NULL,
      phone_number VARCHAR(32) NOT NULL,
      settings JSON NULL,
      PRIMARY KEY (character_id),
      UNIQUE KEY uniq_phone_number (phone_number)
    )
  ]])

  -- Notifications
  DB.query([[ 
    CREATE TABLE IF NOT EXISTS device_notifications (
      id INT NOT NULL AUTO_INCREMENT,
      character_id VARCHAR(64) NOT NULL,
      type VARCHAR(64) NOT NULL,
      payload JSON NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      read_at TIMESTAMP NULL,
      PRIMARY KEY (id),
      INDEX idx_char_read (character_id, read_at)
    )
  ]])

  -- Conversations
  DB.query([[ 
    CREATE TABLE IF NOT EXISTS device_conversations (
      id INT NOT NULL AUTO_INCREMENT,
      owner_character_id VARCHAR(64) NOT NULL,
      peer_number VARCHAR(32) NOT NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (id),
      UNIQUE KEY uniq_owner_peer (owner_character_id, peer_number)
    )
  ]])

  -- Messages
  DB.query([[ 
    CREATE TABLE IF NOT EXISTS device_messages (
      id INT NOT NULL AUTO_INCREMENT,
      conversation_id INT NOT NULL,
      sender_number VARCHAR(32) NOT NULL,
      body TEXT NOT NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      read_at TIMESTAMP NULL,
      PRIMARY KEY (id),
      INDEX idx_conv_time (conversation_id, created_at),
      CONSTRAINT fk_device_messages_conversation
        FOREIGN KEY (conversation_id) REFERENCES device_conversations(id)
        ON DELETE CASCADE
    )
  ]])
end

CreateThread(function()
  ensureTables()
end)

local function randomNumberString(prefix, digits)
  local max = 10 ^ digits
  local n = math.random(0, max - 1)
  return string.format('%s%0' .. tostring(digits) .. 'd', prefix, n)
end

local function getCharacterId(src)
  local player = exports.qbx_core:GetPlayer(src)
  if not player then return nil end

  local charinfo = player.PlayerData and player.PlayerData.charinfo
  local cid = (player.PlayerData and (player.PlayerData.citizenid or player.PlayerData.characterId))
  if cid then return tostring(cid) end
  if charinfo and (charinfo.citizenid or charinfo.characterId) then
    return tostring(charinfo.citizenid or charinfo.characterId)
  end

  return tostring(src)
end

local function ensureUser(src)
  local character_id = getCharacterId(src)
  if not character_id then return nil end

  local row = DB.single('SELECT character_id, phone_number, settings FROM device_users WHERE character_id = ?', { character_id })
  if row then return row end

  local phone_number
  for _ = 1, 20 do
    local candidate = randomNumberString(Config.PhoneNumberPrefix, Config.PhoneNumberDigits)
    local exists = DB.single('SELECT phone_number FROM device_users WHERE phone_number = ?', { candidate })
    if not exists then
      phone_number = candidate
      break
    end
  end

  if not phone_number then
    phone_number = randomNumberString(Config.PhoneNumberPrefix, Config.PhoneNumberDigits)
  end

  -- NOTE: No MySQL.raw() here.
  -- For JSON columns, inserting '{}' (string) is valid; MySQL will cast to JSON.
  DB.insert('INSERT INTO device_users (character_id, phone_number, settings) VALUES (?, ?, ?)', {
    character_id,
    phone_number,
    '{}'
  })

  return DB.single('SELECT character_id, phone_number, settings FROM device_users WHERE character_id = ?', { character_id })
end

exports('GetCharacterId', getCharacterId)
exports('EnsureUser', ensureUser)
