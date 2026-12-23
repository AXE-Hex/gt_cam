-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Validation = {}

local MAX_COORD = 15000.0
local MIN_Z_WORLD = -500.0
local MAX_Z_WORLD = 2500.0

--- Check whether a value is a finite number (not NaN or infinity).
---@param value any
---@return boolean
function GtCam.Validation.isFiniteNumber(value)
    return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge
end

--- Validate a bounded non-empty string.
---@param value any
---@param minLen integer
---@param maxLen integer
---@return boolean ok
---@return string cleaned
function GtCam.Validation.string(value, minLen, maxLen)
    if type(value) ~= 'string' then return false, '' end
    local cleaned = GtCam.Utils.trim(value)
    if #cleaned < minLen or #cleaned > maxLen then return false, cleaned end
    return true, cleaned
end

--- Validate an optional description string.
---@param value any
---@param maxLen integer
---@return boolean ok
---@return string? cleaned
function GtCam.Validation.optionalString(value, maxLen)
    if value == nil then return true, nil end
    if type(value) ~= 'string' then return false, nil end
    local cleaned = GtCam.Utils.trim(value)
    if cleaned == '' then return true, nil end
    if #cleaned > maxLen then return false, nil end
    return true, cleaned
end

--- Validate a positive integer database ID.
---@param value any
---@return boolean ok
---@return integer? id
function GtCam.Validation.id(value)
    local num = tonumber(value)
    if not GtCam.Validation.isFiniteNumber(num) then return false, nil end
    if num < 1 or math.floor(num) ~= num then return false, nil end
    return true, math.floor(num)
end

--- Validate a 3D world position.
---@param vec any
---@return boolean ok
---@return GtCamVector3? normalized
function GtCam.Validation.vec3(vec)
    if type(vec) ~= 'table' then return false, nil end
    local x, y, z = tonumber(vec.x), tonumber(vec.y), tonumber(vec.z)
    if not GtCam.Validation.isFiniteNumber(x)
        or not GtCam.Validation.isFiniteNumber(y)
        or not GtCam.Validation.isFiniteNumber(z) then
        return false, nil
    end
    if math.abs(x) > MAX_COORD or math.abs(y) > MAX_COORD or z < MIN_Z_WORLD or z > MAX_Z_WORLD then
        return false, nil
    end
    return true, { x = x, y = y, z = z }
end

--- Validate a camera rotation triplet.
---@param rot any
---@return boolean ok
---@return GtCamRotation? normalized
function GtCam.Validation.rotation(rot)
    if type(rot) ~= 'table' then return false, nil end
    local pitch = tonumber(rot.pitch ~= nil and rot.pitch or rot.x) or 0.0
    local roll = tonumber(rot.roll ~= nil and rot.roll or rot.y) or 0.0
    local yaw = tonumber(rot.yaw ~= nil and rot.yaw or rot.z) or 0.0
    if not GtCam.Validation.isFiniteNumber(pitch)
        or not GtCam.Validation.isFiniteNumber(roll)
        or not GtCam.Validation.isFiniteNumber(yaw) then
        return false, nil
    end
    return true, {
        pitch = GtCam.Utils.clamp(pitch, -89.0, 89.0),
        roll = GtCam.Utils.normalizeAngle(roll),
        yaw = GtCam.Utils.normalizeAngle(yaw),
    }
end

