print('^2[prp-device-core]^7 server/api.lua loading...')

local Notifications = require 'server/services/notifications'
local Messages = require 'server/services/messages'
local Calls = require 'server/services/calls'

local RINGTONES = {
  { id = 'default', label = 'Default' },
  { id = 'classic', label = 'Classic' },
  { id = 'beep', label = 'Beep' },
  { id = 'vibrate', label = 'Vibrate Only' },
}

local TEXT_TONES = {
  { id = 'default', label = 'Default' },
  { id = 'ping', label = 'Ping' },
  { id = 'pop', label = 'Pop' },
  { id = 'none', label = 'Silent' },
}

local function inList(list, id)
  id = tostring(id or '')
  for _, v in ipairs(list or {}) do
    if v.id == id then return true end
  end
  return false
end

-- ------------------------------------------------------------
-- Renewed-Banking safe wrapper
-- ------------------------------------------------------------
local function rbCall(fn, ...)
  local args = { ... }
  local ok, res = pcall(function()
    local exp = exports['Renewed-Banking']
    if not exp or not exp[fn] then return nil end
    return exp[fn](exp, table.unpack(args))
  end)
  if not ok then return nil end
  return res
end

local function getPlayerData(src)
  local p = exports.qbx_core:GetPlayer(src)
  return (p and p.PlayerData) or nil
end

local function randomNumberString(prefix, digits)
  local max = 10 ^ digits
  local n = math.random(0, max - 1)
  return string.format('%s%0' .. tostring(digits) .. 'd', prefix, n)
end

local function getOrCreateDeviceUser(character_id)
  character_id = tostring(character_id or '')
  if character_id == '' then return nil end

  local rows = exports.oxmysql:executeSync(
    'SELECT character_id, phone_number, settings FROM device_users WHERE character_id = ? LIMIT 1',
    { character_id }
  ) or {}

  if rows[1] then return rows[1] end

  -- Create a new user with a unique number (same logic as your ensure_user.lua style)
  local phone_number
  for _ = 1, 20 do
    local candidate = randomNumberString(Config.PhoneNumberPrefix, Config.PhoneNumberDigits)
    local exists = exports.oxmysql:executeSync(
      'SELECT phone_number FROM device_users WHERE phone_number = ? LIMIT 1',
      { candidate }
    ) or {}

    if not exists[1] then
      phone_number = candidate
      break
    end
  end

  if not phone_number then
    phone_number = randomNumberString(Config.PhoneNumberPrefix, Config.PhoneNumberDigits)
  end

  exports.oxmysql:executeSync(
    'INSERT INTO device_users (character_id, phone_number, settings) VALUES (?, ?, ?)',
    { character_id, phone_number, '{}' }
  )

  local created = exports.oxmysql:executeSync(
    'SELECT character_id, phone_number, settings FROM device_users WHERE character_id = ? LIMIT 1',
    { character_id }
  ) or {}

  return created[1]
end

local function ensureUserSafe(src)
  -- 1) Try your existing export first
  local ok, user = pcall(function()
    return exports['prp-device-core']:EnsureUser(src)
  end)
  if ok and user and user.character_id then
    return user
  end

  -- 2) Fallback: build from PlayerData and ensure DB row exists
  local pd = getPlayerData(src)
  local citizenid = pd and pd.citizenid and tostring(pd.citizenid) or nil

  -- If we can't even get a citizenid, we still return a safe object so UI doesn't show Unknown
  if not citizenid then
    return {
      character_id = tostring(src),
      phone_number = tostring(src),
      settings = '{}',
      _fallback = true
    }
  end

  local row = getOrCreateDeviceUser(citizenid)
  if row then
    row.character_id = tostring(row.character_id)
    row.phone_number = tostring(row.phone_number)
    row.settings = row.settings or '{}'
    row._fallback = true
    return row
  end

  return {
    character_id = citizenid,
    phone_number = citizenid,
    settings = '{}',
    _fallback = true
  }
end

-- ------------------------------------------------------------
-- Bootstrap
-- ------------------------------------------------------------
lib.callback.register('prp-device:getBootstrap', function(src)
  local user = ensureUserSafe(src)
  if not user then
    -- absolute last resort, still don't return nil (prevents Unknown)
    return {
      user = {
        character_id = tostring(src),
        phone_number = tostring(src),
        citizenid = tostring(src),
        server_id = src,
        settings = { ringtone = 'default', text_tone = 'default' }
      },
      unread_notifications = {},
      conversations = {},
      config = { ringtones = RINGTONES, text_tones = TEXT_TONES }
    }
  end

  local unread = Notifications.GetUnread(user.character_id) or {}
  local convos = Messages.ListConversations(user.character_id) or {}

  local pd = getPlayerData(src)
  local citizenid = tostring((pd and pd.citizenid) or user.character_id)

  local settings = {}
  if user.settings and user.settings ~= '' then
    settings = json.decode(user.settings) or {}
  end
  settings.ringtone = settings.ringtone or 'default'
  settings.text_tone = settings.text_tone or 'default'

  return {
    user = {
      character_id = tostring(user.character_id),
      phone_number = tostring(user.phone_number),
      citizenid = citizenid,
      server_id = src,
      settings = settings
    },
    unread_notifications = unread,
    conversations = convos,
    config = {
      ringtones = RINGTONES,
      text_tones = TEXT_TONES
    }
  }
end)

