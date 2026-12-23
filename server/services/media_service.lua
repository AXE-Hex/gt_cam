-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Services = GtCam.Services or {}

local MediaService = {}
GtCam.Services.Media = MediaService

---@type table<integer, { mediaId: integer, captureId: string, cameraId: integer, zoneId: integer, startedAt: integer }>
local activeRecordings = {}
local activeRecordingCount = 0

local BASE64_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'

--- Decode a standard base64 string into raw binary bytes (strips data URI prefix if present).
---@param input string
---@return string?
local function decodeBase64(input)
    if type(input) ~= 'string' then return nil end
    local payload = input:gsub('^data:[^;]+;base64,', ''):gsub('[^' .. BASE64_CHARS .. '=]', '')
    return (payload:gsub('.', function(x)
        if x == '=' then return '' end
        local r, f = '', (BASE64_CHARS:find(x, 1, true) - 1)
        for i = 6, 1, -1 do
            r = r .. (f % 2 ^ i - f % 2 ^ (i - 1) > 0 and '1' or '0')
        end
        return r
    end):gsub('%d%d%d?%d?%d?%d?%d?%d?', function(x)
        if #x ~= 8 then return '' end
        local c = 0
        for i = 1, 8 do
            c = c + (x:sub(i, i) == '1' and 2 ^ (8 - i) or 0)
        end
        return string.char(c)
    end))
end

--- Encode raw bytes to base64 for authorized NUI preview/playback.
---@param data string
---@return string
local function encodeBase64(data)
    return ((data:gsub('.', function(x)
        local r, b = '', x:byte()
        for i = 8, 1, -1 do
            r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and '1' or '0')
        end
        return r
    end) .. '0000'):gsub('%d%d%d?%d?%d?%d?', function(x)
        if #x < 6 then return '' end
        local c = 0
        for i = 1, 6 do
            c = c + (x:sub(i, i) == '1' and 2 ^ (6 - i) or 0)
        end
        return BASE64_CHARS:sub(c + 1, c + 1)
    end) .. ({ '', '==', '=' })[#data % 3 + 1])
end

--- Resolve the active capture provider ('screencapture').
---@return string?
function MediaService.getProviderName()
    if GetResourceState('screencapture') == 'started' then
        return 'screencapture'
    end
    return nil
end

--- Report capture and recording provider capabilities accurately.
---@return table
function MediaService.getCapabilities()
    local provider = MediaService.getProviderName()
    local available = provider ~= nil
    local recEnabled = available and Config.Media and Config.Media.recording and Config.Media.recording.enabled == true
    return {
        provider = provider or 'none',
        screenshotAvailable = available,
        recordingAvailable = recEnabled,
        recordingExperimental = true,
        recordingFormat = Config.Media.recording.format or 'webm',
        maxDurationSec = Config.Media.recording.maxDurationSec or 300,
        audioEnabled = false,
    }
end

--- Return authoritative server-side formatted timestamp (UTC/server local).
---@return string
function MediaService.getAuthoritativeTimestamp()
    return os.date('%Y-%m-%d %H:%M:%S')
end

--- Check whether a player is allowed to capture a screenshot on a camera.
---@param src integer
---@param cameraId integer
---@return boolean
function MediaService.canCaptureScreenshot(src, cameraId)
    if GtCam.Security.Authorization.hasAdminCapability(src, 'media.manage') then
        return GtCam.Services.Camera.getById(cameraId) ~= nil
    end
    if not GtCam.Services.Permission.canAccessCamera(src, cameraId) then
        return false
    end
    return true
end

--- Check whether a player is allowed to start recording a camera.
---@param src integer
---@param cameraId integer
---@return boolean
function MediaService.canRecordCamera(src, cameraId)
    if GtCam.Security.Authorization.hasAdminCapability(src, 'media.record')
        or GtCam.Security.Authorization.hasAdminCapability(src, 'media.manage') then
        return GtCam.Services.Camera.getById(cameraId) ~= nil
    end
    return GtCam.Services.Permission.canAccessCamera(src, cameraId)
end

--- Send a safe in-game notification directly to a player regardless of NUI/camera state.
---@param src integer
---@param message string
---@param notifyType 'info'|'success'|'warning'|'error'
local function notifyPlayer(src, message, notifyType)
    if not src or src <= 0 or not GetPlayerName(src) then return end
    TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_NOTIFY, src, message, notifyType)
