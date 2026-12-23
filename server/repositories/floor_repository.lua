-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Repositories = GtCam.Repositories or {}

local FloorRepo = {}
GtCam.Repositories.Floor = FloorRepo

--- Retrieve all floors ordered by zone and display order.
---@return GtCamFloor[]
function FloorRepo.findAll()
    local rows = MySQL.query.await(
        'SELECT * FROM gt_cam_floors ORDER BY zone_id ASC, display_order ASC, level ASC, id ASC'
    ) or {}

    local floors = {}
    for i = 1, #rows do
        floors[i] = GtCam.Domain.Floor.fromRow(rows[i])
    end
    return floors
end

--- Retrieve all floors belonging to a zone.
---@param zoneId integer
---@return GtCamFloor[]
function FloorRepo.findByZone(zoneId)
    local rows = MySQL.query.await(
        'SELECT * FROM gt_cam_floors WHERE zone_id = ? ORDER BY display_order ASC, level ASC, id ASC',
        { zoneId }
    ) or {}

    local floors = {}
    for i = 1, #rows do
        floors[i] = GtCam.Domain.Floor.fromRow(rows[i])
    end
    return floors
end

--- Retrieve a single floor by numeric ID.
---@param floorId integer
---@return GtCamFloor?
function FloorRepo.findById(floorId)
    local row = MySQL.single.await(
        'SELECT * FROM gt_cam_floors WHERE id = ? LIMIT 1',
        { floorId }
    )
    if not row then return nil end
    return GtCam.Domain.Floor.fromRow(row)
end

--- Insert a new floor record and return its numeric ID.
---@param data table
---@return integer?
function FloorRepo.create(data)
    local insertId = MySQL.insert.await(
        [[
            INSERT INTO gt_cam_floors
                (floor_key, zone_id, name, level, display_order, min_z, max_z, classification_source, manual_override)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            data.floorKey,
            data.zoneId,
            data.name,
            data.level,
            data.displayOrder,
            data.minZ,
            data.maxZ,
            data.classificationSource or GtCam.Constants.FLOOR_SOURCES.AUTO,
            data.manualOverride and 1 or 0,
        }
    )
    return insertId and tonumber(insertId) or nil
end

--- Update an existing floor record.
---@param floorId integer
---@param data table
---@return boolean
function FloorRepo.update(floorId, data)
    local affected = MySQL.update.await(
        [[
            UPDATE gt_cam_floors
            SET name = ?, level = ?, display_order = ?, min_z = ?, max_z = ?, classification_source = ?, manual_override = ?
            WHERE id = ?
        ]],
        {
            data.name,
            data.level,
            data.displayOrder,
            data.minZ,
            data.maxZ,
            data.classificationSource,
            data.manualOverride and 1 or 0,
            floorId,
        }
    )
    return (affected or 0) > 0
end

--- Delete a floor record by ID.
---@param floorId integer
---@return boolean
function FloorRepo.delete(floorId)
    local affected = MySQL.update.await(
        'DELETE FROM gt_cam_floors WHERE id = ?',
        { floorId }
    )
    return (affected or 0) > 0
end

--- Merge cameras from sourceFloorId into targetFloorId and delete sourceFloorId atomically.
---@param sourceFloorId integer
---@param targetFloorId integer
---@return boolean
function FloorRepo.merge(sourceFloorId, targetFloorId)
    local success = MySQL.transaction.await({
        {
            query = 'UPDATE gt_cam_cameras SET floor_id = ? WHERE floor_id = ?',
            values = { targetFloorId, sourceFloorId },
        },
        {
            query = 'DELETE FROM gt_cam_floors WHERE id = ?',
            values = { sourceFloorId },
        },
    })
    return success == true
end

--- Count cameras assigned to a floor.
---@param floorId integer
---@return integer
function FloorRepo.countCameras(floorId)
    local count = MySQL.scalar.await(
        'SELECT COUNT(*) FROM gt_cam_cameras WHERE floor_id = ?',
        { floorId }
    )
    return tonumber(count) or 0
end
