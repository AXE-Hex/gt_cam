-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Services = GtCam.Services or {}

local CameraService = {}
GtCam.Services.Camera = CameraService

---@type table<integer, GtCamCamera>
local cameraCache = {}
---@type table<integer, string>
local runtimeStatusOverrides = {}

--- Rebuild the in-memory camera cache from the database.
function CameraService.refreshCache()
    local rows = GtCam.Repositories.Camera.findAll()
    cameraCache = {}
    for i = 1, #rows do
        local cam = rows[i]
        local override = runtimeStatusOverrides[cam.id]
        if override and cam.enabled then
            cam.status = override
        end
        cameraCache[cam.id] = cam
    end
end

--- Return a single cached camera by ID.
---@param cameraId integer
---@return GtCamCamera?
function CameraService.getById(cameraId)
    return cameraCache[cameraId]
end

--- Return all cached cameras optionally filtered by zoneId, floorId, enabled, or status.
---@param filters table?
---@return GtCamCamera[]
function CameraService.getAll(filters)
    local result = {}
    for _, cam in pairs(cameraCache) do
        local match = true
        if filters then
            if filters.zoneId and cam.zoneId ~= filters.zoneId then match = false end
            if filters.floorId and cam.floorId ~= filters.floorId then match = false end
            if filters.enabled ~= nil and cam.enabled ~= filters.enabled then match = false end
            if filters.status and cam.status ~= filters.status then match = false end
        end
        if match then
            result[#result + 1] = cam
        end
    end
    table.sort(result, function(a, b)
        return a.name:lower() < b.name:lower()
    end)
    return result
end

--- Return cameras belonging to a zone.
---@param zoneId integer
---@return GtCamCamera[]
function CameraService.getByZone(zoneId)
    return CameraService.getAll({ zoneId = zoneId })
end

--- Return cameras belonging to a floor.
---@param floorId integer
---@return GtCamCamera[]
function CameraService.getByFloor(floorId)
    return CameraService.getAll({ floorId = floorId })
end

--- Check whether a candidate placement duplicates an existing registered camera.
---@param candidate table
---@return GtCamCamera?
function CameraService.findDuplicate(candidate)
    for _, existing in pairs(cameraCache) do
        if GtCam.Domain.Camera.isDuplicateOf(existing, candidate) then
            return existing
        end
    end
    return nil
end

--- Generate a unique predictable camera name within a floor.
---@param floorId integer
---@param basePrefix string?
---@return string
local function generateCameraName(floorId, basePrefix)
    local prefix = basePrefix or 'Camera'
    local existing = CameraService.getByFloor(floorId)
    local index = #existing + 1
    local used = {}
    for i = 1, #existing do
        used[existing[i].name] = true
    end
    while true do
        local candidate = ('%s %03d'):format(prefix, index)
        if not used[candidate] then
            return candidate
        end
        index = index + 1
    end
end

--- Register a single camera manually or via discovery.
---@param payload table
---@param sourceType 'manual'|'discovery'
---@return GtCamResult
function CameraService.register(payload, sourceType)
    local modelDef = GtCam.Utils.getCameraModel(payload.modelName or payload.modelHash)
    if not modelDef then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Unsupported or unrecognized camera model.')
    end

    local posOk, pos = GtCam.Validation.vec3(payload.position)
    if not posOk then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera coordinates.')
    end

    local rotOk, rot = GtCam.Validation.rotation(payload.rotation)
    if not rotOk then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera orientation.')
    end

    local interiorId = math.floor(tonumber(payload.interiorId) or 0)
    local duplicate = CameraService.findDuplicate({
        modelHash = modelDef.hash,
        position = pos,
        rotation = rot,
        interiorId = interiorId,
    })
    if duplicate then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DUPLICATE, 'This camera is already registered.', { existingId = duplicate.id })
    end

    local floorId = tonumber(payload.floorId)
    local zoneId = tonumber(payload.zoneId)
    local floor = floorId and GtCam.Services.Floor.getById(floorId) or nil

    if not floor then
        local zone = zoneId and GtCam.Services.Zone.getById(zoneId) or GtCam.Services.Zone.findContainingPoint(pos)
        if not zone then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Target zone not found for camera.')
        end
        floor = GtCam.Services.Floor.resolveOrCreateForElevation(zone, pos.z)
        if not floor then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to resolve or create target floor.')
        end
    end

    local name = nil
    if payload.name then
        local nameOk, cleaned = GtCam.Validation.string(payload.name, 1, 96)
        if not nameOk then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera name.')
        end
        name = cleaned
    else
        name = generateCameraName(floor.id)
    end

    local descOk, description = GtCam.Validation.optionalString(payload.description, 255)
    if not descOk then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Camera description exceeds 255 characters.')
    end

    local calibration = GtCam.Validation.cameraCalibration(payload, modelDef)
    local cameraKey = GtCam.Utils.generateKey('cam', name)

    local cameraId = GtCam.Repositories.Camera.create({
        cameraKey = cameraKey,
        floorId = floor.id,
        name = name,
        description = description,
        modelName = modelDef.model,
        modelHash = modelDef.hash,
        position = pos,
        rotation = rot,
        interiorId = interiorId,
        lensOffset = calibration.lensOffset,
        lensClearance = calibration.lensClearance,
        rotationOffset = calibration.rotationOffset,
        horizontalLimit = calibration.horizontalLimit,
        verticalMin = calibration.verticalMin,
        verticalMax = calibration.verticalMax,
        defaultFov = calibration.defaultFov,
        minZoom = calibration.minZoom,
        maxZoom = calibration.maxZoom,
        manualCalibration = payload.manualCalibration == true,
        enabled = payload.enabled ~= false,
        registrationSource = sourceType or GtCam.Constants.REGISTRATION_SOURCES.MANUAL,
    })

    if not cameraId then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to persist camera registration.')
    end

    CameraService.refreshCache()
    local created = cameraCache[cameraId]
    TriggerEvent(GtCam.Constants.EVENTS.CAMERA_REGISTERED, created)
    return GtCam.Utils.ok(created)
