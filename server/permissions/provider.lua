-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Permissions = GtCam.Permissions or {}

local Provider = {}
GtCam.Permissions.Provider = Provider

--- Validate a permission provider registration contract.
--- Supported optional callbacks:
---   getJobs() -> { { id, label }, ... }
---   getJobGrades(jobId) -> { { id, label }, ... }
---   getJobRoles(jobId) -> { { id, label }, ... }
---   getJobPermissions(jobId) -> { { id, label, category? }, ... }
---   getPlayerRoles(source, jobId) -> { roleId, ... }
---   hasPermission(source, jobId, permissionId) -> boolean
---@param providerId string
---@param config table
---@return boolean ok
---@return string? err
function Provider.validate(providerId, config)
    local okId, cleanId = GtCam.Validation.string(providerId, 1, 64)
    if not okId or not cleanId:match('^[a-zA-Z0-9_.-]+$') then
        return false, 'Provider identifier must be alphanumeric (allowing _, ., -).'
    end

    if type(config) ~= 'table' then
        return false, 'Provider configuration must be a table.'
    end

    local fnKeys = {
        'getJobs',
        'getJobGrades',
        'getJobRoles',
        'getJobPermissions',
        'getPlayerRoles',
        'hasPermission',
    }
    local hasAnyCapability = false
    for i = 1, #fnKeys do
        local key = fnKeys[i]
        local val = config[key]
        if val ~= nil then
            if type(val) ~= 'function' then
                return false, ('Provider callback "%s" must be a function.'):format(key)
            end
            hasAnyCapability = true
        end
    end

    if not hasAnyCapability then
        return false, 'Provider must implement at least one discovery or evaluation callback.'
    end

    return true, nil
end

--- Safely invoke a provider callback inside pcall.
---@param provider table
---@param method string
---@param ... any
---@return boolean ok
---@return any result
function Provider.call(provider, method, ...)
    if not provider or not provider.config or type(provider.config[method]) ~= 'function' then
        return false, nil
    end
    local ok, res = pcall(provider.config[method], ...)
    if not ok then
        GtCam.Utils.log('warn', 'Permission provider "%s" failed in %s: %s', provider.id, method, tostring(res))
        return false, nil
    end
    return true, res
end
