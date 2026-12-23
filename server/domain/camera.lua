-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Domain = GtCam.Domain or {}

local Camera = {}
GtCam.Domain.Camera = Camera

--- Map a database row to a normalized Camera domain entity.
---@param row table
---@return GtCamCamera
function Camera.fromRow(row)
    local enabled = row.enabled == 1 or row.enabled == true
    return {
        id = tonumber(row.id) or 0,
        cameraKey = row.camera_key,
        floorId = tonumber(row.floor_id) or 0,
        zoneId = row.zone_id and tonumber(row.zone_id) or nil,
        name = row.name,
        description = row.description,
        modelName = row.model_name,
        modelHash = tonumber(row.model_hash) or 0,
        position = {
            x = tonumber(row.pos_x) or 0.0,
            y = tonumber(row.pos_y) or 0.0,
            z = tonumber(row.pos_z) or 0.0,
        },
        rotation = {
            pitch = tonumber(row.rot_pitch) or 0.0,
            roll = tonumber(row.rot_roll) or 0.0,
            yaw = tonumber(row.rot_yaw) or 0.0,
        },
        interiorId = tonumber(row.interior_id) or 0,
        lensOffset = {
            x = tonumber(row.lens_offset_x) or 0.0,
            y = tonumber(row.lens_offset_y) or 0.0,
            z = tonumber(row.lens_offset_z) or 0.0,
        },
        lensClearance = tonumber(row.lens_clearance) or 0.16,
        rotationOffset = {
            pitch = tonumber(row.rot_offset_pitch) or 0.0,
            roll = tonumber(row.rot_offset_roll) or 0.0,
            yaw = tonumber(row.rot_offset_yaw) or 0.0,
        },
        horizontalLimit = tonumber(row.horizontal_limit) or 45.0,
        verticalMin = tonumber(row.vertical_min) or -45.0,
        verticalMax = tonumber(row.vertical_max) or 15.0,
        defaultFov = tonumber(row.default_fov) or Config.Viewing.defaultFov,
        minZoom = tonumber(row.min_zoom) or Config.Viewing.minZoom,
        maxZoom = tonumber(row.max_zoom) or Config.Viewing.maxZoom,
        manualCalibration = row.manual_calibration == 1 or row.manual_calibration == true,
        enabled = enabled,
        status = enabled and GtCam.Constants.CAMERA_STATUS.ONLINE or GtCam.Constants.CAMERA_STATUS.DISABLED,
        registrationSource = row.registration_source or GtCam.Constants.REGISTRATION_SOURCES.MANUAL,
        createdAt = row.created_at and tostring(row.created_at) or nil,
        updatedAt = row.updated_at and tostring(row.updated_at) or nil,
    }
end

--- Determine whether two camera placements represent the same physical camera.
---@param a GtCamCamera
---@param candidate table
---@param posTolerance number?
---@param headingTolerance number?
---@return boolean
function Camera.isDuplicateOf(a, candidate, posTolerance, headingTolerance)
    local pTol = posTolerance or Config.Discovery.duplicatePositionTolerance
    local hTol = headingTolerance or Config.Discovery.duplicateHeadingTolerance

    if a.modelHash ~= candidate.modelHash then
        return false
    end

    if (a.interiorId or 0) ~= (candidate.interiorId or 0) then
        return false
    end

    local dist = GtCam.Geometry.distance3D(a.position, candidate.position)
    if dist > pTol then
        return false
    end

    local yawDiff = GtCam.Utils.angleDiff(a.rotation.yaw or 0.0, candidate.rotation.yaw or 0.0)
    return yawDiff <= hTol
end