end

--- Check whether a player can access a specific media record.
--- Enforces organizational isolation: viewing a live camera does NOT automatically expose another job's media.
---@param src integer
---@param media table
---@return boolean
function MediaService.canAccessMedia(src, media)
    if not media or not src or src <= 0 then return false end
    local auth = GtCam.Security.Authorization
    if auth.hasAdminCapability(src, 'media.manage') then
        return true
    end

    local identifier = GtCam.Framework.getIdentifier(src)
    if identifier and identifier == media.capturedBy then
        return true
    end

    -- Organizational isolation check: requester must currently belong to media.ownerJob
    if media.ownerJob and media.ownerJob ~= '' then
        local playerJobs = GtCam.Framework.getPlayerJobs(src)
        if playerJobs[media.ownerJob] == nil then
            return false
        end
        if media.mediaType == 'screenshot' and auth.hasAdminCapability(src, 'media.view_screenshots') then
            return true
        end
        if media.mediaType == 'recording' and auth.hasAdminCapability(src, 'media.view_recordings') then
            return true
        end
        if media.zoneId and GtCam.Services.Permission.canAccessZone(src, media.zoneId) then
            return true
        end
        return true
    end

    return false
end

--- Capture a real game-view screenshot from the player's active camera and process storage in background.
--- Once captured from the client, persistence continues independently even if the player exits the camera.
---@param src integer
---@param payload table
---@return GtCamResult
function MediaService.captureScreenshot(src, payload)
    if not MediaService.getProviderName() then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.PROVIDER_UNAVAILABLE, 'Screenshot capture provider (screencapture) is not started.')
    end

    local okId, cameraId = GtCam.Validation.id(payload.cameraId)
    if not okId then return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera ID.') end

    local cam = GtCam.Services.Camera.getById(cameraId)
    if not cam then return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Camera not found.') end

    if not MediaService.canCaptureScreenshot(src, cameraId) then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.FORBIDDEN, 'You do not have permission to capture this camera.')
    end

    local quota = (Config.Media.storage.maxTotalBytes or (512 * 1024 * 1024))
    if GtCam.Repositories.Media.getTotalBytes() >= quota then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.CONFLICT, 'Media storage quota reached.')
    end

    local shotCfg = Config.Media.screenshot
    local encoding = shotCfg.encoding or 'webp'
    local mime = encoding == 'png' and 'image/png' or (encoding == 'jpg' and 'image/jpeg' or 'image/webp')
    local ext = encoding == 'jpg' and 'jpg' or encoding
    local mediaKey = GtCam.Utils.generateKey('scr', ('c%d'):format(cameraId))
    local filename = ('%s.%s'):format(mediaKey, ext)

    local zone = GtCam.Services.Zone.getById(cam.zoneId)
    local floor = GtCam.Services.Floor.getById(cam.floorId)
    local identifier = GtCam.Framework.getIdentifier(src) or ('src:%d'):format(src)
    local ownerJob = GtCam.Framework.getPrimaryJob(src)
    local playerName = GetPlayerName(src) or identifier
    local timestamp = MediaService.getAuthoritativeTimestamp()

    local mediaId = GtCam.Repositories.Media.create({
        mediaKey = mediaKey,
        cameraId = cam.id,
        zoneId = cam.zoneId,
        floorId = cam.floorId,
        cameraName = cam.name,
        zoneName = zone and zone.name or 'Unknown Zone',
        floorName = floor and floor.name or 'Unknown Floor',
        ownerJob = ownerJob,
        mediaType = 'screenshot',
        title = ('%s - %s'):format(cam.name, timestamp),
        storageProvider = 'local',
        storageReference = filename,
        mimeType = mime,
        fileSize = 0,
        durationMs = 0,
        resolutionWidth = shotCfg.maxWidth or 1280,
        resolutionHeight = shotCfg.maxHeight or 720,
        rotation = payload.rotation,
        zoom = tonumber(payload.zoom) or 1.0,
        captureStatus = 'pending',
        capturedBy = identifier,
        capturedByName = playerName,
        capturedAt = timestamp,
    })

    if not mediaId then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to queue screenshot metadata.')
    end

    TriggerEvent(GtCam.Constants.EVENTS.MEDIA_QUEUED, mediaId, 'screenshot', ownerJob)

    local settled = false
    SetTimeout(12000, function()
        if not settled then
            settled = true
            GtCam.Repositories.Media.updateStatus(mediaId, {
                captureStatus = 'failed',
                processingError = 'Capture provider timed out.',
                storageReference = filename,
                fileSize = 0,
                durationMs = 0,
            })
            TriggerEvent(GtCam.Constants.EVENTS.MEDIA_PROCESSING_FAILED, mediaId, 'Capture timeout')
            notifyPlayer(src, 'Unable to save screenshot.', 'error')
        end
    end)

    exports.screencapture:serverCapture(src, {
        encoding = encoding,
        maxWidth = shotCfg.maxWidth or 1280,
        maxHeight = shotCfg.maxHeight or 720,
    }, function(data)
        if settled then return end
        settled = true

        -- Decouple persistence from capture callback/camera session
        CreateThread(function()
            TriggerEvent(GtCam.Constants.EVENTS.MEDIA_PROCESSING_STARTED, mediaId)
            local rawBytes = type(data) == 'string' and decodeBase64(data) or nil
            if not rawBytes or #rawBytes == 0 or #rawBytes > (shotCfg.maxBytes or (5 * 1024 * 1024)) then
                GtCam.Repositories.Media.updateStatus(mediaId, {
                    captureStatus = 'failed',
                    processingError = 'Invalid or oversized screenshot payload.',
                    storageReference = filename,
                    fileSize = 0,
                    durationMs = 0,
                })
                TriggerEvent(GtCam.Constants.EVENTS.MEDIA_PROCESSING_FAILED, mediaId, 'Invalid image data')
                notifyPlayer(src, 'Unable to save screenshot.', 'error')
                return
            end

            local saved, byteCount = GtCam.Adapters.MediaStorage.saveFile(filename, rawBytes)
            if not saved then
                GtCam.Repositories.Media.updateStatus(mediaId, {
                    captureStatus = 'failed',
                    processingError = 'Storage write failed.',
                    storageReference = filename,
                    fileSize = 0,
                    durationMs = 0,
                })
                TriggerEvent(GtCam.Constants.EVENTS.MEDIA_PROCESSING_FAILED, mediaId, 'Storage write failed')
                notifyPlayer(src, 'Unable to save screenshot.', 'error')
                return
            end

            local completedAt = MediaService.getAuthoritativeTimestamp()
            GtCam.Repositories.Media.updateStatus(mediaId, {
                captureStatus = 'completed',
                processingError = nil,
                storageReference = filename,
                fileSize = byteCount,
                durationMs = 0,
                resolutionWidth = shotCfg.maxWidth or 1280,
                resolutionHeight = shotCfg.maxHeight or 720,
                completedAt = completedAt,
            })

            local record = GtCam.Repositories.Media.findById(mediaId)
            TriggerEvent(GtCam.Constants.EVENTS.MEDIA_SCREENSHOT, record)
            TriggerEvent(GtCam.Constants.EVENTS.MEDIA_SCREENSHOT_CREATED, {
                id = mediaId,
                cameraId = cam.id,
                zoneId = cam.zoneId,
                ownerJob = ownerJob,
                mediaType = 'screenshot',
            })
            notifyPlayer(src, 'Screenshot saved successfully.', 'success')
        end)
    end, 'base64')

    return GtCam.Utils.ok({
        mediaId = mediaId,
        status = 'pending',
        message = 'Screenshot captured. Saving in background.',
    })
