-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Services = GtCam.Services or {}

local PermissionService = {}
GtCam.Services.Permission = PermissionService

---@type table<integer, GtCamAccessRule[]>
local rulesByZone = {}

---@type table<string, { allowed: boolean, expiresAt: integer }>
local evalCache = {}
local evalCacheCount = 0

---@type table<integer, { cameraId: integer, zoneId: integer }>
local activeSessions = {}

--- Clear the entire evaluation cache.
function PermissionService.invalidateAll()
    evalCache = {}
    evalCacheCount = 0
    for src, session in pairs(activeSessions) do
        if not PermissionService.canAccessZone(src, session.zoneId) then
            PermissionService.revokeSession(src, 'Your access permissions have changed.')
        end
    end
end

--- Clear cached evaluation entries for a single player.
---@param source integer
function PermissionService.invalidatePlayer(source)
    local prefix = tostring(source) .. ':'
    for key in pairs(evalCache) do
        if key:sub(1, #prefix) == prefix then
            evalCache[key] = nil
            evalCacheCount = math.max(0, evalCacheCount - 1)
        end
    end
end

--- Clear cached evaluation entries for a single zone and revalidate active viewers in that zone.
---@param zoneId integer
function PermissionService.invalidateZone(zoneId)
    local suffix = ':' .. tostring(zoneId)
    for key in pairs(evalCache) do
        if key:sub(-#suffix) == suffix then
            evalCache[key] = nil
            evalCacheCount = math.max(0, evalCacheCount - 1)
        end
    end
    for src, session in pairs(activeSessions) do
        if session.zoneId == zoneId and not PermissionService.canAccessZone(src, zoneId) then
            PermissionService.revokeSession(src, 'Zone access policy changed.')
        end
    end
end

--- Handle a player's job, grade, role, or permission change.
---@param source integer
function PermissionService.onPlayerAccessChanged(source)
    if not source or source <= 0 then return end
    PermissionService.invalidatePlayer(source)
    local session = activeSessions[source]
    if session and not PermissionService.canAccessZone(source, session.zoneId) then
        PermissionService.revokeSession(source, 'Your access to this camera was revoked.')
    end
    TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_REFRESH, source)
end

--- Rebuild access rule cache from the database and flag unresolved rules.
function PermissionService.refreshCache()
    local allRules = GtCam.Repositories.Access.findAll()
    rulesByZone = {}
    for i = 1, #allRules do
        local rule = allRules[i]
        PermissionService.annotateResolutionStatus(rule)
        if not rulesByZone[rule.zoneId] then
            rulesByZone[rule.zoneId] = {}
        end
        rulesByZone[rule.zoneId][#rulesByZone[rule.zoneId] + 1] = rule
    end
    PermissionService.invalidateAll()
end

--- Discover available jobs dynamically from framework and registered providers.
---@return table[]
function PermissionService.getAvailableJobs()
    local seen = {}
    local list = {}

    local fwJobs = GtCam.Framework.getJobs()
    for i = 1, #fwJobs do
        local j = fwJobs[i]
        if not seen[j.id] then
            seen[j.id] = true
            list[#list + 1] = j
        end
    end

    for _, provider in pairs(GtCam.Permissions.Registry.getAll()) do
        local ok, pJobs = GtCam.Permissions.Provider.call(provider, 'getJobs')
        if ok and type(pJobs) == 'table' then
            for i = 1, #pJobs do
                local j = pJobs[i]
                if type(j) == 'table' and type(j.id) == 'string' and not seen[j.id] then
                    seen[j.id] = true
                    list[#list + 1] = {
                        id = j.id,
                        label = j.label or j.id,
                        source = provider.id,
                    }
                end
            end
        end
    end

    table.sort(list, function(a, b)
        return a.label:lower() < b.label:lower()
    end)
    return list
end

--- Discover available grades for a job.
---@param jobId string
---@return table[]
function PermissionService.getAvailableJobGrades(jobId)
    local grades = GtCam.Framework.getJobGrades(jobId)
    if #grades > 0 then return grades end

    for _, provider in pairs(GtCam.Permissions.Registry.getAll()) do
        local ok, pGrades = GtCam.Permissions.Provider.call(provider, 'getJobGrades', jobId)
        if ok and type(pGrades) == 'table' and #pGrades > 0 then
            return pGrades
        end
    end
    return {}
end

--- Discover available roles for a job from registered permission providers.
---@param jobId string
---@return table[]
function PermissionService.getAvailableJobRoles(jobId)
    local roles = {}
    local seen = {}
    for _, provider in pairs(GtCam.Permissions.Registry.getAll()) do
        local ok, pRoles = GtCam.Permissions.Provider.call(provider, 'getJobRoles', jobId)
        if ok and type(pRoles) == 'table' then
            for i = 1, #pRoles do
                local r = pRoles[i]
                local id = type(r) == 'table' and r.id or r
                if type(id) == 'string' then
                    local key = provider.id .. ':' .. id
                    if not seen[key] then
                        seen[key] = true
                        roles[#roles + 1] = {
                            id = id,
                            label = (type(r) == 'table' and r.label) or id,
                            providerId = provider.id,
                        }
                    end
                end
            end
        end
    end
    return roles
end

--- Discover available granular permissions for a job from registered permission providers.
---@param jobId string
---@return table[]
function PermissionService.getAvailableJobPermissions(jobId)
    local perms = {}
    local seen = {}
    for _, provider in pairs(GtCam.Permissions.Registry.getAll()) do
        local ok, pPerms = GtCam.Permissions.Provider.call(provider, 'getJobPermissions', jobId)
        if ok and type(pPerms) == 'table' then
            for i = 1, #pPerms do
                local p = pPerms[i]
                local id = type(p) == 'table' and p.id or p
                if type(id) == 'string' then
                    local key = provider.id .. ':' .. id
                    if not seen[key] then
                        seen[key] = true
                        perms[#perms + 1] = {
                            id = id,
                            label = (type(p) == 'table' and p.label) or id,
                            category = type(p) == 'table' and p.category or nil,
                            providerId = provider.id,
                        }
                    end
                end
            end
        end
    end
    return perms
end

--- Check whether an access rule's job, grades, roles, permissions, and provider currently resolve.
---@param rule GtCamAccessRule
function PermissionService.annotateResolutionStatus(rule)
    local reasons = {}

    if GtCam.Framework.isReady() then
        local jobs = PermissionService.getAvailableJobs()
        local jobExists = false
        for i = 1, #jobs do
            if jobs[i].id == rule.jobId then
                jobExists = true
                break
            end
        end
        if not jobExists then
            reasons[#reasons + 1] = ('Job "%s" is no longer registered.'):format(rule.jobId)
        elseif rule.ruleType == GtCam.Constants.ACCESS_RULE_TYPES.GRADE then
            local grades = PermissionService.getAvailableJobGrades(rule.jobId)
            local gradeSet = {}
            for i = 1, #grades do gradeSet[grades[i].id] = true end
            for i = 1, #rule.grades do
                if not gradeSet[rule.grades[i]] then
                    reasons[#reasons + 1] = ('Grade %d not found for job "%s".'):format(rule.grades[i], rule.jobId)
                end
            end
        end
    else
        reasons[#reasons + 1] = 'Framework is currently unavailable.'
    end

    if rule.ruleType == GtCam.Constants.ACCESS_RULE_TYPES.ROLE then
        local provider = GtCam.Permissions.Registry.get(rule.providerId)
        if rule.providerId and not provider then
            reasons[#reasons + 1] = ('Permission provider "%s" is unavailable.'):format(rule.providerId)
        elseif not next(GtCam.Permissions.Registry.getAll()) then
            reasons[#reasons + 1] = 'No compatible role provider is registered.'
        end
    end

    if rule.ruleType == GtCam.Constants.ACCESS_RULE_TYPES.PERMISSION then
        local provider = GtCam.Permissions.Registry.get(rule.providerId)
        if rule.providerId and not provider then
            reasons[#reasons + 1] = ('Permission provider "%s" is unavailable.'):format(rule.providerId)
        elseif not next(GtCam.Permissions.Registry.getAll()) then
            reasons[#reasons + 1] = 'No compatible permission provider is registered.'
        end
    end

    rule.unresolved = #reasons > 0
    rule.unresolvedReasons = reasons
end

--- Return access rules for a zone (with live resolution status).
---@param zoneId integer
---@return GtCamAccessRule[]
function PermissionService.getRulesByZone(zoneId)
    local rules = rulesByZone[zoneId] or {}
    for i = 1, #rules do
        PermissionService.annotateResolutionStatus(rules[i])
    end
    return rules
end

--- Build player evaluation context using authoritative server-side framework and providers.
---@param source integer
---@return table
local function buildEvalContext(source)
    local jobs = GtCam.Framework.getPlayerJobs(source)
    return {
        jobs = jobs,
        getRoles = function(jobId, providerId)
            if providerId then
                local provider = GtCam.Permissions.Registry.get(providerId)
                if not provider then return nil end
                local ok, roles = GtCam.Permissions.Provider.call(provider, 'getPlayerRoles', source, jobId)
                return ok and roles or nil
            end
            local combined = {}
            for _, provider in pairs(GtCam.Permissions.Registry.getAll()) do
                local ok, roles = GtCam.Permissions.Provider.call(provider, 'getPlayerRoles', source, jobId)
                if ok and type(roles) == 'table' then
                    for i = 1, #roles do
                        combined[#combined + 1] = roles[i]
                    end
                end
            end
            return combined
        end,
        hasPerm = function(jobId, permId, providerId)
            if providerId then
                local provider = GtCam.Permissions.Registry.get(providerId)
                if not provider then return false end
                local ok, allowed = GtCam.Permissions.Provider.call(provider, 'hasPermission', source, jobId, permId)
                return ok and allowed == true
            end
            for _, provider in pairs(GtCam.Permissions.Registry.getAll()) do
                local ok, allowed = GtCam.Permissions.Provider.call(provider, 'hasPermission', source, jobId, permId)
                if ok and allowed == true then
                    return true
                end
            end
            return false
        end,
    }
end

--- Evaluate whether a player may view cameras in a zone.
--- Multiple enabled rules use OR logic; unresolved rules and zones with no rules fail closed.
---@param source integer
---@param zoneId integer
---@return boolean
function PermissionService.canAccessZone(source, zoneId)
    if not source or source <= 0 or not zoneId then return false end
    if not GtCam.Framework.isReady() then return false end

    local zone = GtCam.Services.Zone.getById(zoneId)
    if not zone or not zone.enabled then return false end

    local rules = rulesByZone[zoneId]
    if not rules or #rules == 0 then return false end

    local cacheKey = tostring(source) .. ':' .. tostring(zoneId)
    local now = GetGameTimer()
    local cached = evalCache[cacheKey]
    if cached and now < cached.expiresAt then
        return cached.allowed
    end

    local context = buildEvalContext(source)
    local allowed = false
    for i = 1, #rules do
        local rule = rules[i]
        PermissionService.annotateResolutionStatus(rule)
        if GtCam.Domain.AccessRule.evaluate(rule, context) then
            allowed = true
            break
        end
    end

    if evalCacheCount >= (Config.Cache.maxPermissionEntries or 2048) then
        evalCache = {}
        evalCacheCount = 0
    end
    evalCache[cacheKey] = {
        allowed = allowed,
        expiresAt = now + (Config.Cache.permissionTtlMs or 10000),
    }
    evalCacheCount = evalCacheCount + 1
    return allowed
end

--- Evaluate whether a player may view a specific camera (inherits zone policy).
---@param source integer
---@param cameraId integer
---@return boolean
function PermissionService.canAccessCamera(source, cameraId)
    local camera = GtCam.Services.Camera.getById(cameraId)
    if not camera or not camera.enabled then return false end
    if camera.status ~= GtCam.Constants.CAMERA_STATUS.ONLINE then return false end
    return PermissionService.canAccessZone(source, camera.zoneId)
end

--- Register an active viewing session for live revocation monitoring.
---@param source integer
---@param cameraId integer
---@param zoneId integer
function PermissionService.setActiveSession(source, cameraId, zoneId)
    activeSessions[source] = { cameraId = cameraId, zoneId = zoneId }
end

--- Clear an active viewing session.
---@param source integer
function PermissionService.clearActiveSession(source)
    activeSessions[source] = nil
end

--- Revoke a player's active viewing session and notify client to close the camera.
---@param source integer
---@param reason string?
function PermissionService.revokeSession(source, reason)
    local session = activeSessions[source]
    if not session then return end
    activeSessions[source] = nil
    TriggerEvent(GtCam.Constants.EVENTS.ACCESS_REVOKED, source, session.cameraId, session.zoneId)
    TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_REVOKE, source, reason or 'Access revoked.')
end

--- Revalidate all active viewing sessions (called on controlled interval).
function PermissionService.revalidateActiveSessions()
    for src, session in pairs(activeSessions) do
        local camera = GtCam.Services.Camera.getById(session.cameraId)
        if not camera or not camera.enabled or camera.status ~= GtCam.Constants.CAMERA_STATUS.ONLINE then
            PermissionService.revokeSession(src, 'Camera is no longer available.')
        elseif not PermissionService.canAccessZone(src, session.zoneId) then
            PermissionService.revokeSession(src, 'Your access to this camera was revoked.')
        end
    end
end

--- Create a new access rule for a zone.
---@param zoneId integer
---@param payload table
---@return GtCamResult
function PermissionService.createRule(zoneId, payload)
    local zone = GtCam.Services.Zone.getById(zoneId)
    if not zone then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Zone not found.')
    end

    local valid, err, normalized = GtCam.Validation.accessRule(payload)
    if not valid then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, err)
    end

    normalized.zoneId = zoneId
    normalized.ruleKey = GtCam.Utils.generateKey('rul', ('z%d_%s'):format(zoneId, normalized.jobId))
    local ruleId = GtCam.Repositories.Access.create(normalized)
    if not ruleId then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to create access rule.')
    end

    PermissionService.refreshCache()
    PermissionService.invalidateZone(zoneId)
    TriggerEvent(GtCam.Constants.EVENTS.ACCESS_UPDATED, zoneId)
    return GtCam.Utils.ok(GtCam.Repositories.Access.findById(ruleId))
end

--- Update an existing access rule.
---@param ruleId integer
---@param payload table
---@return GtCamResult
function PermissionService.updateRule(ruleId, payload)
    local existing = GtCam.Repositories.Access.findById(ruleId)
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Access rule not found.')
    end

    local valid, err, normalized = GtCam.Validation.accessRule(payload)
    if not valid then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, err)
    end

    local ok = GtCam.Repositories.Access.update(ruleId, normalized)
    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to update access rule.')
    end

    PermissionService.refreshCache()
    PermissionService.invalidateZone(existing.zoneId)
    TriggerEvent(GtCam.Constants.EVENTS.ACCESS_UPDATED, existing.zoneId)
    return GtCam.Utils.ok(GtCam.Repositories.Access.findById(ruleId))
end

--- Delete an access rule.
---@param ruleId integer
---@return GtCamResult
function PermissionService.deleteRule(ruleId)
    local existing = GtCam.Repositories.Access.findById(ruleId)
    if not existing then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Access rule not found.')
    end

    local ok = GtCam.Repositories.Access.delete(ruleId)
    if not ok then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.DB_ERROR, 'Failed to delete access rule.')
    end

    PermissionService.refreshCache()
    PermissionService.invalidateZone(existing.zoneId)
    TriggerEvent(GtCam.Constants.EVENTS.ACCESS_UPDATED, existing.zoneId)
    return GtCam.Utils.ok({ id = ruleId, zoneId = existing.zoneId })
end

--- Clean up session and cache when a player disconnects.
AddEventHandler('playerDropped', function()
    activeSessions[source] = nil
    PermissionService.invalidatePlayer(source)
end)
