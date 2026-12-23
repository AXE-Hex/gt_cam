-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Domain = GtCam.Domain or {}

local Floor = {}
GtCam.Domain.Floor = Floor

--- Map a database row to a normalized Floor domain entity.
---@param row table
---@return GtCamFloor
function Floor.fromRow(row)
    return {
        id = tonumber(row.id) or 0,
        floorKey = row.floor_key,
        zoneId = tonumber(row.zone_id) or 0,
        name = row.name,
        level = tonumber(row.level) or 0,
        displayOrder = tonumber(row.display_order) or 0,
        minZ = tonumber(row.min_z) or 0.0,
        maxZ = tonumber(row.max_z) or 0.0,
        classificationSource = row.classification_source or GtCam.Constants.FLOOR_SOURCES.AUTO,
        manualOverride = row.manual_override == 1 or row.manual_override == true,
        createdAt = row.created_at and tostring(row.created_at) or nil,
        updatedAt = row.updated_at and tostring(row.updated_at) or nil,
    }
end

--- Build a predictable display name for an automatically classified floor level.
---@param level integer
---@return string
function Floor.defaultNameForLevel(level)
    if level == 0 then
        return Config.Floors.groundFloorName
    elseif level > 0 then
        return (Config.Floors.upperFloorFormat):format(level)
    else
        return (Config.Floors.basementFloorFormat):format(math.abs(level))
    end
end
