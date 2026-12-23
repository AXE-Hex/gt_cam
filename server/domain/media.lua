-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Domain = GtCam.Domain or {}

local Media = {}
GtCam.Domain.Media = Media

--- Map a database row to a normalized Media domain entity.
---@param row table
---@return table
function Media.fromRow(row)
    return {
        id = tonumber(row.id) or 0,
        mediaKey = row.media_key,
        cameraId = row.camera_id and tonumber(row.camera_id) or nil,
        zoneId = row.zone_id and tonumber(row.zone_id) or nil,
        floorId = row.floor_id and tonumber(row.floor_id) or nil,
        cameraName = row.camera_name,
        zoneName = row.zone_name,
        floorName = row.floor_name,
        ownerJob = row.owner_job,
        mediaType = row.media_type,
        title = row.title,
        storageProvider = row.storage_provider,
        storageReference = row.storage_reference,
        mimeType = row.mime_type,
        fileSize = tonumber(row.file_size) or 0,
        durationMs = tonumber(row.duration_ms) or 0,
        resolutionWidth = tonumber(row.resolution_width) or 0,
        resolutionHeight = tonumber(row.resolution_height) or 0,
        rotation = GtCam.Utils.safeJsonDecode(row.rotation_json, nil),
        zoom = tonumber(row.zoom) or 1.0,
        captureStatus = row.capture_status or 'pending',
        processingError = row.processing_error,
        capturedBy = row.captured_by,
        capturedByName = row.captured_by_name,
        capturedAt = row.captured_at,
        completedAt = row.completed_at,
        createdAt = row.created_at and tostring(row.created_at) or nil,
        updatedAt = row.updated_at and tostring(row.updated_at) or nil,
    }
end
