-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Repositories = GtCam.Repositories or {}

local CameraRepo = {}
GtCam.Repositories.Camera = CameraRepo

local BASE_SELECT = [[
    SELECT c.*, f.zone_id
    FROM gt_cam_cameras c
    INNER JOIN gt_cam_floors f ON f.id = c.floor_id
]]

--- Retrieve all registered cameras joined with their owning zone_id.
---@return GtCamCamera[]
function CameraRepo.findAll()
    local rows = MySQL.query.await(BASE_SELECT .. ' ORDER BY f.zone_id ASC, c.floor_id ASC, c.name ASC, c.id ASC') or {}
    local cameras = {}
    for i = 1, #rows do
        cameras[i] = GtCam.Domain.Camera.fromRow(rows[i])
    end
    return cameras
end

--- Retrieve a single camera by numeric ID.
---@param cameraId integer
---@return GtCamCamera?
function CameraRepo.findById(cameraId)
    local row = MySQL.single.await(BASE_SELECT .. ' WHERE c.id = ? LIMIT 1', { cameraId })
    if not row then return nil end
    return GtCam.Domain.Camera.fromRow(row)
end

--- Retrieve cameras belonging to a zone.
---@param zoneId integer
---@return GtCamCamera[]
function CameraRepo.findByZone(zoneId)
    local rows = MySQL.query.await(
        BASE_SELECT .. ' WHERE f.zone_id = ? ORDER BY f.display_order ASC, c.name ASC, c.id ASC',
        { zoneId }
    ) or {}
    local cameras = {}
    for i = 1, #rows do
        cameras[i] = GtCam.Domain.Camera.fromRow(rows[i])
    end
    return cameras
end

--- Retrieve cameras belonging to a floor.
---@param floorId integer
---@return GtCamCamera[]
function CameraRepo.findByFloor(floorId)
    local rows = MySQL.query.await(
        BASE_SELECT .. ' WHERE c.floor_id = ? ORDER BY c.name ASC, c.id ASC',
        { floorId }
    ) or {}
    local cameras = {}
    for i = 1, #rows do
        cameras[i] = GtCam.Domain.Camera.fromRow(rows[i])
    end
    return cameras
end

--- Insert a new camera registration and return its numeric ID.
---@param data table
---@return integer?
function CameraRepo.create(data)
    local insertId = MySQL.insert.await(
        [[
            INSERT INTO gt_cam_cameras (
                camera_key, floor_id, name, description, model_name, model_hash,
                pos_x, pos_y, pos_z, rot_pitch, rot_roll, rot_yaw, interior_id,
                lens_offset_x, lens_offset_y, lens_offset_z, lens_clearance,
                rot_offset_pitch, rot_offset_roll, rot_offset_yaw,
                horizontal_limit, vertical_min, vertical_max,
                default_fov, min_zoom, max_zoom,
                manual_calibration, enabled, registration_source
            ) VALUES (
                ?, ?, ?, ?, ?, ?,
                ?, ?, ?, ?, ?, ?, ?,
                ?, ?, ?, ?,
                ?, ?, ?,
                ?, ?, ?,
                ?, ?, ?,
                ?, ?, ?
            )
        ]],
        {
            data.cameraKey,
            data.floorId,
            data.name,
            data.description,
            data.modelName,
            data.modelHash,
            data.position.x,
            data.position.y,
            data.position.z,
            data.rotation.pitch,
            data.rotation.roll,
            data.rotation.yaw,
            data.interiorId or 0,
            data.lensOffset.x,
            data.lensOffset.y,
            data.lensOffset.z,
            data.lensClearance or 0.16,
            data.rotationOffset.pitch,
            data.rotationOffset.roll,
            data.rotationOffset.yaw,
            data.horizontalLimit,
            data.verticalMin,
            data.verticalMax,
            data.defaultFov,
            data.minZoom,
            data.maxZoom,
            data.manualCalibration and 1 or 0,
            data.enabled and 1 or 0,
            data.registrationSource or GtCam.Constants.REGISTRATION_SOURCES.MANUAL,
        }
    )
    return insertId and tonumber(insertId) or nil
end

--- Update an existing camera record.
---@param cameraId integer
---@param data table
---@return boolean
function CameraRepo.update(cameraId, data)
    local affected = MySQL.update.await(
        [[
            UPDATE gt_cam_cameras
            SET floor_id = ?, name = ?, description = ?,
                lens_offset_x = ?, lens_offset_y = ?, lens_offset_z = ?, lens_clearance = ?,
                rot_offset_pitch = ?, rot_offset_roll = ?, rot_offset_yaw = ?,
                horizontal_limit = ?, vertical_min = ?, vertical_max = ?,
                default_fov = ?, min_zoom = ?, max_zoom = ?,
                manual_calibration = ?, enabled = ?
            WHERE id = ?
        ]],
        {
            data.floorId,
            data.name,
            data.description,
            data.lensOffset.x,
            data.lensOffset.y,
            data.lensOffset.z,
            data.lensClearance or 0.16,
            data.rotationOffset.pitch,
            data.rotationOffset.roll,
            data.rotationOffset.yaw,
            data.horizontalLimit,
            data.verticalMin,
            data.verticalMax,
            data.defaultFov,
            data.minZoom,
            data.maxZoom,
            data.manualCalibration and 1 or 0,
            data.enabled and 1 or 0,
            cameraId,
        }
    )
    return (affected or 0) > 0
end

--- Move a camera to a different floor.
---@param cameraId integer
---@param targetFloorId integer
---@return boolean
function CameraRepo.moveToFloor(cameraId, targetFloorId)
    local affected = MySQL.update.await(
        'UPDATE gt_cam_cameras SET floor_id = ? WHERE id = ?',
        { targetFloorId, cameraId }
    )
    return (affected or 0) > 0
end

--- Delete a camera registration (does not affect the world GTA V object).
---@param cameraId integer
---@return boolean
function CameraRepo.delete(cameraId)
    local affected = MySQL.update.await(
        'DELETE FROM gt_cam_cameras WHERE id = ?',
        { cameraId }
    )
    return (affected or 0) > 0
end