end

--- Start a real WebM video recording via screencapture (experimental).
---@param src integer
---@param payload table
---@return GtCamResult
function MediaService.startRecording(src, payload)
    local caps = MediaService.getCapabilities()
    if not caps.recordingAvailable then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.PROVIDER_UNAVAILABLE, 'Video recording provider (screencapture) is unavailable.')
    end

    if activeRecordings[src] then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.OPERATION_IN_PROGRESS, 'A recording is already active.')
    end

    local recCfg = Config.Media.recording
    if activeRecordingCount >= (recCfg.maxConcurrentGlobal or 4) then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.RATE_LIMITED, 'Maximum concurrent server recordings reached.')
    end

    local okId, cameraId = GtCam.Validation.id(payload.cameraId)
    if not okId then return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera ID.') end

    local cam = GtCam.Services.Camera.getById(cameraId)
    if not cam then return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Camera not found.') end

    if not MediaService.canRecordCamera(src, cameraId) then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.FORBIDDEN, 'You do not have permission to record this camera.')
    end

    local zone = GtCam.Services.Zone.getById(cam.zoneId)
    local floor = GtCam.Services.Floor.getById(cam.floorId)
    local identifier = GtCam.Framework.getIdentifier(src) or ('src:%d'):format(src)
    local ownerJob = GtCam.Framework.getPrimaryJob(src)
    local playerName = GetPlayerName(src) or identifier
    local timestamp = MediaService.getAuthoritativeTimestamp()
    local mediaKey = GtCam.Utils.generateKey('rec', ('c%d'):format(cameraId))
    local filename = ('%s.webm'):format(mediaKey)

    local mediaId = GtCam.Repositories.Media.create({
        mediaKey = mediaKey,
        cameraId = cam.id,
        zoneId = cam.zoneId,
        floorId = cam.floorId,
        cameraName = cam.name,
        zoneName = zone and zone.name or 'Unknown Zone',
        floorName = floor and floor.name or 'Unknown Floor',
        ownerJob = ownerJob,
        mediaType = 'recording',
        title = ('%s - %s'):format(cam.name, timestamp),
        storageProvider = 'local',
        storageReference = filename,
        mimeType = 'video/webm',
        fileSize = 0,
        durationMs = 0,
        resolutionWidth = recCfg.maxWidth or 1280,
        resolutionHeight = recCfg.maxHeight or 720,
        rotation = payload.rotation,
        zoom = tonumber(payload.zoom) or 1.0,
        captureStatus = 'recording',
        capturedBy = identifier,
        capturedByName = playerName,
        capturedAt = timestamp,
    })

    if not mediaId then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to initialize recording metadata.')
    end

    local startedAt = GetGameTimer()
    local captureId = exports.screencapture:startVideoCapture(src, {
        duration = recCfg.maxDurationSec or 300,
        maxWidth = recCfg.maxWidth or 1280,
        maxHeight = recCfg.maxHeight or 720,
    }, function(result)
        local session = activeRecordings[src]
        if session and session.mediaId == mediaId then
            activeRecordings[src] = nil
            activeRecordingCount = math.max(0, activeRecordingCount - 1)
        end

        local durationMs = math.max(0, GetGameTimer() - startedAt)
        if type(result) == 'table' and result.status == 'success' and result.filePath then
            local okImport, bytes = GtCam.Adapters.MediaStorage.importFile(result.filePath, filename)
            if okImport and bytes > 0 and bytes <= (recCfg.maxBytes or (80 * 1024 * 1024)) then
                GtCam.Repositories.Media.updateStatus(mediaId, {
                    captureStatus = 'completed',
                    processingError = nil,
                    storageReference = filename,
                    fileSize = bytes,
                    durationMs = durationMs,
                    resolutionWidth = recCfg.maxWidth or 1280,
                    resolutionHeight = recCfg.maxHeight or 720,
                    completedAt = MediaService.getAuthoritativeTimestamp(),
                })
                local completed = GtCam.Repositories.Media.findById(mediaId)
                TriggerEvent(GtCam.Constants.EVENTS.MEDIA_REC_COMPLETED, {
                    id = mediaId,
                    cameraId = cam.id,
                    zoneId = cam.zoneId,
                    ownerJob = ownerJob,
                    mediaType = 'recording',
                    durationMs = durationMs,
                })
                TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_REC_STATUS, src, {
                    active = false,
                    status = 'completed',
                    mediaId = mediaId,
                })
                notifyPlayer(src, 'Recording saved successfully.', 'success')
                return
            end
        end

        local errMsg = (result and result.error) or 'Recording failed to finalize.'
        GtCam.Repositories.Media.updateStatus(mediaId, {
            captureStatus = 'failed',
            processingError = errMsg,
            storageReference = filename,
            fileSize = 0,
            durationMs = durationMs,
            resolutionWidth = recCfg.maxWidth or 1280,
            resolutionHeight = recCfg.maxHeight or 720,
        })
        TriggerEvent(GtCam.Constants.EVENTS.MEDIA_REC_FAILED, mediaId, errMsg)
        TriggerEvent(GtCam.Constants.EVENTS.MEDIA_PROCESSING_FAILED, mediaId, errMsg)
        TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_REC_STATUS, src, {
            active = false,
            status = 'failed',
            message = errMsg,
        })
        notifyPlayer(src, 'Recording processing failed.', 'error')
    end)

    if not captureId then
        GtCam.Repositories.Media.updateStatus(mediaId, {
            captureStatus = 'failed',
            storageReference = filename,
            fileSize = 0,
            durationMs = 0,
        })
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INTERNAL_ERROR, 'Failed to start video recording.')
    end

    activeRecordings[src] = {
        mediaId = mediaId,
        captureId = captureId,
        cameraId = cam.id,
        zoneId = cam.zoneId,
        startedAt = startedAt,
    }
    activeRecordingCount = activeRecordingCount + 1

    TriggerEvent(GtCam.Constants.EVENTS.MEDIA_REC_STARTED, mediaId, src, cam.id)
    return GtCam.Utils.ok({
        mediaId = mediaId,
        captureId = captureId,
        startedAt = startedAt,
        maxDurationSec = recCfg.maxDurationSec or 300,
    })
