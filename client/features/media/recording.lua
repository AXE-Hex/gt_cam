-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Recording = {
    active = false,
    startedAtMs = 0,
    mediaId = nil,
}
GtCam.Client.Recording = Recording

--- Return whether a recording is currently active.
---@return boolean
function Recording.isRecording()
    return Recording.active
end

--- Return structured recording status.
---@return table
function Recording.getStatus()
    return {
        active = Recording.active,
        mediaId = Recording.mediaId,
        elapsedMs = Recording.active and math.max(0, GetGameTimer() - Recording.startedAtMs) or 0,
    }
end

--- Start recording the currently active camera feed.
---@return GtCamResult
function Recording.start()
    if Recording.active then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.OPERATION_IN_PROGRESS, 'Already recording.')
    end

    local current = GtCam.Client.Camera.getCurrent()
    if not current then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.CONFLICT, 'Open a camera before starting a recording.')
    end

    local state = GtCam.Client.Camera.getViewingState()
    local res = GtCam.Client.Nui.rpc('startRecording', {
        cameraId = current.id,
        zoom = state and GtCam.Utils.round(state.zoom, 2) or 1.0,
        rotation = state and {
            pitch = GtCam.Utils.round(state.baseRot.pitch + state.pitchOffset, 2),
            yaw = GtCam.Utils.round(state.baseRot.yaw + state.yawOffset, 2),
        } or nil,
    })

    if not res.ok then
        GtCam.Client.Notifications.show(res.message or 'Unable to start recording.', 'error')
        GtCam.Client.ViewerHud.setRecording({ active = false })
        return res
    end

    Recording.active = true
    Recording.mediaId = res.data.mediaId
    Recording.startedAtMs = GetGameTimer()
    GtCam.Client.ViewerHud.setRecording({ active = true, elapsedMs = 0 })
    GtCam.Client.Notifications.show('Recording started.', 'info')
    return res
end

--- Stop the active recording and wait for provider finalization.
---@return GtCamResult
function Recording.stop()
    if not Recording.active then
        return GtCam.Utils.ok({ active = false })
    end

    Recording.active = false
    Recording.mediaId = nil
    GtCam.Client.ViewerHud.setRecording({ active = false, finalizing = true })

    local res = GtCam.Client.Nui.rpc('stopRecording', {})
    if res.ok then
        GtCam.Client.Notifications.show('Stopping recording and finalizing file...', 'info')
    else
        GtCam.Client.Notifications.show(res.message or 'Unable to stop recording.', 'error')
    end
    return res
end

--- Toggle recording on/off (F7).
function Recording.toggle()
    if Recording.active then
        return Recording.stop()
    end
    return Recording.start()
end

RegisterNetEvent(GtCam.Constants.EVENTS.NET_CLIENT_REC_STATUS, function(payload)
    if type(payload) ~= 'table' then return end
    if payload.active == false then
        Recording.active = false
        Recording.mediaId = nil
        GtCam.Client.ViewerHud.setRecording({ active = false })
        if payload.status == 'completed' then
            GtCam.Client.Notifications.show('Recording saved.', 'success')
            GtCam.Client.Nui.send('mediaChanged', {})
        elseif payload.status == 'failed' then
            GtCam.Client.Notifications.show(payload.message or 'Recording failed.', 'error')
        end
    end
end)