end

--- Register a batch of cameras discovered during a controlled zone scan.
---@param zoneId integer
---@param candidates table[]
---@return GtCamResult
function CameraService.registerDiscoveredBatch(zoneId, candidates)
    local zone = GtCam.Services.Zone.getById(zoneId)
    if not zone then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Zone not found.')
    end

    if type(candidates) ~= 'table' then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Discovery candidates must be an array.')
    end

    local maxBatch = Config.Discovery.maxObjectsPerBatch or 150
    local count = math.min(#candidates, maxBatch)
    local summary = {
        newlyRegistered = 0,
        alreadyRegistered = 0,
        outsideZone = 0,
        unsupportedModel = 0,
        failed = 0,
        needsReview = 0,
    }

    for i = 1, count do
        local c = candidates[i]
        local modelDef = GtCam.Utils.getCameraModel(c.modelName or c.modelHash)
        local posOk, pos = GtCam.Validation.vec3(c.position)
        local rotOk, rot = GtCam.Validation.rotation(c.rotation)

        if not modelDef then
            summary.unsupportedModel = summary.unsupportedModel + 1
        elseif not posOk or not rotOk or not GtCam.Geometry.pointInZone(pos, zone.polygon, zone.minZ, zone.maxZ) then
            summary.outsideZone = summary.outsideZone + 1
        else
            local existing = CameraService.findDuplicate({
                modelHash = modelDef.hash,
                position = pos,
                rotation = rot,
                interiorId = math.floor(tonumber(c.interiorId) or 0),
            })
            if existing then
                summary.alreadyRegistered = summary.alreadyRegistered + 1
            else
                local floor, needsReview = GtCam.Services.Floor.resolveOrCreateForElevation(zone, pos.z)
                if not floor then
                    summary.failed = summary.failed + 1
                else
                    if needsReview then summary.needsReview = summary.needsReview + 1 end
                    local res = CameraService.register({
                        floorId = floor.id,
                        modelName = modelDef.model,
                        position = pos,
                        rotation = rot,
                        interiorId = c.interiorId or 0,
                    }, GtCam.Constants.REGISTRATION_SOURCES.DISCOVERY)
                    if res.ok then
                        summary.newlyRegistered = summary.newlyRegistered + 1
                    else
                        summary.failed = summary.failed + 1
                    end
                end
            end
        end
    end

    return GtCam.Utils.ok(summary)
end

--- Update an existing camera's metadata, floor assignment, status, or calibration.
---@param cameraId integer
---@param payload table
---@return GtCamResult
function CameraService.update(cameraId, payload)
    local existing = cameraCache[cameraId]
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Camera not found.')
    end

    local modelDef = GtCam.Utils.getCameraModel(existing.modelName)
    if not modelDef then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INTERNAL_ERROR, 'Camera model definition missing.')
    end

    local floorId = existing.floorId
    if payload.floorId ~= nil then
        local okId, parsedFloorId = GtCam.Validation.id(payload.floorId)
        if not okId or not GtCam.Services.Floor.getById(parsedFloorId) then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Target floor not found.')
        end
        floorId = parsedFloorId
    end

    local name = existing.name
    if payload.name ~= nil then
        local ok, cleaned = GtCam.Validation.string(payload.name, 1, 96)
        if not ok then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera name.')
        end
        name = cleaned
    end

    local description = existing.description
    if payload.description ~= nil then
        local ok, cleaned = GtCam.Validation.optionalString(payload.description, 255)
        if not ok then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera description.')
        end
        description = cleaned
    end

    local calSource = payload.resetCalibration and modelDef or {
        lensOffset = payload.lensOffset or existing.lensOffset,
        lensClearance = payload.lensClearance or existing.lensClearance,
        rotationOffset = payload.rotationOffset or existing.rotationOffset,
        horizontalLimit = payload.horizontalLimit or existing.horizontalLimit,
        verticalMin = payload.verticalMin or existing.verticalMin,
        verticalMax = payload.verticalMax or existing.verticalMax,
        defaultFov = payload.defaultFov or existing.defaultFov,
        minZoom = payload.minZoom or existing.minZoom,
        maxZoom = payload.maxZoom or existing.maxZoom,
    }
    local calibration = GtCam.Validation.cameraCalibration(calSource, modelDef)
    local manualCalibration = payload.resetCalibration and false or (
        payload.manualCalibration ~= nil and (payload.manualCalibration == true) or existing.manualCalibration
    )
    local enabled = payload.enabled ~= nil and (payload.enabled == true) or existing.enabled

    local ok = GtCam.Repositories.Camera.update(cameraId, {
        floorId = floorId,
        name = name,
        description = description,
        lensOffset = calibration.lensOffset,
        lensClearance = calibration.lensClearance,
        rotationOffset = calibration.rotationOffset,
        horizontalLimit = calibration.horizontalLimit,
        verticalMin = calibration.verticalMin,
        verticalMax = calibration.verticalMax,
        defaultFov = calibration.defaultFov,
        minZoom = calibration.minZoom,
        maxZoom = calibration.maxZoom,
        manualCalibration = manualCalibration,
        enabled = enabled,
    })

    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to update camera.')
    end

    CameraService.refreshCache()
    local updated = cameraCache[cameraId]
    if not updated.enabled then
        GtCam.Services.Permission.revalidateActiveSessions()
    end
    TriggerEvent(GtCam.Constants.EVENTS.CAMERA_UPDATED, updated)
    return GtCam.Utils.ok(updated)
