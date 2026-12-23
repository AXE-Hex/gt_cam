-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Domain = GtCam.Domain or {}

local Zone = {}
GtCam.Domain.Zone = Zone

--- Map a database row to a normalized Zone domain entity.
---@param row table
---@return GtCamZone
function Zone.fromRow(row)
    local polygon = GtCam.Utils.safeJsonDecode(row.polygon_json, {})
    return {
        id = tonumber(row.id) or 0,
        zoneKey = row.zone_key,
        name = row.name,
        description = row.description,
        polygon = polygon,
        minZ = tonumber(row.min_z) or 0.0,
        maxZ = tonumber(row.max_z) or 0.0,
        groundZ = tonumber(row.ground_z) or 0.0,
        enabled = row.enabled == 1 or row.enabled == true,
        createdAt = row.created_at and tostring(row.created_at) or nil,
        updatedAt = row.updated_at and tostring(row.updated_at) or nil,
    }
end
