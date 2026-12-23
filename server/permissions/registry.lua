-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Permissions = GtCam.Permissions or {}

local Registry = {}
GtCam.Permissions.Registry = Registry

---@type table<string, { id: string, label: string, resource: string, config: table }>
local providers = {}

--- Register an external permission provider from an explicitly trusted resource.
---@param providerId string
---@param config table
---@param invokingResource string?
---@return GtCamResult
function Registry.register(providerId, config, invokingResource)
    local sourceRes = invokingResource or GetInvokingResource() or GtCam.Constants.RESOURCE_NAME
    if sourceRes ~= GtCam.Constants.RESOURCE_NAME and not Config.TrustedPermissionProviders[sourceRes] then
        GtCam.Utils.log('warn', 'Rejected permission provider "%s" from untrusted resource "%s".', tostring(providerId), sourceRes)
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.UNTRUSTED_RESOURCE, 'Resource is not authorized to register permission providers.')
    end

    local valid, err = GtCam.Permissions.Provider.validate(providerId, config)
    if not valid then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, err)
    end

    local label = type(config.label) == 'string' and config.label or providerId
    providers[providerId] = {
        id = providerId,
        label = label,
        resource = sourceRes,
        config = config,
    }

    GtCam.Utils.log('info', 'Registered permission provider "%s" from resource "%s".', providerId, sourceRes)
    if GtCam.Services and GtCam.Services.Permission then
        GtCam.Services.Permission.invalidateAll()
    end
    return GtCam.Utils.ok({ id = providerId, label = label })
end

--- Unregister a permission provider (only the owning resource or gt_cam itself may remove it).
---@param providerId string
---@param invokingResource string?
---@return GtCamResult
function Registry.unregister(providerId, invokingResource)
    local existing = providers[providerId]
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Permission provider not found.')
    end

    local sourceRes = invokingResource or GetInvokingResource() or GtCam.Constants.RESOURCE_NAME
    if sourceRes ~= GtCam.Constants.RESOURCE_NAME and existing.resource ~= sourceRes then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.UNTRUSTED_RESOURCE, 'Cannot unregister a provider owned by another resource.')
    end

    providers[providerId] = nil
    GtCam.Utils.log('info', 'Unregistered permission provider "%s".', providerId)
    if GtCam.Services and GtCam.Services.Permission then
        GtCam.Services.Permission.invalidateAll()
    end
    return GtCam.Utils.ok({ id = providerId })
end

--- Return a single registered provider by ID.
---@param providerId string?
---@return table?
function Registry.get(providerId)
    if not providerId then return nil end
    return providers[providerId]
end

--- List summary metadata for all registered providers.
---@return table[]
function Registry.list()
    local list = {}
    for _, p in pairs(providers) do
        list[#list + 1] = {
            id = p.id,
            label = p.label,
            resource = p.resource,
            hasRoles = type(p.config.getJobRoles) == 'function',
            hasPermissions = type(p.config.getJobPermissions) == 'function',
        }
    end
    table.sort(list, function(a, b)
        return a.label:lower() < b.label:lower()
    end)
    return list
end

--- Return all provider tables (internal use).
---@return table<string, table>
function Registry.getAll()
    return providers
end

--- Automatically clean up providers when their owning resource stops.
AddEventHandler('onResourceStop', function(resourceName)
    local removed = false
    for id, p in pairs(providers) do
        if p.resource == resourceName then
            providers[id] = nil
            removed = true
            GtCam.Utils.log('info', 'Removed permission provider "%s" because "%s" stopped.', id, resourceName)
        end
    end
    if removed and GtCam.Services and GtCam.Services.Permission then
        GtCam.Services.Permission.invalidateAll()
    end
end)
