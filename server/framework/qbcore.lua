-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Frameworks = GtCam.Frameworks or {}

local QbCoreAdapter = {
    id = 'qbcore',
    resourceName = 'qb-core',
}
GtCam.Frameworks.qbcore = QbCoreAdapter

local coreObject = nil

--- Check whether qb-core is started and usable.
---@return boolean
function QbCoreAdapter.isAvailable()
    return GetResourceState(QbCoreAdapter.resourceName) == 'started'
end

--- Lazily resolve the QBCore shared object.
---@return table?
local function getCore()
    if not QbCoreAdapter.isAvailable() then
        coreObject = nil
        return nil
    end
    if coreObject then return coreObject end

    local ok, obj = pcall(function()
        return exports['qb-core']:GetCoreObject()
    end)
    if ok and type(obj) == 'table' then
        coreObject = obj
        return coreObject
    end
    return nil
end

--- Reset cached core object (called on framework lifecycle changes).
function QbCoreAdapter.resetCache()
    coreObject = nil
end

--- Resolve player data from QBCore.
---@param source integer
---@return table?
function QbCoreAdapter.getPlayer(source)
    local core = getCore()
    if not core or not core.Functions or not core.Functions.GetPlayer then return nil end
    local ok, player = pcall(core.Functions.GetPlayer, source)
    if not ok or not player or not player.PlayerData then return nil end
    return player.PlayerData
end

--- Resolve a stable player identifier (citizenid).
---@param source integer
---@return string?
function QbCoreAdapter.getIdentifier(source)
    local data = QbCoreAdapter.getPlayer(source)
    return data and data.citizenid or nil
end

--- Resolve the player's active primary job identifier.
---@param source integer
---@return string?
function QbCoreAdapter.getPrimaryJob(source)
    local data = QbCoreAdapter.getPlayer(source)
    if data and type(data.job) == 'table' and type(data.job.name) == 'string' then
        return data.job.name
    end
    return nil
end

--- Return map of jobId -> grade level for the player.
---@param source integer
---@return table<string, integer>
function QbCoreAdapter.getPlayerJobs(source)
    local jobs = {}
    local data = QbCoreAdapter.getPlayer(source)
    if not data then return jobs end

    if type(data.job) == 'table' and type(data.job.name) == 'string' then
        local level = 0
        if type(data.job.grade) == 'table' then
            level = tonumber(data.job.grade.level) or 0
        else
            level = tonumber(data.job.grade) or 0
        end
        jobs[data.job.name] = level
    end

    return jobs
end

--- Discover all jobs dynamically from QBCore.Shared.Jobs.
---@return table[]
function QbCoreAdapter.getJobs()
    local core = getCore()
    if not core or not core.Shared or type(core.Shared.Jobs) ~= 'table' then
        return {}
    end

    local result = {}
    for jobId, def in pairs(core.Shared.Jobs) do
        if type(jobId) == 'string' and type(def) == 'table' then
            result[#result + 1] = {
                id = jobId,
                label = def.label or jobId,
                source = 'qbcore',
            }
        end
    end

    table.sort(result, function(a, b)
        return a.label:lower() < b.label:lower()
    end)
    return result
end

--- Discover all grades dynamically for a job from QBCore.Shared.Jobs[jobId].grades.
---@param jobId string
---@return table[]
function QbCoreAdapter.getJobGrades(jobId)
    local core = getCore()
    local jobDef = core and core.Shared and core.Shared.Jobs and core.Shared.Jobs[jobId]
    if type(jobDef) ~= 'table' or type(jobDef.grades) ~= 'table' then
        return {}
    end

    local result = {}
    for gradeKey, gradeDef in pairs(jobDef.grades) do
        local level = tonumber(gradeKey)
        if level and type(gradeDef) == 'table' then
            result[#result + 1] = {
                id = math.floor(level),
                label = gradeDef.name or ('Grade %d'):format(math.floor(level)),
                isBoss = gradeDef.isboss == true,
            }
        end
    end

    table.sort(result, function(a, b)
        return a.id < b.id
    end)
    return result
end

--- Check whether a player has a framework-level permission group.
---@param source integer
---@param permission string
---@return boolean
function QbCoreAdapter.hasPermission(source, permission)
    local core = getCore()
    if not core or not core.Functions or not core.Functions.HasPermission then
        return false
    end
    local ok, allowed = pcall(core.Functions.HasPermission, source, permission)
    return ok and allowed == true
end

--- Send a notification through QBCore:Notify.
---@param source integer
---@param message string
---@param notifyType string?
---@return boolean
function QbCoreAdapter.notify(source, message, notifyType)
    if not QbCoreAdapter.isAvailable() then return false end
    TriggerClientEvent('QBCore:Notify', source, message, notifyType or 'primary', 4500)
    return true
end
