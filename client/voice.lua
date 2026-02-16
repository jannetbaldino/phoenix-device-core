-- Most common pma-voice usage is client-side:
-- exports['pma-voice']:setCallChannel(channel)

RegisterNetEvent('prp-device:voice:setCallChannel', function(channel)
  channel = tonumber(channel) or 0

  if GetResourceState('pma-voice') == 'started' then
    exports['pma-voice']:setCallChannel(channel)
  end
end)