--- Validate a zone polygon and its vertical bounds.
---@param polygon any
---@param minZ any
---@param maxZ any
---@return boolean ok
---@return string? err
---@return GtCamVector2[]? normalizedPoly
function GtCam.Validation.zoneGeometry(polygon, minZ, maxZ)
    if type(polygon) ~= 'table' then
        return false, 'Polygon must be an array of points.'
    end

    local count = #polygon
    if count < Config.Zones.minPoints then
        return false, ('Polygon requires at least %d points.'):format(Config.Zones.minPoints)
    end
    if count > Config.Zones.maxPoints then
        return false, ('Polygon cannot exceed %d points.'):format(Config.Zones.maxPoints)
    end

    local normalized = {}
    for i = 1, count do
        local pt = polygon[i]
        if type(pt) ~= 'table' then
            return false, ('Invalid polygon point at index %d.'):format(i)
        end
        local x, y = tonumber(pt.x), tonumber(pt.y)
        if not GtCam.Validation.isFiniteNumber(x) or not GtCam.Validation.isFiniteNumber(y) then
            return false, ('Non-numeric polygon coordinate at index %d.'):format(i)
        end
        if math.abs(x) > MAX_COORD or math.abs(y) > MAX_COORD then
            return false, ('Polygon coordinate out of world bounds at index %d.'):format(i)
        end

        for j = 1, i - 1 do
            local dx = x - normalized[j].x
            local dy = y - normalized[j].y
            if math.sqrt(dx * dx + dy * dy) < Config.Zones.minPointDistance then
                return false, 'Polygon contains duplicate or overly close points.'
            end
        end

        normalized[i] = { x = x, y = y }
    end

    if math.abs(GtCam.Geometry.polygonArea(normalized)) < 1.0 then
        return false, 'Polygon area is too small.'
    end

    if GtCam.Geometry.hasSelfIntersection(normalized) then
        return false, 'Polygon edges must not intersect each other.'
    end

    local _, maxRadius = GtCam.Geometry.polygonBounds(normalized)
    if maxRadius > Config.Zones.maxZoneRadius then
        return false, ('Zone exceeds maximum allowed radius of %.0fm.'):format(Config.Zones.maxZoneRadius)
    end

    local zMin, zMax = tonumber(minZ), tonumber(maxZ)
    if not GtCam.Validation.isFiniteNumber(zMin) or not GtCam.Validation.isFiniteNumber(zMax) then
        return false, 'Vertical boundaries must be valid numbers.'
    end
    if zMin < MIN_Z_WORLD or zMax > MAX_Z_WORLD then
        return false, 'Vertical boundaries exceed world limits.'
    end

    local height = zMax - zMin
    if height < Config.Zones.minVerticalHeight then
        return false, ('Zone height must be at least %.1fm.'):format(Config.Zones.minVerticalHeight)
    end
    if height > Config.Zones.maxVerticalHeight then
        return false, ('Zone height cannot exceed %.1fm.'):format(Config.Zones.maxVerticalHeight)
    end

    return true, nil, normalized
end

