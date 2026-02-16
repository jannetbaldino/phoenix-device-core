local Calls = {}

-- activeCalls[callId] = {
--   id, channel, fromSrc, toSrc, fromNumber, toNumber, state
--   state: 'ringing' | 'active'
-- }
local activeCalls = {}
local srcToCall = {}

local function newCallId()
  return tostring(os.time()) .. tostring(math.random(1000, 9999))
end

local function newChannel()
  -- Keep channels in a safe range to avoid collisions
  return math.random(50000, 59999)
end

local function setCallChannel(src, channel)
  -- handled client-side via pma-voice
  TriggerClientEvent('prp-device:voice:setCallChannel', src, tonumber(channel) or 0)
end

local function clearCall(callId)
  local call = activeCalls[callId]
  if not call then return end
  srcToCall[call.fromSrc] = nil
  srcToCall[call.toSrc] = nil
  activeCalls[callId] = nil
end

local function getPlayerByPhoneNumber(phoneNumber)
  phoneNumber = tostring(phoneNumber or '')
  if phoneNumber == '' then return nil end

  local rows = exports.oxmysql:executeSync([[
    SELECT character_id
    FROM device_users
    WHERE phone_number = ?
    LIMIT 1
  ]], { phoneNumber }) or {}

  local row = rows[1]
  if not row or not row.character_id then return nil end
  local targetCid = tostring(row.character_id)

  -- Map character_id -> online player (QBX citizenid)
  for _, sid in ipairs(GetPlayers()) do
    local src = tonumber(sid)
    local p = exports.qbx_core:GetPlayer(src)
    if p and p.PlayerData and p.PlayerData.citizenid then
      if tostring(p.PlayerData.citizenid) == targetCid then
        return src
      end
    end
  end

  return nil
end

local function getMyNumber(src)
  local p = exports.qbx_core:GetPlayer(src)
  if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end

  local characterId = tostring(p.PlayerData.citizenid)

  local rows = exports.oxmysql:executeSync([[
    SELECT phone_number
    FROM device_users
    WHERE character_id = ?
    LIMIT 1
  ]], { characterId }) or {}

  local row = rows[1]
  return row and row.phone_number or nil
end

function Calls.Dial(src, toNumber)
  toNumber = tostring(toNumber or '')
  if toNumber == '' then
    return { ok = false, error = "invalid_number" }
  end

  if srcToCall[src] then
    return { ok = false, error = "already_in_call" }
  end

  local fromNumber = getMyNumber(src)
  if not fromNumber then
    return { ok = false, error = "no_number" }
  end

  local toSrc = getPlayerByPhoneNumber(toNumber)
  if not toSrc then
    return { ok = false, error = "unavailable" }
  end

  if srcToCall[toSrc] then
    return { ok = false, error = "busy" }
  end

  local callId = newCallId()
  local channel = newChannel()

  activeCalls[callId] = {
    id = callId,
    channel = channel,
    fromSrc = src,
    toSrc = toSrc,
    fromNumber = tostring(fromNumber),
    toNumber = tostring(toNumber),
    state = "ringing",
  }

  srcToCall[src] = callId
  srcToCall[toSrc] = callId

  -- Tell caller: dialing
  TriggerClientEvent('prp-device:call:outgoing', src, {
    call_id = callId,
    to_number = tostring(toNumber),
  })

  -- Tell callee: incoming
  TriggerClientEvent('prp-device:call:incoming', toSrc, {
    call_id = callId,
    from_number = tostring(fromNumber),
  })

  return { ok = true, call_id = callId }
end

function Calls.Accept(src, callId)
  callId = tostring(callId or '')
  local call = activeCalls[callId]
  if not call then return { ok = false, error = "not_found" } end
  if call.toSrc ~= src then return { ok = false, error = "not_yours" } end
  if call.state ~= "ringing" then return { ok = false, error = "bad_state" } end

  call.state = "active"

  -- Put both into the same pma-voice call channel
  setCallChannel(call.fromSrc, call.channel)
  setCallChannel(call.toSrc, call.channel)

  TriggerClientEvent('prp-device:call:active', call.fromSrc, {
    call_id = call.id,
    peer_number = call.toNumber,
  })
  TriggerClientEvent('prp-device:call:active', call.toSrc, {
    call_id = call.id,
    peer_number = call.fromNumber,
  })

  return { ok = true }
end

function Calls.Decline(src, callId)
  callId = tostring(callId or '')
  local call = activeCalls[callId]
  if not call then return { ok = false, error = "not_found" } end
  if call.toSrc ~= src then return { ok = false, error = "not_yours" } end
  if call.state ~= "ringing" then return { ok = false, error = "bad_state" } end

  TriggerClientEvent('prp-device:call:ended', call.fromSrc, { reason = "declined" })
  TriggerClientEvent('prp-device:call:ended', call.toSrc, { reason = "declined" })

  clearCall(callId)
  return { ok = true }
end

function Calls.Hangup(src, callId)
  callId = tostring(callId or '')
  local call = activeCalls[callId]
  if not call then return { ok = false, error = "not_found" } end
  if call.fromSrc ~= src and call.toSrc ~= src then return { ok = false, error = "not_yours" } end

  -- Pull both out of voice call channel
  setCallChannel(call.fromSrc, 0)
  setCallChannel(call.toSrc, 0)

  TriggerClientEvent('prp-device:call:ended', call.fromSrc, { reason = "hangup" })
  TriggerClientEvent('prp-device:call:ended', call.toSrc, { reason = "hangup" })

  clearCall(callId)
  return { ok = true }
end

AddEventHandler('playerDropped', function()
  local src = source
  local callId = srcToCall[src]
  if not callId then return end

  local call = activeCalls[callId]
  if not call then
    srcToCall[src] = nil
    return
  end

  local other = (call.fromSrc == src) and call.toSrc or call.fromSrc
  setCallChannel(other, 0)
  TriggerClientEvent('prp-device:call:ended', other, { reason = "dropped" })

  clearCall(callId)
end)

exports('Dial', function(src, toNumber) return Calls.Dial(src, toNumber) end)
exports('Accept', function(src, callId) return Calls.Accept(src, callId) end)
exports('Decline', function(src, callId) return Calls.Decline(src, callId) end)
exports('Hangup', function(src, callId) return Calls.Hangup(src, callId) end)

return Calls
