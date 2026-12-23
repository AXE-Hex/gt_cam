-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local CameraView = {}
GtCam.Client.Camera = CameraView

local activeCam = nil
local viewingState = nil
local isSwitching = false
local prevInvBusy = nil
local prevHideHud = nil

--- Block inventory/TAB conflict and hide normal gameplay HUD while keeping GT CAM HUD visible.
local function enterViewingIsolation()
    if prevInvBusy == nil then
        prevInvBusy = LocalPlayer.state.invBusy == true
    end
    if prevHideHud == nil then
        prevHideHud = LocalPlayer.state.gtCameraHideHud == true
    end

    LocalPlayer.state:set('invBusy', true, false)
    LocalPlayer.state:set('gtCameraHideHud', true, false)

    if GetResourceState('ox_inventory') == 'started' then
        pcall(function()
            exports.ox_inventory:closeInventory()
        end)
    end

    DisplayHud(false)
    DisplayRadar(false)
end

--- Restore inventory state and gameplay HUD cleanly on exit, error, or resource shutdown.
local function exitViewingIsolation()
    if prevInvBusy ~= nil then
        LocalPlayer.state:set('invBusy', prevInvBusy, false)
        prevInvBusy = nil
    end
    if prevHideHud ~= nil then
        LocalPlayer.state:set('gtCameraHideHud', prevHideHud, false)
        prevHideHud = nil
    end

    DisplayHud(true)
    DisplayRadar(true)
end

--- Return whether the local player is currently viewing a CCTV camera.
---@return boolean
function CameraView.isViewing()
    return viewingState ~= nil
end

--- Return metadata of the currently viewed camera or nil.
---@return table?
function CameraView.getCurrent()
    return viewingState and viewingState.camera or nil
end

--- Return internal viewing state (used by capture/recording modules).
---@return table?
function CameraView.getViewingState()
    return viewingState
end

--- Cleanly destroy the scripted camera and restore gameplay view, controls, and focus.
---@param notifyServer boolean?
function CameraView.close(notifyServer)
    if not viewingState and not activeCam then return end

    if GtCam.Client.Recording and GtCam.Client.Recording.isRecording() then
        GtCam.Client.Recording.stop()
    end

    local cam = activeCam
    activeCam = nil
    viewingState = nil

    RenderScriptCams(false, false, 0, true, true)
    if cam and DoesCamExist(cam) then
        DestroyCam(cam, false)
    end

    ClearFocus()
    exitViewingIsolation()
    GtCam.Client.ViewerHud.hide()

    if notifyServer ~= false then
        TriggerServerEvent(GtCam.Constants.EVENTS.NET_RPC_REQUEST, 0, 'closeCamera', {})
    end
end