--- Validate an access rule payload before persistence.
---@param input any
---@return boolean ok
---@return string? err
---@return table? normalized
function GtCam.Validation.accessRule(input)
    if type(input) ~= 'table' then
        return false, 'Access rule must be a table.'
    end

    local jobOk, jobId = GtCam.Validation.string(input.jobId, 1, 64)
    if not jobOk then
        return false, 'A valid job identifier is required.'
    end

    local ruleType = tostring(input.ruleType or ''):lower()
    local validTypes = GtCam.Constants.ACCESS_RULE_TYPES
    if ruleType ~= validTypes.JOB
        and ruleType ~= validTypes.GRADE
        and ruleType ~= validTypes.ROLE
        and ruleType ~= validTypes.PERMISSION then
        return false, 'Invalid access rule type.'
    end

    local matchMode = tostring(input.matchMode or 'any'):lower()
    if matchMode ~= 'any' and matchMode ~= 'all' then
        return false, 'Match mode must be "any" or "all".'
    end

    local providerOk, providerId = GtCam.Validation.optionalString(input.providerId, 64)
    if not providerOk then
        return false, 'Invalid provider identifier.'
    end

    local grades = {}
    if type(input.grades) == 'table' then
        local seen = {}
        for _, g in ipairs(input.grades) do
            local num = tonumber(g)
            if not GtCam.Validation.isFiniteNumber(num) or num < 0 or math.floor(num) ~= num then
                return false, 'Grade identifiers must be non-negative integers.'
            end
            local intGrade = math.floor(num)
            if not seen[intGrade] then
                seen[intGrade] = true
                grades[#grades + 1] = intGrade
            end
        end
    end

    local roles = {}
    if type(input.roles) == 'table' then
        local seen = {}
        for _, r in ipairs(input.roles) do
            local ok, cleaned = GtCam.Validation.string(r, 1, 128)
            if not ok then return false, 'Invalid role identifier.' end
            if not seen[cleaned] then
                seen[cleaned] = true
                roles[#roles + 1] = cleaned
            end
        end
    end

    local permissions = {}
    if type(input.permissions) == 'table' then
        local seen = {}
        for _, p in ipairs(input.permissions) do
            local ok, cleaned = GtCam.Validation.string(p, 1, 128)
            if not ok then return false, 'Invalid permission identifier.' end
            if not seen[cleaned] then
                seen[cleaned] = true
                permissions[#permissions + 1] = cleaned
            end
        end
    end

    if ruleType == validTypes.GRADE and #grades == 0 then
        return false, 'Grade rules require at least one selected grade.'
    end
    if ruleType == validTypes.ROLE and #roles == 0 then
        return false, 'Role rules require at least one selected role.'
    end
    if ruleType == validTypes.PERMISSION and #permissions == 0 then
        return false, 'Permission rules require at least one selected permission.'
    end

    return true, nil, {
        jobId = jobId,
        ruleType = ruleType,
        providerId = providerId,
        matchMode = matchMode,
        enabled = input.enabled ~= false,
        grades = grades,
        roles = roles,
        permissions = permissions,
    }
end

--- Validate camera calibration overrides (lens offset, rotation offset, FOV, zoom, limits).
---@param input table
---@param modelDef GtCamModelDefinition
---@return table normalized
function GtCam.Validation.cameraCalibration(input, modelDef)
    local lens = input.lensOffset
    local lensOk, normLens = GtCam.Validation.vec3(lens)
    if not lensOk then
        normLens = GtCam.Utils.cloneTable(modelDef.lensOffset)
    else
        normLens.x = GtCam.Utils.clamp(normLens.x, -3.0, 3.0)
        normLens.y = GtCam.Utils.clamp(normLens.y, -3.0, 3.0)
        normLens.z = GtCam.Utils.clamp(normLens.z, -3.0, 3.0)
    end

    local rotOk, normRotOffset = GtCam.Validation.rotation(input.rotationOffset)
    if not rotOk then
        normRotOffset = GtCam.Utils.cloneTable(modelDef.rotationOffset)
    end

    local hLimit = tonumber(input.horizontalLimit) or modelDef.horizontalLimit
    -- Support explicit 90-degree (45 each side) or 180-degree (90 each side) camera ranges
    if hLimit >= 67.5 then
        hLimit = 90.0
    else
        hLimit = 45.0
    end

    local vMin = tonumber(input.verticalMin) or modelDef.verticalMin
    local vMax = tonumber(input.verticalMax) or modelDef.verticalMax
    vMin = GtCam.Utils.clamp(vMin, -85.0, 0.0)
    vMax = GtCam.Utils.clamp(vMax, 0.0, 85.0)
    if vMin >= vMax then
        vMin, vMax = modelDef.verticalMin, modelDef.verticalMax
    end

    local defaultFov = tonumber(input.defaultFov) or modelDef.defaultFov
    defaultFov = GtCam.Utils.clamp(defaultFov, 35.0, 90.0)

    local minZoom = tonumber(input.minZoom) or modelDef.minZoom or Config.Viewing.minZoom
    local maxZoom = tonumber(input.maxZoom) or modelDef.maxZoom or Config.Viewing.maxZoom
    minZoom = GtCam.Utils.clamp(minZoom, 1.0, 2.0)
    maxZoom = GtCam.Utils.clamp(maxZoom, minZoom, Config.Viewing.maxZoom)

    local lensClearance = tonumber(input.lensClearance) or modelDef.lensClearance or 0.14
    lensClearance = GtCam.Utils.clamp(lensClearance, 0.05, 0.35)

    return {
        lensOffset = normLens,
        lensClearance = lensClearance,
        rotationOffset = normRotOffset,
        horizontalLimit = hLimit,
        verticalMin = vMin,
        verticalMax = vMax,
        defaultFov = defaultFov,
        minZoom = minZoom,
        maxZoom = maxZoom,
    }
end
