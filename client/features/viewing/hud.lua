-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Hud = {
    controlsVisible = true,
    selectorOpen = false,
}
GtCam.Client.ViewerHud = Hud

--- Push complete camera viewer HUD state to NUI (including server-authoritative epoch time).
---@param camData table
---@param zoom number
function Hud.show(camData, zoom)
    Hud.controlsVisible = true
    Hud.selectorOpen = false
    GtCam.Client.Nui.send('viewerState', {
        active = true,
        cameraId = camData.id,
        zoneId = camData.zoneId,
        floorId = camData.floorId,
        name = camData.name,
        zoneName = camData.zoneName,
        floorName = camData.floorName,
        status = camData.status,
        preview = camData.preview == true,
        zoom = zoom,
        serverEpoch = camData.serverEpoch,
        clockConfig = camData.clockConfig,
        controlsVisible = true,
        mediaCapabilities = camData.mediaCapabilities,
        controls = {
            screenshotKey = (Config.Controls and Config.Controls.screenshotKey) or 'F6',
            recordKey = (Config.Controls and Config.Controls.recordKey) or 'F7',
            toggleHudKey = (Config.Controls and Config.Controls.toggleHudKey) or 'H',
            selectorKey = (Config.Controls and Config.Controls.selectorKey) or 'TAB',
        },
    })
end

--- Hide the camera viewer HUD and release selector focus.
function Hud.hide()
    if Hud.selectorOpen then
        Hud.closeSelector()
    end
    GtCam.Client.Nui.send('viewerState', { active = false })
end

--- Open the compact top-center camera selector dropdown and enable mouse cursor.
function Hud.openSelector()
    if Hud.selectorOpen then return end
    local treeRes = GtCam.Client.Nui.rpc('getTree', {})
    if not treeRes.ok then
        GtCam.Client.Notifications.show(treeRes.message or 'Unable to load camera list.', 'error')
        return
    end
    Hud.selectorOpen = true
    SetNuiFocus(true, true)
    GtCam.Client.Nui.send('viewerSelector', {
        open = true,
        zones = treeRes.data.zones or {},
    })
end

--- Close the camera selector dropdown and restore camera controls immediately.
function Hud.closeSelector()
    if not Hud.selectorOpen then return end
    Hud.selectorOpen = false
    SetNuiFocus(false, false)
    GtCam.Client.Nui.send('viewerSelector', { open = false })
end

--- Toggle camera selector dropdown (TAB).
function Hud.toggleSelector()
    if Hud.selectorOpen then
        Hud.closeSelector()
    else
        Hud.openSelector()
    end
end

--- Update only the displayed zoom multiplier.
---@param zoom number
function Hud.setZoom(zoom)
    GtCam.Client.Nui.send('viewerZoom', { zoom = GtCam.Utils.round(zoom, 2) })
end

--- Toggle bottom control guide visibility.
function Hud.toggleControls()
    Hud.controlsVisible = not Hud.controlsVisible
    GtCam.Client.Nui.send('viewerControlsToggle', { visible = Hud.controlsVisible })
end

--- Temporarily hide/restore bottom controls for clean screenshot capture.
---@param visible boolean
function Hud.setControlsVisible(visible)
    GtCam.Client.Nui.send('viewerControlsToggle', { visible = visible == true })
end

--- Push recording state updates to the upper-right indicator.
---@param state table
function Hud.setRecording(state)
    GtCam.Client.Nui.send('viewerRecording', state)
end
