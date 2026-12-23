-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Repositories = GtCam.Repositories or {}

local ZoneRepo = {}
GtCam.Repositories.Zone = ZoneRepo

--- Retrieve all zones ordered by name.
---@return GtCamZone[]
function ZoneRepo.findAll()
    local rows = MySQL.query.await(
        'SELECT * FROM gt_cam_zones ORDER BY name ASC, id ASC'
    ) or {}

    local zones = {}
    for i = 1, #rows do
        zones[i] = GtCam.Domain.Zone.fromRow(rows[i])
    end
    return zones
end

--- Retrieve a single zone by numeric ID.
---@param zoneId integer
---@return GtCamZone?
function ZoneRepo.findById(zoneId)
    local row = MySQL.single.await(
        'SELECT * FROM gt_cam_zones WHERE id = ? LIMIT 1',
        { zoneId }
    )
    if not row then return nil end
    return GtCam.Domain.Zone.fromRow(row)
end

--- Insert a new zone and return its numeric ID.
---@param data table
---@return integer?
function ZoneRepo.create(data)
    local insertId = MySQL.insert.await(
        [[
            INSERT INTO gt_cam_zones (zone_key, name, description, polygon_json, min_z, max_z, ground_z, enabled)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            data.zoneKey,
            data.name,
            data.description,
            json.encode(data.polygon),
            data.minZ,
            data.maxZ,
            data.groundZ,
            data.enabled and 1 or 0,
        }
    )
    return insertId and tonumber(insertId) or nil
end

--- Update an existing zone.
---@param zoneId integer
---@param data table
---@return boolean
function ZoneRepo.update(zoneId, data)
    local affected = MySQL.update.await(
        [[
            UPDATE gt_cam_zones
            SET name = ?, description = ?, polygon_json = ?, min_z = ?, max_z = ?, ground_z = ?, enabled = ?
            WHERE id = ?
        ]],
        {
            data.name,
            data.description,
            json.encode(data.polygon),
            data.minZ,
            data.maxZ,
            data.groundZ,
            data.enabled and 1 or 0,
            zoneId,
        }
    )
    return (affected or 0) > 0
end

--- Delete a zone and cascade to its floors, cameras, and access rules.
---@param zoneId integer
---@return boolean
function ZoneRepo.delete(zoneId)
    local affected = MySQL.update.await(
        'DELETE FROM gt_cam_zones WHERE id = ?',
        { zoneId }
    )
    return (affected or 0) > 0
end
