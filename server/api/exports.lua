-- GT CAM
-- Copyright (c) 2026 GT

--- Verify whether an invoking resource is trusted for privileged integration exports.
---@return boolean
local function isTrustedIntegration()
    local invoker = GetInvokingResource()
    if not invoker or invoker == GtCam.Constants.RESOURCE_NAME then
        return true
    end
    return Config.TrustedIntegrationResources[invoker] == true
end

exports('GetCamera', function(cameraId)
    local ok, id = GtCam.Validation.id(cameraId)
    if not ok then return nil end
    return GtCam.Services.Camera.getById(id)
end)

exports('GetCameras', function(filters)
    return GtCam.Services.Camera.getAll(type(filters) == 'table' and filters or nil)
end)

exports('GetZone', function(zoneId)
    local ok, id = GtCam.Validation.id(zoneId)
    if not ok then return nil end
    return GtCam.Services.Zone.getById(id)
end)

exports('GetZones', function()
    return GtCam.Services.Zone.getAll()
end)

exports('GetFloors', function(zoneId)
    local ok, id = GtCam.Validation.id(zoneId)
    if not ok then return {} end
    return GtCam.Services.Floor.getByZone(id)
end)

exports('GetCamerasByZone', function(zoneId)
    local ok, id = GtCam.Validation.id(zoneId)
    if not ok then return {} end
    return GtCam.Services.Camera.getByZone(id)
end)

exports('GetCamerasByFloor', function(floorId)
    local ok, id = GtCam.Validation.id(floorId)
    if not ok then return {} end
    return GtCam.Services.Camera.getByFloor(id)
end)

exports('GetCameraStatus', function(cameraId)
    local ok, id = GtCam.Validation.id(cameraId)
    if not ok then return nil end
    local cam = GtCam.Services.Camera.getById(id)
    return cam and cam.status or nil
end)

exports('IsCameraRegistered', function(cameraId)
    local ok, id = GtCam.Validation.id(cameraId)
    if not ok then return false end
    return GtCam.Services.Camera.getById(id) ~= nil
end)

exports('CanAccessZone', function(playerSource, zoneId)
    local ok, id = GtCam.Validation.id(zoneId)
    if not ok or type(playerSource) ~= 'number' then return false end
    return GtCam.Services.Permission.canAccessZone(playerSource, id)
end)

exports('CanAccessCamera', function(playerSource, cameraId)
    local ok, id = GtCam.Validation.id(cameraId)
    if not ok or type(playerSource) ~= 'number' then return false end
    return GtCam.Services.Permission.canAccessCamera(playerSource, id)
end)

exports('GetAvailableJobs', function()
    return GtCam.Services.Permission.getAvailableJobs()
end)

exports('GetAvailableJobGrades', function(jobId)
    return GtCam.Services.Permission.getAvailableJobGrades(jobId)
end)

exports('GetAvailableJobRoles', function(jobId)
    return GtCam.Services.Permission.getAvailableJobRoles(jobId)
end)

exports('GetAvailableJobPermissions', function(jobId)
    return GtCam.Services.Permission.getAvailableJobPermissions(jobId)
end)

exports('GetZoneAccessRules', function(zoneId)
    local ok, id = GtCam.Validation.id(zoneId)
    if not ok then return {} end
    return GtCam.Services.Permission.getRulesByZone(id)
end)

exports('RegisterPermissionProvider', function(providerId, config)
    return GtCam.Permissions.Registry.register(providerId, config, GetInvokingResource())
end)

exports('UnregisterPermissionProvider', function(providerId)
    return GtCam.Permissions.Registry.unregister(providerId, GetInvokingResource())
end)

exports('SetCameraStatus', function(cameraId, status)
    if not isTrustedIntegration() then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.UNTRUSTED_RESOURCE, 'Resource is not authorized to change camera status.')
    end
    local ok, id = GtCam.Validation.id(cameraId)
    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera ID.')
    end
    return GtCam.Services.Camera.setRuntimeStatus(id, status)
end)

exports('GetMedia', function(requesterSource, mediaId)
    -- Backwards-compatible when called as GetMedia(mediaId) internally
    if mediaId == nil then
        local ok, id = GtCam.Validation.id(requesterSource)
        if not ok then return nil end
        return GtCam.Repositories.Media.findById(id)
    end
    local ok, id = GtCam.Validation.id(mediaId)
    if not ok or type(requesterSource) ~= 'number' then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid parameters.')
    end
    local m = GtCam.Repositories.Media.findById(id)
    if not m then return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Media not found.') end
    if not GtCam.Services.Media.canAccessMedia(requesterSource, m) then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.FORBIDDEN, 'Access denied.')
    end
    return GtCam.Utils.ok(m)
end)

