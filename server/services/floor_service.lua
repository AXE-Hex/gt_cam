-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Services = GtCam.Services or {}

local FloorService = {}
GtCam.Services.Floor = FloorService

---@type table<integer, GtCamFloor>
local floorCache = {}
---@type table<integer, integer[]>
local zoneFloorIds = {}

--- Rebuild the in-memory floor cache from the database.
function FloorService.refreshCache()
    local rows = GtCam.Repositories.Floor.findAll()
    floorCache = {}
    zoneFloorIds = {}
    for i = 1, #rows do
        local f = rows[i]
        floorCache[f.id] = f
        if not zoneFloorIds[f.zoneId] then
            zoneFloorIds[f.zoneId] = {}
        end
        zoneFloorIds[f.zoneId][#zoneFloorIds[f.zoneId] + 1] = f.id
    end
end

--- Return all cached floors belonging to a zone ordered by displayOrder.
---@param zoneId integer
---@return GtCamFloor[]
function FloorService.getByZone(zoneId)
    local ids = zoneFloorIds[zoneId] or {}
    local list = {}
    for i = 1, #ids do
        local f = floorCache[ids[i]]
        if f then list[#list + 1] = f end
    end
    table.sort(list, function(a, b)
        if a.displayOrder ~= b.displayOrder then
            return a.displayOrder < b.displayOrder
        end
        if a.level ~= b.level then
            return a.level < b.level
        end
        return a.id < b.id
    end)
    return list
end

--- Return a single cached floor by ID.
---@param floorId integer
---@return GtCamFloor?
function FloorService.getById(floorId)
    return floorCache[floorId]
end

--- Compute a floor level relative to a zone's ground-floor reference elevation.
---@param z number
---@param groundZ number
---@return integer level
---@return boolean needsReview
local function estimateFloorLevel(z, groundZ)
    local floorHeight = Config.Floors.defaultFloorHeight or 4.0
    local delta = z - groundZ
    local rawLevel = delta / floorHeight
    local rounded = math.floor(rawLevel + 0.5)
    local residual = math.abs(delta - (rounded * floorHeight))
    local needsReview = residual > (Config.Floors.reviewThreshold or 1.65)
    return rounded, needsReview
end

--- Find an existing floor matching a Z elevation, or create one automatically.
--- Preserves manual floors and manual overrides during discovery rescans.
---@param zone GtCamZone
---@param z number
---@return GtCamFloor? floor
---@return boolean needsReview
function FloorService.resolveOrCreateForElevation(zone, z)
    local existing = FloorService.getByZone(zone.id)
    local margin = Config.Floors.existingFloorMargin or 0.75

    local bestFloor = nil
    local bestDist = math.huge
    for i = 1, #existing do
        local f = existing[i]
        if z >= (f.minZ - margin) and z <= (f.maxZ + margin) then
            local center = (f.minZ + f.maxZ) * 0.5
            local dist = math.abs(z - center)
            if dist < bestDist then
                bestDist = dist
                bestFloor = f
            end
        end
    end

    if bestFloor then
        local center = (bestFloor.minZ + bestFloor.maxZ) * 0.5
        local halfSpan = math.max((bestFloor.maxZ - bestFloor.minZ) * 0.5, 0.5)
        local needsReview = (not bestFloor.manualOverride)
            and (math.abs(z - center) > (halfSpan + margin * 0.5))
        return bestFloor, needsReview
    end

    local level, needsReview = estimateFloorLevel(z, zone.groundZ)
    local floorHeight = Config.Floors.defaultFloorHeight or 4.0
    local centerZ = zone.groundZ + (level * floorHeight)
    local minZ = centerZ - (floorHeight * 0.5)
    local maxZ = centerZ + (floorHeight * 0.5)

    -- Check if a floor with this exact level already exists in the zone
    for i = 1, #existing do
        if existing[i].level == level then
            return existing[i], needsReview
        end
    end

    local name = needsReview
        and ('%s (%d)'):format(Config.Floors.reviewFloorName, level)
        or GtCam.Domain.Floor.defaultNameForLevel(level)

    local floorKey = GtCam.Utils.generateKey('flr', ('z%d_l%d'):format(zone.id, level))
    local floorId = GtCam.Repositories.Floor.create({
        floorKey = floorKey,
        zoneId = zone.id,
        name = name,
        level = level,
        displayOrder = level * 10,
        minZ = GtCam.Utils.round(minZ, 2),
        maxZ = GtCam.Utils.round(maxZ, 2),
        classificationSource = needsReview
            and GtCam.Constants.FLOOR_SOURCES.REVIEW
            or GtCam.Constants.FLOOR_SOURCES.AUTO,
        manualOverride = false,
    })

    if not floorId then return nil, needsReview end

    FloorService.refreshCache()
    local created = floorCache[floorId]
    TriggerEvent(GtCam.Constants.EVENTS.FLOOR_UPDATED, zone.id, created)
    return created, needsReview
end

--- Create a manual floor inside a zone.
---@param zoneId integer
---@param payload table
---@return GtCamResult
function FloorService.createManual(zoneId, payload)
    local zone = GtCam.Services.Zone.getById(zoneId)
    if not zone then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Zone not found.')
    end

    local nameOk, name = GtCam.Validation.string(payload.name, 1, 96)
    if not nameOk then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Floor name must be between 1 and 96 characters.')
    end

    local level = math.floor(tonumber(payload.level) or 0)
    local displayOrder = math.floor(tonumber(payload.displayOrder) or (level * 10))
    local minZ = tonumber(payload.minZ) or (zone.groundZ + level * Config.Floors.defaultFloorHeight - 2.0)
    local maxZ = tonumber(payload.maxZ) or (minZ + Config.Floors.defaultFloorHeight)
    if maxZ <= minZ then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Floor maxZ must be greater than minZ.')
    end

    local floorKey = GtCam.Utils.generateKey('flr', name)
    local floorId = GtCam.Repositories.Floor.create({
        floorKey = floorKey,
        zoneId = zoneId,
        name = name,
        level = level,
        displayOrder = displayOrder,
        minZ = minZ,
        maxZ = maxZ,
        classificationSource = GtCam.Constants.FLOOR_SOURCES.MANUAL,
        manualOverride = true,
    })

    if not floorId then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to create floor.')
    end

    FloorService.refreshCache()
    local floor = floorCache[floorId]
    TriggerEvent(GtCam.Constants.EVENTS.FLOOR_UPDATED, zoneId, floor)
    return GtCam.Utils.ok(floor)
end

--- Update an existing floor's metadata or elevation bounds.
---@param floorId integer
---@param payload table
---@return GtCamResult
function FloorService.update(floorId, payload)
    local existing = floorCache[floorId]
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Floor not found.')
    end

    local name = existing.name
    if payload.name ~= nil then
        local ok, cleaned = GtCam.Validation.string(payload.name, 1, 96)
        if not ok then
            return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid floor name.')
        end
        name = cleaned
    end

    local level = payload.level ~= nil and math.floor(tonumber(payload.level) or existing.level) or existing.level
    local displayOrder = payload.displayOrder ~= nil
        and math.floor(tonumber(payload.displayOrder) or existing.displayOrder)
        or existing.displayOrder
    local minZ = payload.minZ ~= nil and (tonumber(payload.minZ) or existing.minZ) or existing.minZ
    local maxZ = payload.maxZ ~= nil and (tonumber(payload.maxZ) or existing.maxZ) or existing.maxZ
    if maxZ <= minZ then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Floor maxZ must be greater than minZ.')
    end

    local ok = GtCam.Repositories.Floor.update(floorId, {
        name = name,
        level = level,
        displayOrder = displayOrder,
        minZ = minZ,
        maxZ = maxZ,
        classificationSource = GtCam.Constants.FLOOR_SOURCES.MANUAL,
        manualOverride = true,
    })

    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to update floor.')
    end

    FloorService.refreshCache()
    local updated = floorCache[floorId]
    TriggerEvent(GtCam.Constants.EVENTS.FLOOR_UPDATED, updated.zoneId, updated)
    return GtCam.Utils.ok(updated)
end

--- Delete an empty floor.
---@param floorId integer
---@return GtCamResult
function FloorService.delete(floorId)
    local existing = floorCache[floorId]
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Floor not found.')
    end

    local camCount = GtCam.Repositories.Floor.countCameras(floorId)
    if camCount > 0 then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.CONFLICT, ('Cannot delete floor containing %d cameras. Move or merge them first.'):format(camCount))
    end

    local ok = GtCam.Repositories.Floor.delete(floorId)
    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to delete floor.')
    end

    local zoneId = existing.zoneId
    FloorService.refreshCache()
    TriggerEvent(GtCam.Constants.EVENTS.FLOOR_UPDATED, zoneId, nil)
    return GtCam.Utils.ok({ id = floorId })
end

--- Merge a source floor into a target floor within the same zone.
---@param sourceFloorId integer
---@param targetFloorId integer
---@return GtCamResult
function FloorService.merge(sourceFloorId, targetFloorId)
    if sourceFloorId == targetFloorId then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Source and target floors must be different.')
    end

    local src = floorCache[sourceFloorId]
    local dst = floorCache[targetFloorId]
    if not src or not dst then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Source or target floor not found.')
    end
    if src.zoneId ~= dst.zoneId then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.CONFLICT, 'Cannot merge floors from different zones.')
    end

    local ok = GtCam.Repositories.Floor.merge(sourceFloorId, targetFloorId)
    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to merge floors.')
    end

    FloorService.refreshCache()
    GtCam.Services.Camera.refreshCache()
    TriggerEvent(GtCam.Constants.EVENTS.FLOOR_UPDATED, dst.zoneId, dst)
    return GtCam.Utils.ok({ targetFloorId = targetFloorId, removedFloorId = sourceFloorId })
end
