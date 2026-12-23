-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Utils = {}

local LOG_LEVELS = {
    error = 1,
    warn = 2,
    info = 3,
    debug = 4,
}

--- Return configured log threshold.
---@return integer
local function getLogThreshold()
    return LOG_LEVELS[Config.LogLevel] or LOG_LEVELS.info
end

--- Log a structured message respecting Config.LogLevel.
---@param level 'error'|'warn'|'info'|'debug'
---@param message string
---@param ... any
function GtCam.Utils.log(level, message, ...)
    local numeric = LOG_LEVELS[level] or LOG_LEVELS.info
    if numeric > getLogThreshold() then return end

    local formatted = select('#', ...) > 0 and string.format(message, ...) or message
    print(('[gt_cam][%s] %s'):format(level:upper(), formatted))
end

--- Create a standardized success result.
---@param data any
---@return GtCamResult
function GtCam.Utils.ok(data)
    return {
        ok = true,
        code = GtCam.Constants.ERRORS.OK,
        data = data,
    }
end

--- Create a standardized failure result.
---@param code string
---@param message string?
---@param data any?
---@return GtCamResult
function GtCam.Utils.fail(code, message, data)
    return {
        ok = false,
        code = code or GtCam.Constants.ERRORS.INTERNAL_ERROR,
        message = message or code,
        data = data,
    }
end

--- Trim leading and trailing whitespace from a string.
---@param value string?
---@return string
function GtCam.Utils.trim(value)
    if type(value) ~= 'string' then return '' end
    return (value:gsub('^%s+', ''):gsub('%s+$', ''))
end

--- Generate a slug-like key safe for persistent identifiers.
---@param prefix string
---@param seed string?
---@return string
function GtCam.Utils.generateKey(prefix, seed)
    local sanitized = GtCam.Utils.trim(seed):lower():gsub('[^a-z0-9]+', '_'):gsub('^_+', ''):gsub('_+$', '')
    if #sanitized > 24 then
        sanitized = sanitized:sub(1, 24)
    end
    local rand = math.random(100000, 999999)
    local stamp = GetGameTimer and GetGameTimer() or os.time()
    if sanitized ~= '' then
        return ('%s_%s_%x_%d'):format(prefix, sanitized, stamp, rand)
    end
    return ('%s_%x_%d'):format(prefix, stamp, rand)
end

--- Round a number to the given decimal places.
---@param value number
---@param decimals integer?
---@return number
function GtCam.Utils.round(value, decimals)
    local mult = 10 ^ (decimals or 2)
    return math.floor(value * mult + 0.5) / mult
end

--- Shallow-clone an array or map table.
---@param source table?
---@return table
function GtCam.Utils.cloneTable(source)
    if type(source) ~= 'table' then return {} end
    local copy = {}
    for k, v in pairs(source) do
        copy[k] = v
    end
    return copy
end

--- Deep-clone simple JSON-safe tables.
---@param value any
---@return any
function GtCam.Utils.deepCopy(value)
    if type(value) ~= 'table' then return value end
    local copy = {}
    for k, v in pairs(value) do
        copy[k] = GtCam.Utils.deepCopy(v)
    end
    return copy
end

--- Safely decode a JSON string, returning fallback on failure.
---@param raw any
---@param fallback any
---@return any
function GtCam.Utils.safeJsonDecode(raw, fallback)
    if type(raw) == 'table' then return raw end
    if type(raw) ~= 'string' or raw == '' then return fallback end
    local ok, decoded = pcall(json.decode, raw)
    if not ok or decoded == nil then return fallback end
    return decoded
end

--- Look up a camera model definition by model name or numeric hash.
---@param modelOrHash string|integer
---@return GtCamModelDefinition?
function GtCam.Utils.getCameraModel(modelOrHash)
    if type(modelOrHash) == 'number' then
        return Config.CameraModelHashes[modelOrHash]
    end
    if type(modelOrHash) == 'string' then
        return Config.CameraModels[modelOrHash:lower()]
    end
    return nil
end

--- Convert optical-equivalent zoom factor (1x..maxZoom) to vertical FOV degrees.
--- Uses tangent-based focal-length scaling: tan(fov/2) = tan(baseFov/2) / zoom.
---@param baseFov number
---@param zoom number
---@return number
function GtCam.Utils.zoomToFov(baseFov, zoom)
    local safeZoom = math.max(zoom or 1.0, 0.1)
    local halfBaseRad = math.rad(baseFov) * 0.5
    local targetRad = math.atan(math.tan(halfBaseRad) / safeZoom)
    return math.deg(targetRad * 2.0)
end

--- Convert vertical FOV degrees back to optical-equivalent zoom factor.
---@param baseFov number
---@param fov number
---@return number
function GtCam.Utils.fovToZoom(baseFov, fov)
    local halfBaseRad = math.rad(baseFov) * 0.5
    local halfTargetRad = math.rad(math.max(fov or baseFov, 1.0)) * 0.5
    return math.tan(halfBaseRad) / math.tan(halfTargetRad)
end

--- Clamp a numeric value within [minVal, maxVal].
---@param value number
---@param minVal number
---@param maxVal number
---@return number
function GtCam.Utils.clamp(value, minVal, maxVal)
    if value < minVal then return minVal end
    if value > maxVal then return maxVal end
    return value
end

--- Normalize an angle in degrees into (-180, 180].
---@param angle number
---@return number
function GtCam.Utils.normalizeAngle(angle)
    local a = (angle + 180.0) % 360.0
    if a < 0.0 then a = a + 360.0 end
    return a - 180.0
end

--- Compute absolute shortest angular difference in degrees between two headings.
---@param a number
---@param b number
---@return number
function GtCam.Utils.angleDiff(a, b)
    return math.abs(GtCam.Utils.normalizeAngle(a - b))
end