--- Seamlessly switch to another authorized camera while staying inside viewing mode.
--- Preserves the current camera if the transition fails.
---@param cameraId integer
---@return GtCamResult
function CameraView.switchTo(cameraId)
    if isSwitching then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.OPERATION_IN_PROGRESS, 'Camera switch already in progress.')
    end
    if not viewingState then
        return CameraView.open(cameraId, false)
    end
    if viewingState.camera and viewingState.camera.id == cameraId then
        GtCam.Client.ViewerHud.closeSelector()
        return GtCam.Utils.ok(viewingState.camera)
    end

    isSwitching = true
    local res = GtCam.Client.Nui.rpc('openCamera', { cameraId = cameraId, preview = false })
    if not res.ok then
        isSwitching = false
        GtCam.Client.Notifications.show(res.message or 'Unable to switch camera.', 'error')
        return res
    end

    if GtCam.Client.Recording and GtCam.Client.Recording.isRecording() then
        GtCam.Client.Recording.stop()
    end

    local camData = res.data
    local worldPos, baseRot, baseLensPos, clearance = GtCam.Client.Calibration.computeLensTransform(camData)
    local newCam = CreateCamWithParams(
        'DEFAULT_SCRIPTED_CAMERA',
        worldPos.x, worldPos.y, worldPos.z,
        baseRot.pitch, baseRot.roll, baseRot.yaw,
        camData.defaultFov or Config.Viewing.defaultFov,
        false,
        2
    )
    if not newCam or not DoesCamExist(newCam) then
        isSwitching = false
        GtCam.Client.Notifications.show('Failed to switch camera perspective.', 'error')
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INTERNAL_ERROR, 'Scripted camera creation failed.')
    end

    SetCamNearClip(newCam, 0.05)
    SetFocusPosAndVel(worldPos.x, worldPos.y, worldPos.z, 0.0, 0.0, 0.0)
    NewLoadSceneStartSphere(worldPos.x, worldPos.y, worldPos.z, Config.Viewing.loadSceneRadius or 60.0, 0)
    SetTimeout(Config.Viewing.streamingFocusTimeoutMs or 5000, function()
        NewLoadSceneStop()
    end)

    local oldCam = activeCam
    activeCam = newCam
    SetCamActive(newCam, true)
    RenderScriptCams(true, false, 0, true, true)
    if oldCam and DoesCamExist(oldCam) then
        DestroyCam(oldCam, false)
    end

    viewingState.camera = camData
    viewingState.baseRot = baseRot
    viewingState.baseLensPos = baseLensPos
    viewingState.clearance = clearance
    viewingState.worldPos = worldPos
    viewingState.yawOffset = 0.0
    viewingState.pitchOffset = 0.0
    viewingState.targetYawOffset = 0.0
    viewingState.targetPitchOffset = 0.0
    viewingState.horizontalLimit = camData.horizontalLimit or 45.0
    viewingState.verticalMin = camData.verticalMin or -45.0
    viewingState.verticalMax = camData.verticalMax or 15.0
    viewingState.defaultFov = camData.defaultFov or Config.Viewing.defaultFov
    viewingState.minZoom = camData.minZoom or Config.Viewing.minZoom
    viewingState.maxZoom = camData.maxZoom or Config.Viewing.maxZoom
    viewingState.zoom = viewingState.minZoom
    viewingState.targetZoom = viewingState.minZoom

    GtCam.Client.ViewerHud.closeSelector()
    GtCam.Client.ViewerHud.show(camData, viewingState.zoom)
    isSwitching = false
    return GtCam.Utils.ok(camData)
end