exports('GetJobMedia', function(requesterSource, jobName, filters)
    if type(requesterSource) ~= 'number' or type(jobName) ~= 'string' or jobName == '' then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Valid requester source and job name required.')
    end
    local isAdmin = GtCam.Security.Authorization.hasAdminCapability(requesterSource, 'media.manage')
    local jobs = GtCam.Framework.getPlayerJobs(requesterSource)
    if not isAdmin and jobs[jobName] == nil then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.FORBIDDEN, 'Player does not belong to the requested organization.')
    end
    local f = type(filters) == 'table' and GtCam.Utils.cloneTable(filters) or {}
    f.ownerJob = jobName
    return GtCam.Services.Media.listForPlayer(requesterSource, f)
end)

exports('GetMyMedia', function(requesterSource, filters)
    if type(requesterSource) ~= 'number' then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Valid requester source required.')
    end
    local identifier = GtCam.Framework.getIdentifier(requesterSource)
    if not identifier then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.UNAUTHORIZED, 'Unable to resolve player identity.')
    end
    local f = type(filters) == 'table' and GtCam.Utils.cloneTable(filters) or {}
    f.capturedBy = identifier
    return GtCam.Services.Media.listForPlayer(requesterSource, f)
end)

exports('GetPlayerMedia', function(requesterSource, playerIdentifier, filters)
    if type(requesterSource) ~= 'number' or type(playerIdentifier) ~= 'string' or playerIdentifier == '' then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid parameters.')
    end
    local selfId = GtCam.Framework.getIdentifier(requesterSource)
    if selfId ~= playerIdentifier and not GtCam.Security.Authorization.hasAdminCapability(requesterSource, 'media.manage') then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.FORBIDDEN, 'Insufficient permission to view another player\'s media.')
    end
    local f = type(filters) == 'table' and GtCam.Utils.cloneTable(filters) or {}
    f.capturedBy = playerIdentifier
    return GtCam.Services.Media.listForPlayer(requesterSource, f)
end)

exports('GetMediaContent', function(requesterSource, mediaId)
    local ok, id = GtCam.Validation.id(mediaId)
    if not ok or type(requesterSource) ~= 'number' then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid parameters.')
    end
    return GtCam.Services.Media.getContent(requesterSource, id)
end)

exports('GetMediaCount', function(requesterSource, filters)
    if type(requesterSource) ~= 'number' then return 0 end
    local res = GtCam.Services.Media.listForPlayer(requesterSource, filters)
    return (res.ok and type(res.data) == 'table') and #res.data or 0
end)

exports('GetMediaStatistics', function(requesterSource, filters)
    if type(requesterSource) ~= 'number' then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid requester source.')
    end
    local f = type(filters) == 'table' and GtCam.Utils.cloneTable(filters) or {}
    if not GtCam.Security.Authorization.hasAdminCapability(requesterSource, 'media.manage') then
        f.ownerJob = GtCam.Framework.getPrimaryJob(requesterSource) or '__none__'
    end
    return GtCam.Utils.ok(GtCam.Repositories.Media.getStatistics(f))
end)

exports('DeleteMedia', function(requesterSource, mediaId)
    local ok, id = GtCam.Validation.id(mediaId)
    if not ok or type(requesterSource) ~= 'number' then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid parameters.')
    end
    return GtCam.Services.Media.delete(requesterSource, id)
end)

exports('GetCameraMedia', function(cameraId, filters)
    local ok, id = GtCam.Validation.id(cameraId)
    if not ok then return {} end
    local f = type(filters) == 'table' and GtCam.Utils.cloneTable(filters) or {}
    f.cameraId = id
    return GtCam.Repositories.Media.findAll(f)
end)

exports('GetZoneMedia', function(zoneId, filters)
    local ok, id = GtCam.Validation.id(zoneId)
    if not ok then return {} end
    local f = type(filters) == 'table' and GtCam.Utils.cloneTable(filters) or {}
    f.zoneId = id
    return GtCam.Repositories.Media.findAll(f)
end)

exports('GetMediaStatus', function(mediaId)
    local ok, id = GtCam.Validation.id(mediaId)
    if not ok then return nil end
    local m = GtCam.Repositories.Media.findById(id)
    return m and m.captureStatus or nil
end)

exports('CanCaptureScreenshot', function(playerSource, cameraId)
    local ok, id = GtCam.Validation.id(cameraId)
    if not ok or type(playerSource) ~= 'number' then return false end
    return GtCam.Services.Media.canCaptureScreenshot(playerSource, id)
end)

exports('CanRecordCamera', function(playerSource, cameraId)
    local ok, id = GtCam.Validation.id(cameraId)
    if not ok or type(playerSource) ~= 'number' then return false end
    return GtCam.Services.Media.canRecordCamera(playerSource, id)
end)

exports('CanAccessMedia', function(playerSource, mediaId)
    local ok, id = GtCam.Validation.id(mediaId)
    if not ok or type(playerSource) ~= 'number' then return false end
    local m = GtCam.Repositories.Media.findById(id)
    return GtCam.Services.Media.canAccessMedia(playerSource, m)
end)