print('^2[prp-device-core]^7 registered callback: prp-device:getBootstrap')

-- ------------------------------------------------------------
-- Messages
-- ------------------------------------------------------------
lib.callback.register('prp-device:sendMessage', function(src, peer_number, body)
  local user = ensureUserSafe(src)
  if not user then return { ok = false, error = 'no_user' } end

  peer_number = tostring(peer_number or '')
  body = tostring(body or '')
  if peer_number == '' then return { ok = false, error = 'missing_peer' } end
  if body == '' then return { ok = false, error = 'empty' } end

  local msgId = Messages.Send(user.character_id, user.phone_number, peer_number, body)

  TriggerClientEvent('prp-device:message:new', src, {
    peer_number = peer_number,
    sender_number = user.phone_number,
    body = body,
    created_at = os.date('!%Y-%m-%d %H:%M:%S'),
  })

  return { ok = true, id = msgId }
end)

RegisterNetEvent('prp-device:notifications:markRead', function(id)
  local src = source
  local user = ensureUserSafe(src)
  if not user then return end
  Notifications.MarkRead(user.character_id, tonumber(id))
end)

-- ------------------------------------------------------------
-- Settings
-- ------------------------------------------------------------
lib.callback.register('prp-device:settings:save', function(src, data)
  local user = ensureUserSafe(src)
  if not user then return { ok = false, error = 'no_user' } end

  local settings = {}
  if user.settings and user.settings ~= '' then
    settings = json.decode(user.settings) or {}
  end

  local ringtone = tostring((data and data.ringtone) or settings.ringtone or 'default')
  local textTone = tostring((data and data.text_tone) or settings.text_tone or 'default')

  if not inList(RINGTONES, ringtone) then ringtone = 'default' end
  if not inList(TEXT_TONES, textTone) then textTone = 'default' end

  settings.ringtone = ringtone
  settings.text_tone = textTone

  exports.oxmysql:executeSync([[
    UPDATE device_users
    SET settings = ?
    WHERE character_id = ?
  ]], { json.encode(settings), user.character_id })

  return { ok = true, settings = settings }
end)

-- ------------------------------------------------------------
-- Calls passthrough
-- ------------------------------------------------------------
lib.callback.register('prp-device:callDial', function(src, toNumber)
  return Calls.Dial(src, toNumber)
end)

lib.callback.register('prp-device:callAccept', function(src, callId)
  return Calls.Accept(src, callId)
end)

lib.callback.register('prp-device:callDecline', function(src, callId)
  return Calls.Decline(src, callId)
end)

lib.callback.register('prp-device:callHangup', function(src, callId)
  return Calls.Hangup(src, callId)
end)

-- ------------------------------------------------------------
-- Wallet (Personal = QBOX bank, Societies/Shared = Renewed-Banking)
-- ------------------------------------------------------------
local function getPersonalBankBalance(src)
  local pd = getPlayerData(src)
  if not pd or not pd.money then return 0 end
  return tonumber(pd.money.bank) or 0
end

local function getSocietyBalance(accountId)
  local bal = rbCall('getAccountMoney', accountId)
  if bal == false or bal == nil then return false end
  return tonumber(bal) or 0
end

local function getVisibleAccounts(src, user)
  local accounts = {}
  local pd = getPlayerData(src)

  local citizenid = tostring((pd and pd.citizenid) or user.character_id)
  accounts[#accounts + 1] = {
    id = citizenid,
    label = 'Personal',
    type = 'personal',
    balance = getPersonalBankBalance(src)
  }

  if pd and pd.job and pd.job.name then
    local id = tostring(pd.job.name)
    local bal = getSocietyBalance(id)
    if bal ~= false then
      accounts[#accounts + 1] = {
        id = id,
        label = (pd.job.label and (pd.job.label .. ' (Job)')) or (id .. ' (Job)'),
        type = 'job',
        balance = bal
      }
    end
  end

  if pd and pd.gang and pd.gang.name then
    local id = tostring(pd.gang.name)
    local bal = getSocietyBalance(id)
    if bal ~= false then
      accounts[#accounts + 1] = {
        id = id,
        label = (pd.gang.label and (pd.gang.label .. ' (Gang)')) or (id .. ' (Gang)'),
        type = 'gang',
        balance = bal
      }
    end
  end

  return accounts
end

lib.callback.register('prp-device:wallet:getAccounts', function(src)
  local user = ensureUserSafe(src)
  if not user then return { ok = false, error = 'no_user' } end
  return { ok = true, accounts = getVisibleAccounts(src, user) }
end)
