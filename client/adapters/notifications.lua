-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Notifications = {}
GtCam.Client.Notifications = Notifications

--- Display a user notification using the configured adapter without emojis.
---@param message string
---@param notifyType 'info'|'success'|'warning'|'error'?
function Notifications.show(message, notifyType)
    local mode = tostring(Config.Notifications or 'auto'):lower()
    local kind = notifyType or 'info'

    if (mode == 'auto' or mode == 'ox_lib') and GetResourceState('ox_lib') == 'started' then
        local oxType = kind == 'info' and 'inform' or kind
        local ok = pcall(function()
            exports.ox_lib:notify({
                title = 'GT CAM',
                description = message,
                type = oxType,
            })
        end)
        if ok then return end
    end

    if mode == 'chat' or mode == 'auto' then
        local color = { 56, 189, 248 }
        if kind == 'error' then color = { 239, 68, 68 }
        elseif kind == 'success' then color = { 34, 197, 94 }
        elseif kind == 'warning' then color = { 245, 158, 11 }
        end
        TriggerEvent('chat:addMessage', {
            color = color,
            multiline = true,
            args = { 'GT CAM', message },
        })
        return
    end

    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(('[GT CAM] %s'):format(message))
    EndTextCommandThefeedPostTicker(false, false)
end

--- Draw compact instructional text on screen during interactive selection or zone building.
---@param text string
function Notifications.drawHint(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

RegisterNetEvent(GtCam.Constants.EVENTS.NET_CLIENT_NOTIFY, function(message, notifyType)
    Notifications.show(tostring(message or ''), notifyType)
end)
