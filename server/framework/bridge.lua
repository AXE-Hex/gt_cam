-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Framework = {}

local activeAdapter = nil
local jobsCache = {
    expiresAt = 0,
    data = nil,
}

--- Detect and bind the active framework adapter respecting Config.Framework and priority.
---@return boolean
function GtCam.Framework.detect()
    local selection = tostring(Config.Framework or 'auto'):lower()

    if selection == 'qbox' then
        local adapter = GtCam.Frameworks.qbox
        if adapter and adapter.isAvailable() then
            activeAdapter = adapter
            GtCam.Utils.log('info', 'Framework bridge bound to Qbox (explicit).')
            return true
        end
        activeAdapter = nil
        GtCam.Utils.log('error', 'Explicit framework "qbox" (qbx_core) is not started.')
        return false
    end

    if selection == 'qbcore' then
        local adapter = GtCam.Frameworks.qbcore
        if adapter and adapter.isAvailable() then
            activeAdapter = adapter
            GtCam.Utils.log('info', 'Framework bridge bound to QBCore (explicit).')
            return true
        end
        activeAdapter = nil
        GtCam.Utils.log('error', 'Explicit framework "qbcore" (qb-core) is not started.')
        return false
    end

    local priority = Config.FrameworkPriority or { 'qbox', 'qbcore' }
    for i = 1, #priority do
        local name = priority[i]
        local adapter = GtCam.Frameworks[name]
        if adapter and adapter.isAvailable() then
            activeAdapter = adapter
            GtCam.Utils.log('info', 'Framework bridge auto-detected: %s.', name)
            return true
        end
    end

    activeAdapter = nil
    GtCam.Utils.log('error', 'No compatible framework detected (expected qbx_core or qb-core).')
    return false
end

--- Return the active adapter identifier or 'none'.
---@return string
function GtCam.Framework.getName()
    return activeAdapter and activeAdapter.id or 'none'
end

--- Check whether a compatible framework is currently bound and started.
---@return boolean
function GtCam.Framework.isReady()
    return activeAdapter ~= nil and activeAdapter.isAvailable()
end

--- Invalidate cached dynamic job definitions.
function GtCam.Framework.invalidateJobsCache()
    jobsCache.expiresAt = 0
    jobsCache.data = nil
end

--- Resolve a player's stable identifier.
---@param source integer
---@return string?
function GtCam.Framework.getIdentifier(source)
    if not GtCam.Framework.isReady() then return nil end
    return activeAdapter.getIdentifier(source)
end

--- Resolve a player's active primary job identifier.
---@param source integer
---@return string?
function GtCam.Framework.getPrimaryJob(source)
    if not GtCam.Framework.isReady() then return nil end
    return activeAdapter.getPrimaryJob(source)
end

--- Return map of jobId -> grade level for a player.
---@param source integer
---@return table<string, integer>
function GtCam.Framework.getPlayerJobs(source)
    if not GtCam.Framework.isReady() then return {} end
    return activeAdapter.getPlayerJobs(source)
end

--- Discover all jobs dynamically (cached for Config.Cache.jobsTtlMs).
---@return table[]
function GtCam.Framework.getJobs()
    if not GtCam.Framework.isReady() then return {} end
    local now = GetGameTimer()
    if jobsCache.data and now < jobsCache.expiresAt then
        return jobsCache.data
    end

    local jobs = activeAdapter.getJobs()
    jobsCache.data = jobs
    jobsCache.expiresAt = now + (Config.Cache.jobsTtlMs or 30000)
    return jobs
end

--- Discover grades dynamically for a specific job.
---@param jobId string
---@return table[]
function GtCam.Framework.getJobGrades(jobId)
    if not GtCam.Framework.isReady() or type(jobId) ~= 'string' or jobId == '' then
        return {}
    end
    return activeAdapter.getJobGrades(jobId)
end

--- Check whether a player satisfies a framework-level permission group.
---@param source integer
---@param permission string
---@return boolean
function GtCam.Framework.hasPermission(source, permission)
    if not GtCam.Framework.isReady() then return false end
    return activeAdapter.hasPermission(source, permission)
end

--- Send a notification via the active framework adapter.
---@param source integer
---@param message string
---@param notifyType string?
---@return boolean
function GtCam.Framework.notify(source, message, notifyType)
    if not GtCam.Framework.isReady() then return false end
    return activeAdapter.notify(source, message, notifyType)
end

--- Hook framework lifecycle events to invalidate caches and re-evaluate active viewers.
local function registerLifecycleHandlers()
    AddEventHandler('onResourceStart', function(resourceName)
        if resourceName == 'qbx_core' or resourceName == 'qb-core' then
            if GtCam.Frameworks.qbcore and GtCam.Frameworks.qbcore.resetCache then
                GtCam.Frameworks.qbcore.resetCache()
            end
            GtCam.Framework.detect()
            GtCam.Framework.invalidateJobsCache()
        end
    end)

    AddEventHandler('onResourceStop', function(resourceName)
        if activeAdapter and resourceName == activeAdapter.resourceName then
            GtCam.Utils.log('warn', 'Active framework resource "%s" stopped. Failing closed until restarted.', resourceName)
            activeAdapter = nil
            GtCam.Framework.invalidateJobsCache()
            if GtCam.Services and GtCam.Services.Permission then
                GtCam.Services.Permission.invalidateAll()
            end
        end
    end)

    -- Framework job change events (both QBCore and Qbox bridge emit these)
    AddEventHandler('QBCore:Server:OnJobUpdate', function(source)
        if GtCam.Services and GtCam.Services.Permission then
            GtCam.Services.Permission.onPlayerAccessChanged(source)
        end
    end)

    AddEventHandler('qbx_core:server:onGroupUpdate', function(source)
        if GtCam.Services and GtCam.Services.Permission then
            GtCam.Services.Permission.onPlayerAccessChanged(source)
        end
    end)

    AddEventHandler('QBCore:Server:OnPlayerLoaded', function(player)
        local src = type(player) == 'table' and player.PlayerData and player.PlayerData.source or source
        if src and GtCam.Services and GtCam.Services.Permission then
            GtCam.Services.Permission.invalidatePlayer(src)
        end
    end)
end

registerLifecycleHandlers()