end

--- Delete a camera registration (world map prop is untouched).
---@param cameraId integer
---@return GtCamResult
function CameraService.delete(cameraId)
    local existing = cameraCache[cameraId]
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Camera not found.')
    end

    local ok = GtCam.Repositories.Camera.delete(cameraId)
    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to delete camera.')
    end

    runtimeStatusOverrides[cameraId] = nil
    CameraService.refreshCache()
    GtCam.Services.Permission.revalidateActiveSessions()
    TriggerEvent(GtCam.Constants.EVENTS.CAMERA_REMOVED, cameraId, existing.zoneId)
    return GtCam.Utils.ok({ id = cameraId })
end

--- Update a camera's temporary runtime status (e.g. online, offline, unavailable) for trusted integrations.
---@param cameraId integer
---@param status string
---@return GtCamResult
function CameraService.setRuntimeStatus(cameraId, status)
    local cam = cameraCache[cameraId]
    if not cam then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Camera not found.')
    end

    local statuses = GtCam.Constants.CAMERA_STATUS
    if status ~= statuses.ONLINE and status ~= statuses.OFFLINE and status ~= statuses.UNAVAILABLE then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid runtime camera status.')
    end

    runtimeStatusOverrides[cameraId] = status == statuses.ONLINE and nil or status
    cam.status = cam.enabled and status or statuses.DISABLED
    if cam.status ~= statuses.ONLINE then
        GtCam.Services.Permission.revalidateActiveSessions()
    end
    TriggerEvent(GtCam.Constants.EVENTS.CAMERA_STATUS_CHANGED, cameraId, cam.status)
    return GtCam.Utils.ok({ id = cameraId, status = cam.status })
end
