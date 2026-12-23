-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Repositories = GtCam.Repositories or {}

local MediaRepo = {}
GtCam.Repositories.Media = MediaRepo

--- Build parameterized WHERE clause from filter table.
---@param filters table?
---@return string whereSql
---@return any[] params
local function buildFilterSql(filters)
    local clauses = {}
    local params = {}
    local f = filters or {}

    if f.mediaType == 'screenshot' or f.mediaType == 'recording' then
        clauses[#clauses + 1] = 'media_type = ?'
        params[#params + 1] = f.mediaType
    end
    if f.cameraId then
        clauses[#clauses + 1] = 'camera_id = ?'
        params[#params + 1] = tonumber(f.cameraId)
    end
    if f.zoneId then
        clauses[#clauses + 1] = 'zone_id = ?'
        params[#params + 1] = tonumber(f.zoneId)
    end
    if f.floorId then
        clauses[#clauses + 1] = 'floor_id = ?'
        params[#params + 1] = tonumber(f.floorId)
    end
    if type(f.ownerJob) == 'string' and f.ownerJob ~= '' then
        clauses[#clauses + 1] = 'owner_job = ?'
        params[#params + 1] = f.ownerJob
    end
    if type(f.capturedBy) == 'string' and f.capturedBy ~= '' then
        clauses[#clauses + 1] = 'captured_by = ?'
        params[#params + 1] = f.capturedBy
    end
    local status = f.status or f.captureStatus
    if type(status) == 'string' and status ~= '' then
        clauses[#clauses + 1] = 'capture_status = ?'
        params[#params + 1] = status
    end
    if type(f.dateFrom) == 'string' and f.dateFrom ~= '' then
        clauses[#clauses + 1] = 'captured_at >= ?'
        params[#params + 1] = f.dateFrom
    end
    if type(f.dateTo) == 'string' and f.dateTo ~= '' then
        clauses[#clauses + 1] = 'captured_at <= ?'
        params[#params + 1] = f.dateTo
    end
    if type(f.search) == 'string' and f.search ~= '' then
        clauses[#clauses + 1] = '(title LIKE ? OR camera_name LIKE ? OR zone_name LIKE ? OR captured_by_name LIKE ?)'
        local like = '%' .. f.search .. '%'
        params[#params + 1] = like
        params[#params + 1] = like
        params[#params + 1] = like
        params[#params + 1] = like
    end

    return (#clauses > 0 and (' WHERE ' .. table.concat(clauses, ' AND ')) or ''), params
end

--- Find a media record by ID.
---@param mediaId integer
---@return table?
function MediaRepo.findById(mediaId)
    local row = MySQL.single.await('SELECT * FROM gt_cam_media WHERE id = ? LIMIT 1', { mediaId })
    if not row then return nil end
    return GtCam.Domain.Media.fromRow(row)
end

--- Query media records with optional filters, sorting, and pagination.
---@param filters table?
---@return table[]
function MediaRepo.findAll(filters)
    local whereSql, params = buildFilterSql(filters)
    local f = filters or {}
    local limit = math.min(100, math.max(1, tonumber(f.limit) or (Config.Media and Config.Media.storage.pageSize) or 24))
    local offset = math.max(0, tonumber(f.offset) or 0)
    local orderDir = (type(f.sort) == 'string' and f.sort:lower() == 'asc') and 'ASC' or 'DESC'
    params[#params + 1] = limit
    params[#params + 1] = offset

    local rows = MySQL.query.await(
        ('SELECT * FROM gt_cam_media%s ORDER BY id %s LIMIT ? OFFSET ?'):format(whereSql, orderDir),
        params
    ) or {}

    local list = {}
    for i = 1, #rows do
        list[i] = GtCam.Domain.Media.fromRow(rows[i])
    end
    return list
end

--- Count media records matching filters.
---@param filters table?
---@return integer
function MediaRepo.count(filters)
    local whereSql, params = buildFilterSql(filters)
    local total = MySQL.scalar.await(('SELECT COUNT(*) FROM gt_cam_media%s'):format(whereSql), params)
    return tonumber(total) or 0
end

--- Return aggregate statistics for media records matching filters.
---@param filters table?
---@return table
function MediaRepo.getStatistics(filters)
    local whereSql, params = buildFilterSql(filters)
    local row = MySQL.single.await(
        ([[
            SELECT
                COUNT(*) AS total_count,
                SUM(CASE WHEN media_type = 'screenshot' THEN 1 ELSE 0 END) AS screenshot_count,
                SUM(CASE WHEN media_type = 'recording' THEN 1 ELSE 0 END) AS recording_count,
                COALESCE(SUM(CASE WHEN capture_status = 'completed' THEN file_size ELSE 0 END), 0) AS total_bytes,
                COALESCE(SUM(CASE WHEN capture_status = 'completed' AND media_type = 'recording' THEN duration_ms ELSE 0 END), 0) AS total_duration_ms
            FROM gt_cam_media%s
        ]]):format(whereSql),
        params
    ) or {}
    return {
        totalCount = tonumber(row.total_count) or 0,
        screenshotCount = tonumber(row.screenshot_count) or 0,
        recordingCount = tonumber(row.recording_count) or 0,
        totalBytes = tonumber(row.total_bytes) or 0,
        totalDurationMs = tonumber(row.total_duration_ms) or 0,
    }
end

--- Insert a new media metadata row and return its numeric ID.
---@param data table
---@return integer?
function MediaRepo.create(data)
    local id = MySQL.insert.await(
        [[
            INSERT INTO gt_cam_media (
                media_key, camera_id, zone_id, floor_id,
                camera_name, zone_name, floor_name, owner_job,
                media_type, title, storage_provider, storage_reference,
                mime_type, file_size, duration_ms,
                resolution_width, resolution_height, rotation_json, zoom,
                capture_status, processing_error, captured_by, captured_by_name, captured_at, completed_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            data.mediaKey,
            data.cameraId,
            data.zoneId,
            data.floorId,
            data.cameraName,
            data.zoneName,
            data.floorName,
            data.ownerJob,
            data.mediaType,
            data.title,
            data.storageProvider or 'local',
            data.storageReference,
            data.mimeType,
            data.fileSize or 0,
            data.durationMs or 0,
            data.resolutionWidth or 0,
            data.resolutionHeight or 0,
            data.rotation and json.encode(data.rotation) or nil,
            data.zoom or 1.0,
            data.captureStatus or 'pending',
            data.processingError,
            data.capturedBy,
            data.capturedByName,
            data.capturedAt,
            data.completedAt,
        }
    )
    return id and tonumber(id) or nil
end

--- Update capture status, file size, duration, error, or completion timestamp.
---@param mediaId integer
---@param fields table
---@return boolean
function MediaRepo.updateStatus(mediaId, fields)
    local affected = MySQL.update.await(
        [[
            UPDATE gt_cam_media
            SET capture_status = ?, processing_error = ?, storage_reference = ?,
                file_size = ?, duration_ms = ?, resolution_width = ?, resolution_height = ?, completed_at = ?
            WHERE id = ?
        ]],
        {
            fields.captureStatus,
            fields.processingError,
            fields.storageReference,
            fields.fileSize or 0,
            fields.durationMs or 0,
            fields.resolutionWidth or 0,
            fields.resolutionHeight or 0,
            fields.completedAt,
            mediaId,
        }
    )
    return (affected or 0) > 0
end

--- Rename a media item's display title.
---@param mediaId integer
---@param title string
---@return boolean
function MediaRepo.rename(mediaId, title)
    local affected = MySQL.update.await('UPDATE gt_cam_media SET title = ? WHERE id = ?', { title, mediaId })
    return (affected or 0) > 0
end

--- Delete a media metadata record.
---@param mediaId integer
---@return boolean
function MediaRepo.delete(mediaId)
    local affected = MySQL.update.await('DELETE FROM gt_cam_media WHERE id = ?', { mediaId })
    return (affected or 0) > 0
end

--- Sum total stored bytes across completed media records.
---@return integer
function MediaRepo.getTotalBytes()
    local total = MySQL.scalar.await(
        "SELECT COALESCE(SUM(file_size), 0) FROM gt_cam_media WHERE capture_status = 'completed'"
    )
    return tonumber(total) or 0
end
