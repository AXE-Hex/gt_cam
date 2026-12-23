-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Services = GtCam.Services or {}

local ZoneService = {}
GtCam.Services.Zone = ZoneService

---@type table<integer, GtCamZone>
local zoneCache = {}

--- Rebuild the in-memory zone cache from the database.
function ZoneService.refreshCache()
    local rows = GtCam.Repositories.Zone.findAll()
    zoneCache = {}
    for i = 1, #rows do
        zoneCache[rows[i].id] = rows[i]
    end
end

--- Return all cached zones sorted by name.
---@return GtCamZone[]
function ZoneService.getAll()
    local list = {}
    for _, z in pairs(zoneCache) do
        list[#list + 1] = z
    end
    table.sort(list, function(a, b)
        return a.name:lower() < b.name:lower()
    end)
    return list
end

--- Return a single cached zone by ID.
---@param zoneId integer
---@return GtCamZone?
function ZoneService.getById(zoneId)
    return zoneCache[zoneId]
end

--- Create a new zone after validating geometry and metadata.
---@param payload table
---@return GtCamResult
function ZoneService.create(payload)
    local nameOk, name = GtCam.Validation.string(payload.name, 1, 96)
    if not nameOk then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Zone name must be between 1 and 96 characters.')
    end

    local descOk, description = GtCam.Validation.optionalString(payload.description, 255)
    if not descOk then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Zone description exceeds 255 characters.')
    end

    local geomOk, geomErr, polygon = GtCam.Validation.zoneGeometry(payload.polygon, payload.minZ, payload.maxZ)
    if not geomOk then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, geomErr)
    end

    local minZ = tonumber(payload.minZ)
    local maxZ = tonumber(payload.maxZ)
    local groundZ = tonumber(payload.groundZ) or minZ
    groundZ = GtCam.Utils.clamp(groundZ, minZ, maxZ)

    local zoneKey = GtCam.Utils.generateKey('zn', name)
    local zoneId = GtCam.Repositories.Zone.create({
        zoneKey = zoneKey,
        name = name,
        description = description,
        polygon = polygon,
        minZ = minZ,
        maxZ = maxZ,
        groundZ = groundZ,
        enabled = payload.enabled ~= false,
    })

    if not zoneId then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to create zone.')
    end

    ZoneService.refreshCache()
    local created = zoneCache[zoneId]
    TriggerEvent(GtCam.Constants.EVENTS.ZONE_CREATED, created)
    return GtCam.Utils.ok(created)
end

--- Update an existing zone.
---@param zoneId integer
---@param payload table
---@return GtCamResult
function ZoneService.update(zoneId, payload)
    local existing = zoneCache[zoneId]
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Zone not found.')
    end

    local name = existing.name
    if payload.name ~= nil then
        local ok, cleaned = GtCam.Validation.string(payload.name, 1, 96)
        if not ok then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid zone name.')
        end
        name = cleaned
    end

    local description = existing.description
    if payload.description ~= nil then
        local ok, cleaned = GtCam.Validation.optionalString(payload.description, 255)
        if not ok then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid zone description.')
        end
        description = cleaned
    end

    local polygon = payload.polygon ~= nil and payload.polygon or existing.polygon
    local minZ = payload.minZ ~= nil and tonumber(payload.minZ) or existing.minZ
    local maxZ = payload.maxZ ~= nil and tonumber(payload.maxZ) or existing.maxZ

    local geomOk, geomErr, normPoly = GtCam.Validation.zoneGeometry(polygon, minZ, maxZ)
    if not geomOk then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, geomErr)
    end

    local groundZ = payload.groundZ ~= nil and (tonumber(payload.groundZ) or existing.groundZ) or existing.groundZ
    groundZ = GtCam.Utils.clamp(groundZ, minZ, maxZ)
    local enabled = payload.enabled ~= nil and (payload.enabled == true) or existing.enabled

    local ok = GtCam.Repositories.Zone.update(zoneId, {
        name = name,
        description = description,
        polygon = normPoly,
        minZ = minZ,
        maxZ = maxZ,
        groundZ = groundZ,
        enabled = enabled,
    })

    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to update zone.')
    end

    ZoneService.refreshCache()
    GtCam.Services.Permission.invalidateZone(zoneId)
    local updated = zoneCache[zoneId]
    TriggerEvent(GtCam.Constants.EVENTS.ZONE_UPDATED, updated)
    return GtCam.Utils.ok(updated)
end

--- Delete a zone and cascade-remove its floors, cameras, and access rules.
---@param zoneId integer
---@return GtCamResult
function ZoneService.delete(zoneId)
    local existing = zoneCache[zoneId]
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Zone not found.')
    end

    local floors = GtCam.Services.Floor.getByZone(zoneId)
    local cameras = GtCam.Services.Camera.getByZone(zoneId)

    local ok = GtCam.Repositories.Zone.delete(zoneId)
    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to delete zone.')
    end

    ZoneService.refreshCache()
    GtCam.Services.Floor.refreshCache()
    GtCam.Services.Camera.refreshCache()
    GtCam.Services.Permission.refreshCache()
    TriggerEvent(GtCam.Constants.EVENTS.ZONE_REMOVED, zoneId)

    return GtCam.Utils.ok({
        id = zoneId,
        removedFloors = #floors,
        removedCameras = #cameras,
    })
end

--- Find the first zone whose 3D bounds contain a world position.
---@param pos GtCamVector3
---@return GtCamZone?
function ZoneService.findContainingPoint(pos)
    for _, zone in pairs(zoneCache) do
        if GtCam.Geometry.pointInZone(pos, zone.polygon, zone.minZ, zone.maxZ) then
            return zone
        end
    end
    return nil
end