--- Open an authorized camera by ID.
---@param cameraId integer
---@param isPreview boolean?
---@return GtCamResult
function CameraView.open(cameraId, isPreview)
    local res = GtCam.Client.Nui.rpc('openCamera', {
        cameraId = cameraId,
        preview = isPreview == true,
    })

    if not res.ok then
        GtCam.Client.Notifications.show(res.message or 'Unable to open camera.', 'error')
        return res
    end

    if viewingState then
        CameraView.close(false)
    end

    local camData = res.data
    local worldPos, baseRot, baseLensPos, clearance = GtCam.Client.Calibration.computeLensTransform(camData)

    local cam = CreateCamWithParams(
        'DEFAULT_SCRIPTED_CAMERA',
        worldPos.x, worldPos.y, worldPos.z,
        baseRot.pitch, baseRot.roll, baseRot.yaw,
        camData.defaultFov or Config.Viewing.defaultFov,
        false,
        2
    )

    if not cam or not DoesCamExist(cam) then
        GtCam.Client.Notifications.show('Failed to create scripted camera.', 'error')
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INTERNAL_ERROR, 'Scripted camera creation failed.')
    end

    -- Secondary safeguard against close geometry clipping
    SetCamNearClip(cam, 0.05)

    activeCam = cam
    viewingState = {
        camera = camData,
        baseRot = baseRot,
        baseLensPos = baseLensPos,
        clearance = clearance,
        worldPos = worldPos,
        yawOffset = 0.0,
        pitchOffset = 0.0,
        targetYawOffset = 0.0,
        targetPitchOffset = 0.0,
        horizontalLimit = camData.horizontalLimit or 45.0,
        verticalMin = camData.verticalMin or -45.0,
        verticalMax = camData.verticalMax or 15.0,
        defaultFov = camData.defaultFov or Config.Viewing.defaultFov,
        minZoom = camData.minZoom or Config.Viewing.minZoom,
        maxZoom = camData.maxZoom or Config.Viewing.maxZoom,
        zoom = camData.minZoom or Config.Viewing.minZoom,
        targetZoom = camData.minZoom or Config.Viewing.minZoom,
    }

    SetFocusPosAndVel(worldPos.x, worldPos.y, worldPos.z, 0.0, 0.0, 0.0)
    NewLoadSceneStartSphere(worldPos.x, worldPos.y, worldPos.z, Config.Viewing.loadSceneRadius or 60.0, 0)
    SetTimeout(Config.Viewing.streamingFocusTimeoutMs or 5000, function()
        NewLoadSceneStop()
    end)

    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    enterViewingIsolation()

    GtCam.Client.ViewerHud.show(camData, viewingState.zoom)

    local screenshotControl = (Config.Controls and Config.Controls.screenshotControl) or 167
    local recordControl = (Config.Controls and Config.Controls.recordControl) or 168
    local toggleHudControl = (Config.Controls and Config.Controls.toggleHudControl) or 74
    local selectorControl = (Config.Controls and Config.Controls.selectorControl) or 37

    CreateThread(function()
        local lastUpdate = 0
        while viewingState and activeCam do
            Wait(0)
            local selectorOpen = GtCam.Client.ViewerHud.selectorOpen

            if selectorOpen then
                -- Suspend camera rotation and zoom while mouse is inside the selector dropdown
                DisableAllControlActions(0)
                EnableControlAction(0, 249, true)
                if IsDisabledControlJustReleased(0, selectorControl) then
                    GtCam.Client.ViewerHud.closeSelector()
                end
            else
                local dt = math.min(GetFrameTime(), 0.1)
                local shouldExit, shouldResetView, shouldResetZoom = GtCam.Client.CameraControls.update(viewingState, dt)

                if shouldExit then
                    CameraView.close(true)
                    break
                end

                if IsDisabledControlJustReleased(0, selectorControl) then
                    CreateThread(function()
                        GtCam.Client.ViewerHud.openSelector()
                    end)
                elseif IsDisabledControlJustReleased(0, screenshotControl) then
                    CreateThread(function()
                        GtCam.Client.Capture.takeScreenshot()
                    end)
                elseif IsDisabledControlJustReleased(0, recordControl) then
                    CreateThread(function()
                        GtCam.Client.Recording.toggle()
                    end)
                elseif IsDisabledControlJustReleased(0, toggleHudControl) then
                    GtCam.Client.ViewerHud.toggleControls()
                end

                if shouldResetView then
                    viewingState.targetYawOffset = 0.0
                    viewingState.targetPitchOffset = 0.0
                end

                if shouldResetZoom then
                    viewingState.targetZoom = viewingState.minZoom
                end

                local pitch = GtCam.Utils.clamp(viewingState.baseRot.pitch + viewingState.pitchOffset, -89.0, 89.0)
                local yaw = GtCam.Utils.normalizeAngle(viewingState.baseRot.yaw + viewingState.yawOffset)
                local fov = GtCam.Utils.zoomToFov(viewingState.defaultFov, viewingState.zoom)
                local currentRot = { pitch = pitch, roll = viewingState.baseRot.roll, yaw = yaw }

                -- Recompute forward-cleared origin from the physical lens pivot so rotating never clips housing
                local clearedPos = GtCam.Geometry.applyLensClearance(viewingState.baseLensPos, currentRot, viewingState.clearance)
                SetCamCoord(activeCam, clearedPos.x, clearedPos.y, clearedPos.z)
                SetCamRot(activeCam, pitch, viewingState.baseRot.roll, yaw, 2)
                SetCamFov(activeCam, fov)

                local now = GetGameTimer()
                if (now - lastUpdate) > 120 then
                    lastUpdate = now
                    GtCam.Client.ViewerHud.setZoom(viewingState.zoom)
                end
            end
        end
    end)

    return GtCam.Utils.ok(camData)
end

RegisterNetEvent(GtCam.Constants.EVENTS.NET_CLIENT_REVOKE, function(reason)
    if CameraView.isViewing() then
        CameraView.close(false)
        GtCam.Client.Notifications.show(reason or 'Camera access revoked.', 'warning')
    end
    GtCam.Client.Nui.refresh()
end)
