-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Capture = {}
GtCam.Client.Capture = Capture

local busy = false

--- Capture a real game-view screenshot from the currently active camera feed.
---@return GtCamResult
function Capture.takeScreenshot()
    if busy then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.OPERATION_IN_PROGRESS, 'Screenshot already in progress.')
    end

    local current = GtCam.Client.Camera.getCurrent()
    if not current then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.CONFLICT, 'Open a camera before capturing a screenshot.')
    end

    local state = GtCam.Client.Camera.getViewingState()
    local clean = Config.Media and Config.Media.screenshot and Config.Media.screenshot.cleanCapture ~= false
    local wasVisible = GtCam.Client.ViewerHud.controlsVisible

    busy = true
    if clean and wasVisible then
        GtCam.Client.ViewerHud.setControlsVisible(false)
        Wait(60)
    end

    local res = GtCam.Client.Nui.rpc('captureScreenshot', {
        cameraId = current.id,
        zoom = state and GtCam.Utils.round(state.zoom, 2) or 1.0,
        rotation = state and {
            pitch = GtCam.Utils.round(state.baseRot.pitch + state.pitchOffset, 2),
            yaw = GtCam.Utils.round(state.baseRot.yaw + state.yawOffset, 2),
        } or nil,
    })

    if clean and wasVisible then
        GtCam.Client.ViewerHud.setControlsVisible(true)
    end
    busy = false

    if res.ok then
        GtCam.Client.Notifications.show((res.data and res.data.message) or 'Screenshot captured. Saving in background.', 'info')
    else
        GtCam.Client.Notifications.show(res.message or 'Unable to capture screenshot.', 'error')
    end

    return res
end
