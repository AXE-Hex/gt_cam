-- GT CAM
-- Copyright (c) 2026 GT

local function showHelp()
    local c = Config.Commands
    local lines = {
        ('/%s - Manual CCTV laser selection'):format(c.add),
        ('/%s - Start 3D polygon zone builder'):format(c.zone),
        ('/%s [zoneId] - Scan streamed cameras inside a zone'):format(c.scan),
        ('/%s - Open authorized camera browser'):format(c.list),
        ('/%s [cameraId] - Open camera management editor'):format(c.edit),
        ('/%s <cameraId> - View an authorized camera'):format(c.view),
        ('/%s - Exit camera viewing'):format(c.exit),
        ('/%s - Cancel active selection or builder'):format(c.cancel),
    }
    GtCam.Client.Notifications.show(table.concat(lines, ' | '), 'info')
end

RegisterNetEvent(GtCam.Constants.EVENTS.NET_CLIENT_COMMAND, function(action, args)
    if action == 'add' then
        GtCam.Client.Selector.start()
    elseif action == 'zone' then
        GtCam.Client.ZoneBuilder.start()
    elseif action == 'scan' then
        GtCam.Client.Scanner.scanByCommand(args and args[1])
    elseif action == 'list' then
        GtCam.Client.Nui.open({ mode = 'browse' })
    elseif action == 'edit' then
        GtCam.Client.Editor.open(args and args[1])
    elseif action == 'view' then
        local camId = tonumber(args and args[1])
        if not camId then
            GtCam.Client.Notifications.show('Usage: /' .. Config.Commands.view .. ' <cameraId>', 'warning')
            return
        end
        GtCam.Client.Camera.open(camId, false)
    elseif action == 'exit' then
        GtCam.Client.Camera.close(true)
    elseif action == 'cancel' then
        GtCam.Client.Editor.cancelActive()
    elseif action == 'help' then
        showHelp()
    end
end)

-- Public client exports (all viewing calls remain server-authorized)
exports('OpenCamera', function(cameraId)
    local id = tonumber(cameraId)
    if not id then return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera ID.') end
    return GtCam.Client.Camera.open(id, false)
end)

exports('CloseCamera', function()
    GtCam.Client.Camera.close(true)
    return true
end)

exports('IsViewingCamera', function()
    return GtCam.Client.Camera.isViewing()
end)

exports('GetCurrentCamera', function()
    return GtCam.Client.Camera.getCurrent()
end)

exports('CaptureScreenshot', function()
    return GtCam.Client.Capture.takeScreenshot()
end)

exports('StartRecording', function()
    return GtCam.Client.Recording.start()
end)

exports('StopRecording', function()
    return GtCam.Client.Recording.stop()
end)

exports('IsRecording', function()
    return GtCam.Client.Recording.isRecording()
end)

exports('GetRecordingStatus', function()
    return GtCam.Client.Recording.getStatus()
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GtCam.Constants.RESOURCE_NAME then return end
    if GtCam.Client.Selector then GtCam.Client.Selector.stop() end
    if GtCam.Client.ZoneBuilder then GtCam.Client.ZoneBuilder.stop() end
    if GtCam.Client.Camera then GtCam.Client.Camera.close(false) end
    if GtCam.Client.Nui then GtCam.Client.Nui.close() end
end)