end

--- Stop an active video recording for a player.
---@param src integer
---@return GtCamResult
function MediaService.stopRecording(src)
    local session = activeRecordings[src]
    if not session then
        return GtCam.Utils.ok({ active = false })
    end

    if MediaService.getProviderName() == 'screencapture' then
        pcall(function()
            exports.screencapture:stopVideoCapture(session.captureId)
        end)
    end

    TriggerEvent(GtCam.Constants.EVENTS.MEDIA_REC_STOPPED, session.mediaId, src)
    return GtCam.Utils.ok({ active = false, finalizing = true, mediaId = session.mediaId })
end

--- List media records visible to the player.
---@param src integer
---@param filters table?
---@return GtCamResult
function MediaService.listForPlayer(src, filters)
    local rows = GtCam.Repositories.Media.findAll(filters)
    local allowed = {}
    for i = 1, #rows do
        if MediaService.canAccessMedia(src, rows[i]) then
            allowed[#allowed + 1] = rows[i]
        end
    end
    return GtCam.Utils.ok(allowed)
end

--- Retrieve a media file encoded as a base64 data URI for authorized in-game NUI preview.
---@param src integer
---@param mediaId integer
---@return GtCamResult
function MediaService.getContent(src, mediaId)
    local media = GtCam.Repositories.Media.findById(mediaId)
    if not media then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Media item not found.')
    end
    if not MediaService.canAccessMedia(src, media) then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.FORBIDDEN, 'You do not have permission to view this media.')
    end
    local bytes = GtCam.Adapters.MediaStorage.readFile(media.storageReference)
    if not bytes then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Stored media file is missing.')
    end
    local maxPreview = 12 * 1024 * 1024
    if #bytes > maxPreview then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.CONFLICT, 'Media file is too large for inline NUI preview.')
    end
    return GtCam.Utils.ok({
        media = media,
        dataUri = ('data:%s;base64,%s'):format(media.mimeType, encodeBase64(bytes)),
    })
end

--- Delete a media record and its stored file (admin or explicit delete capability).
---@param src integer
---@param mediaId integer
---@return GtCamResult
function MediaService.delete(src, mediaId)
    if not GtCam.Security.Authorization.hasAdminCapability(src, 'media.delete')
        and not GtCam.Security.Authorization.hasAdminCapability(src, 'media.manage') then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.FORBIDDEN, 'Media deletion permission required.')
    end

    local media = GtCam.Repositories.Media.findById(mediaId)
    if not media then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Media item not found.')
    end

    GtCam.Adapters.MediaStorage.deleteFile(media.storageReference)
    GtCam.Repositories.Media.delete(mediaId)
    TriggerEvent(GtCam.Constants.EVENTS.MEDIA_DELETED, mediaId)
    return GtCam.Utils.ok({ id = mediaId })
end

--- Clean up any active recording on disconnect or resource stop.
AddEventHandler('playerDropped', function()
    if activeRecordings[source] then
        MediaService.stopRecording(source)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GtCam.Constants.RESOURCE_NAME then return end
    for src in pairs(activeRecordings) do
        MediaService.stopRecording(src)
    end
end)
