-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Editor = {}
GtCam.Client.Editor = Editor

--- Open the camera management interface, optionally focusing a specific camera ID.
---@param cameraIdArg any?
function Editor.open(cameraIdArg)
    local camId = tonumber(cameraIdArg)
    GtCam.Client.Nui.open({
        mode = 'browse',
        selectCameraId = camId,
    })
end

--- Cancel any active interactive mode (selection, zone builder, viewing, or NUI).
function Editor.cancelActive()
    if GtCam.Client.Selector and GtCam.Client.Selector.active then
        GtCam.Client.Selector.stop()
        GtCam.Client.Notifications.show('Camera selection cancelled.', 'info')
        return
    end
    if GtCam.Client.ZoneBuilder and GtCam.Client.ZoneBuilder.active then
        GtCam.Client.ZoneBuilder.stop()
        GtCam.Client.Notifications.show('Zone builder cancelled.', 'info')
        return
    end
    if GtCam.Client.Camera and GtCam.Client.Camera.isViewing() then
        GtCam.Client.Camera.close(true)
        return
    end
    if GtCam.Client.Nui and GtCam.Client.Nui.isOpen then
        GtCam.Client.Nui.close()
    end
end
