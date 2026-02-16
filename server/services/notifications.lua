local Notifications = {}

-- Create table if it doesn't exist (safe to call multiple times)
CreateThread(function()
  exports.oxmysql:executeSync([[
    CREATE TABLE IF NOT EXISTS device_notifications (
      id INT NOT NULL AUTO_INCREMENT,
      character_id VARCHAR(64) NOT NULL,
      type VARCHAR(64) NOT NULL,
      payload JSON NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      read_at TIMESTAMP NULL,
      PRIMARY KEY (id),
      INDEX idx_char_read (character_id, read_at),
      INDEX idx_char_time (character_id, created_at)
    )
  ]])
end)

function Notifications.GetUnread(character_id)
  character_id = tostring(character_id or '')
  if character_id == '' then return {} end

  local rows = exports.oxmysql:executeSync([[
    SELECT id, type, payload, created_at
    FROM device_notifications
    WHERE character_id = ? AND read_at IS NULL
    ORDER BY id DESC
    LIMIT 25
  ]], { character_id }) or {}

  for i = 1, #rows do
    local p = rows[i].payload
    if type(p) == 'string' and p ~= '' then
      rows[i].payload = json.decode(p) or {}
    elseif p == nil then
      rows[i].payload = {}
    end
  end

  return rows
end

function Notifications.MarkRead(character_id, id)
  character_id = tostring(character_id or '')
  id = tonumber(id)
  if character_id == '' or not id then return false end

  exports.oxmysql:executeSync([[
    UPDATE device_notifications
    SET read_at = CURRENT_TIMESTAMP
    WHERE character_id = ? AND id = ?
  ]], { character_id, id })

  return true
end

function Notifications.Add(character_id, notifType, payload)
  character_id = tostring(character_id or '')
  notifType = tostring(notifType or '')
  if character_id == '' or notifType == '' then return false end

  local payloadJson = payload and json.encode(payload) or nil

  exports.oxmysql:executeSync([[
    INSERT INTO device_notifications (character_id, type, payload)
    VALUES (?, ?, ?)
  ]], { character_id, notifType, payloadJson })

  return true
end

return Notifications
