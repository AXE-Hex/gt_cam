-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Controls = {}
GtCam.Client.CameraControls = Controls

--- Compute updated yaw/pitch offsets and target zoom from player input for the current frame.
--- Uses frame-rate-independent delta time and enforces calibrated rotation/zoom limits.
---@param state table
---@param dt number
---@return boolean shouldExit
---@return boolean shouldResetView
---@return boolean shouldResetZoom
function Controls.update(state, dt)
    -- Disable player movement/combat while viewing a CCTV feed
    DisableAllControlActions(0)
    EnableControlAction(0, 249, true) -- Push-to-talk

    local hSens = Config.Viewing.horizontalSensitivity or 110.0
    local vSens = Config.Viewing.verticalSensitivity or 80.0

    local deltaYaw = 0.0
    local deltaPitch = 0.0

    -- Keyboard (A/D, W/S or Arrows) + Mouse look fallback
    if IsDisabledControlPressed(0, 34) or IsDisabledControlPressed(0, 174) then deltaYaw = deltaYaw + hSens * dt end -- Left
    if IsDisabledControlPressed(0, 35) or IsDisabledControlPressed(0, 175) then deltaYaw = deltaYaw - hSens * dt end -- Right
    if IsDisabledControlPressed(0, 32) or IsDisabledControlPressed(0, 172) then deltaPitch = deltaPitch + vSens * dt end -- Up
    if IsDisabledControlPressed(0, 33) or IsDisabledControlPressed(0, 173) then deltaPitch = deltaPitch - vSens * dt end -- Down

    local lookX = GetDisabledControlNormal(0, 1)
    local lookY = GetDisabledControlNormal(0, 2)
    if math.abs(lookX) > 0.01 then deltaYaw = deltaYaw - lookX * hSens * 1.4 * dt end
    if math.abs(lookY) > 0.01 then deltaPitch = deltaPitch - lookY * vSens * 1.4 * dt end

    state.targetYawOffset = GtCam.Utils.clamp(
        state.targetYawOffset + deltaYaw,
        -state.horizontalLimit,
        state.horizontalLimit
    )
    state.targetPitchOffset = GtCam.Utils.clamp(
        state.targetPitchOffset + deltaPitch,
        state.verticalMin,
        state.verticalMax
    )

    -- Smooth optical zoom via mouse wheel or +/- keys
    local zoomStep = Config.Viewing.zoomStep or 0.25
    if IsDisabledControlJustPressed(0, 15) or IsDisabledControlJustPressed(0, 241) then -- Scroll Up
        state.targetZoom = GtCam.Utils.clamp(state.targetZoom + zoomStep, state.minZoom, state.maxZoom)
    elseif IsDisabledControlJustPressed(0, 14) or IsDisabledControlJustPressed(0, 242) then -- Scroll Down
        state.targetZoom = GtCam.Utils.clamp(state.targetZoom - zoomStep, state.minZoom, state.maxZoom)
    end

    local rotSmooth = math.min(1.0, (Config.Viewing.rotationSmoothing or 12.0) * dt)
    local zoomSmooth = math.min(1.0, (Config.Viewing.zoomSmoothing or 10.0) * dt)

    state.yawOffset = state.yawOffset + (state.targetYawOffset - state.yawOffset) * rotSmooth
    state.pitchOffset = state.pitchOffset + (state.targetPitchOffset - state.pitchOffset) * rotSmooth
    state.zoom = state.zoom + (state.targetZoom - state.zoom) * zoomSmooth

    local shouldExit = IsDisabledControlJustReleased(0, 177) or IsDisabledControlJustReleased(0, 194) or IsDisabledControlJustReleased(0, 200)
    local shouldResetView = IsDisabledControlJustReleased(0, 45) -- R
    local shouldResetZoom = IsDisabledControlJustReleased(0, 26) -- C

    return shouldExit, shouldResetView, shouldResetZoom
end
