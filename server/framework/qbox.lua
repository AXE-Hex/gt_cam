-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Frameworks = GtCam.Frameworks or {}

local QboxAdapter = {
    id = 'qbox',
    resourceName = 'qbx_core',
}
GtCam.Frameworks.qbox = QboxAdapter

--- Check whether qbx_core is started and usable.
---@return boolean
function QboxAdapter.isAvailable()
    return GetResourceState(QboxAdapter.resourceName) == 'started'
end

--- Resolve player data from qbx_core.
---@param source integer
---@return table?
function QboxAdapter.getPlayer(source)
    if not QboxAdapter.isAvailable() then return nil end
    local ok, player = pcall(function()
        return exports.qbx_core:GetPlayer(source)
    end)
    if not ok or not player or not player.PlayerData then
        return nil
    end
    return player.PlayerData
end

--- Resolve a stable player identifier (citizenid).
---@param source integer
---@return string?
function QboxAdapter.getIdentifier(source)
    local data = QboxAdapter.getPlayer(source)
    return data and data.citizenid or nil
end

--- Resolve the player's active primary job identifier.
---@param source integer
---@return string?
function QboxAdapter.getPrimaryJob(source)
    local data = QboxAdapter.getPlayer(source)
    if data and type(data.job) == 'table' and type(data.job.name) == 'string' then
        return data.job.name
    end
    return nil
end

--- Return map of jobId -> grade level for the player.
--- Supports Qbox multi-job (PlayerData.jobs) as well as primary job fallback.
---@param source integer
---@return table<string, integer>
function QboxAdapter.getPlayerJobs(source)
    local jobs = {}
    local data = QboxAdapter.getPlayer(source)
    if not data then return jobs end

    if type(data.jobs) == 'table' then
        for jobId, grade in pairs(data.jobs) do
            if type(jobId) == 'string' then
                jobs[jobId] = tonumber(grade) or 0
            end
        end
    end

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

--- Discover all jobs dynamically from qbx_core:GetJobs().
---@return table[]
function QboxAdapter.getJobs()
    if not QboxAdapter.isAvailable() then return {} end
    local ok, rawJobs = pcall(function()
        return exports.qbx_core:GetJobs()
    end)
    if not ok or type(rawJobs) ~= 'table' then return {} end

    local result = {}
    for jobId, def in pairs(rawJobs) do
        if type(jobId) == 'string' and type(def) == 'table' then
            result[#result + 1] = {
                id = jobId,
                label = def.label or jobId,
                source = 'qbox',
            }
        end
    end

    table.sort(result, function(a, b)
        return a.label:lower() < b.label:lower()
    end)
    return result
end

--- Discover all grades dynamically for a job from qbx_core:GetJob(jobId).
---@param jobId string
---@return table[]
function QboxAdapter.getJobGrades(jobId)
    if not QboxAdapter.isAvailable() then return {} end
    local ok, jobDef = pcall(function()
        return exports.qbx_core:GetJob(jobId)
    end)
    if not ok or type(jobDef) ~= 'table' or type(jobDef.grades) ~= 'table' then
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
function QboxAdapter.hasPermission(source, permission)
    if not QboxAdapter.isAvailable() then return false end
    local ok, allowed = pcall(function()
        return exports.qbx_core:HasPermission(source, permission)
    end)
    return ok and allowed == true
end

--- Send a notification through qbx_core:Notify.
---@param source integer
---@param message string
---@param notifyType string?
---@return boolean
function QboxAdapter.notify(source, message, notifyType)
    if not QboxAdapter.isAvailable() then return false end
    local ok = pcall(function()
        exports.qbx_core:Notify(source, message, notifyType or 'inform', 4500)
    end)
    return ok
end
