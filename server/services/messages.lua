local Messages = {}

CreateThread(function()
  exports.oxmysql:executeSync([[
    CREATE TABLE IF NOT EXISTS device_conversations (
      id INT NOT NULL AUTO_INCREMENT,
      owner_character_id VARCHAR(64) NOT NULL,
      peer_number VARCHAR(32) NOT NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (id),
      UNIQUE KEY uniq_owner_peer (owner_character_id, peer_number)
    )
  ]])

  exports.oxmysql:executeSync([[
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
end)

local function ensureConversation(owner_character_id, peer_number)
  owner_character_id = tostring(owner_character_id or '')
  peer_number = tostring(peer_number or '')
  if owner_character_id == '' or peer_number == '' then return nil end

  local row = exports.oxmysql:executeSync(
    'SELECT id FROM device_conversations WHERE owner_character_id = ? AND peer_number = ? LIMIT 1',
    { owner_character_id, peer_number }
  ) or {}

  if row[1] and row[1].id then return tonumber(row[1].id) end

  exports.oxmysql:executeSync(
    'INSERT INTO device_conversations (owner_character_id, peer_number) VALUES (?, ?)',
    { owner_character_id, peer_number }
  )

  local created = exports.oxmysql:executeSync(
    'SELECT id FROM device_conversations WHERE owner_character_id = ? AND peer_number = ? LIMIT 1',
    { owner_character_id, peer_number }
  ) or {}

  return created[1] and tonumber(created[1].id) or nil
end

function Messages.ListConversations(owner_character_id)
  owner_character_id = tostring(owner_character_id or '')
  if owner_character_id == '' then return {} end

  local rows = exports.oxmysql:executeSync([[
    SELECT c.id, c.peer_number,
      (SELECT m.body FROM device_messages m WHERE m.conversation_id = c.id ORDER BY m.id DESC LIMIT 1) AS last_body,
      (SELECT m.created_at FROM device_messages m WHERE m.conversation_id = c.id ORDER BY m.id DESC LIMIT 1) AS last_time
    FROM device_conversations c
    WHERE c.owner_character_id = ?
    ORDER BY COALESCE(last_time, c.created_at) DESC
    LIMIT 50
  ]], { owner_character_id }) or {}

  return rows
end

function Messages.Send(owner_character_id, sender_number, peer_number, body)
  owner_character_id = tostring(owner_character_id or '')
  sender_number = tostring(sender_number or '')
  peer_number = tostring(peer_number or '')
  body = tostring(body or '')

  if owner_character_id == '' or sender_number == '' or peer_number == '' or body == '' then
    return nil
  end

  -- sender conversation
  local convIdSender = ensureConversation(owner_character_id, peer_number)
  if not convIdSender then return nil end

  exports.oxmysql:executeSync([[
    INSERT INTO device_messages (conversation_id, sender_number, body)
    VALUES (?, ?, ?)
  ]], { convIdSender, sender_number, body })

  -- receiver conversation (if they exist in device_users by phone number)
  local receiver = exports.oxmysql:executeSync(
    'SELECT character_id FROM device_users WHERE phone_number = ? LIMIT 1',
    { peer_number }
  ) or {}

  if receiver[1] and receiver[1].character_id then
    local receiverCid = tostring(receiver[1].character_id)
    local convIdRecv = ensureConversation(receiverCid, sender_number)
    if convIdRecv then
      exports.oxmysql:executeSync([[
        INSERT INTO device_messages (conversation_id, sender_number, body)
        VALUES (?, ?, ?)
      ]], { convIdRecv, sender_number, body })
    end
  end

  return true
end

return Messages
