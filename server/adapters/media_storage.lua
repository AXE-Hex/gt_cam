-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Adapters = GtCam.Adapters or {}

local Storage = {}
GtCam.Adapters.MediaStorage = Storage

--- Return sanitized absolute base folder inside the gt_cam resource.
---@return string
local function getBaseDir()
    local resourcePath = GetResourcePath(GtCam.Constants.RESOURCE_NAME)
    local folder = (Config.Media and Config.Media.storage and Config.Media.storage.folder) or 'media_data'
    folder = folder:gsub('[^a-zA-Z0-9_-]', '')
    return ('%s/%s'):format(resourcePath, folder)
end

--- Ensure a filename is strictly safe (no path traversal).
---@param filename string
---@return boolean
local function isSafeFilename(filename)
    return type(filename) == 'string'
        and filename ~= ''
        and not filename:find('%.%.')
        and not filename:find('[/\\]')
        and filename:match('^[a-zA-Z0-9_.-]+$') ~= nil
end

--- Resolve the full server filesystem path for a validated reference.
---@param reference string
---@return string?
function Storage.resolvePath(reference)
    if not isSafeFilename(reference) then return nil end
    return ('%s/%s'):format(getBaseDir(), reference)
end

--- Save raw binary or base64-decoded screenshot data to local resource storage.
---@param filename string
---@param rawData string
---@return boolean ok
---@return integer bytes
function Storage.saveFile(filename, rawData)
    if not isSafeFilename(filename) or type(rawData) ~= 'string' then
        return false, 0
    end
    local fullPath = ('%s/%s'):format(getBaseDir(), filename)
    local saved = SaveResourceFile(GtCam.Constants.RESOURCE_NAME, ('%s/%s'):format(
        (Config.Media and Config.Media.storage and Config.Media.storage.folder) or 'media_data',
        filename
    ), rawData, #rawData)
    if saved then
        return true, #rawData
    end
    -- Fallback using standard Lua io if directory already exists
    local fh = io.open(fullPath, 'wb')
    if not fh then return false, 0 end
    fh:write(rawData)
    fh:close()
    return true, #rawData
end

--- Copy a finalized file produced by screencapture (e.g. tmp/*.webm) into managed storage.
---@param sourcePath string
---@param targetFilename string
---@return boolean ok
---@return integer bytes
function Storage.importFile(sourcePath, targetFilename)
    if type(sourcePath) ~= 'string' or sourcePath == '' or not isSafeFilename(targetFilename) then
        return false, 0
    end
    local src = io.open(sourcePath, 'rb')
    if not src then return false, 0 end
    local data = src:read('*a')
    src:close()
    if not data or #data == 0 then return false, 0 end

    local ok, bytes = Storage.saveFile(targetFilename, data)
    if ok then
        pcall(os.remove, sourcePath)
    end
    return ok, bytes
end

--- Read a stored file's raw bytes (authorized server-side retrieval only).
---@param reference string
---@return string?
function Storage.readFile(reference)
    local fullPath = Storage.resolvePath(reference)
    if not fullPath then return nil end
    local fh = io.open(fullPath, 'rb')
    if not fh then return nil end
    local data = fh:read('*a')
    fh:close()
    return data
end

--- Delete a stored media file cleanly.
---@param reference string
---@return boolean
function Storage.deleteFile(reference)
    local fullPath = Storage.resolvePath(reference)
    if not fullPath then return false end
    local ok = os.remove(fullPath)
    return ok == true
end
