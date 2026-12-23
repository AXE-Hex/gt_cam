-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Domain = GtCam.Domain or {}

local AccessRule = {}
GtCam.Domain.AccessRule = AccessRule

--- Map a database row (plus hydrated child lists) to a normalized AccessRule entity.
---@param row table
---@param grades integer[]?
---@param roles string[]?
---@param permissions string[]?
---@return GtCamAccessRule
function AccessRule.fromRow(row, grades, roles, permissions)
    return {
        id = tonumber(row.id) or 0,
        ruleKey = row.rule_key,
        zoneId = tonumber(row.zone_id) or 0,
        jobId = row.job_id,
        ruleType = row.rule_type,
        providerId = row.provider_id,
        matchMode = row.match_mode or GtCam.Constants.MATCH_MODES.ANY,
        enabled = row.enabled == 1 or row.enabled == true,
        grades = grades or {},
        roles = roles or {},
        permissions = permissions or {},
        unresolved = false,
        unresolvedReasons = {},
    }
end

--- Evaluate a single enabled, resolved access rule against player context.
--- Returns true iff the player satisfies the rule. Unresolved rules always fail closed.
---@param rule GtCamAccessRule
---@param context table { jobs: table<string, integer>, getRoles: fun(jobId: string, providerId: string?): string[]?, hasPerm: fun(jobId: string, permId: string, providerId: string?): boolean? }
---@return boolean
function AccessRule.evaluate(rule, context)
    if not rule or not rule.enabled or rule.unresolved then
        return false
    end

    local playerGrade = context.jobs and context.jobs[rule.jobId]
    if playerGrade == nil then
        return false
    end

    local types = GtCam.Constants.ACCESS_RULE_TYPES

    if rule.ruleType == types.JOB then
        return true
    end

    if rule.ruleType == types.GRADE then
        for i = 1, #rule.grades do
            if playerGrade == rule.grades[i] then
                return true
            end
        end
        return false
    end

    if rule.ruleType == types.ROLE then
        if #rule.roles == 0 then return false end
        local playerRoles = context.getRoles and context.getRoles(rule.jobId, rule.providerId)
        if type(playerRoles) ~= 'table' then return false end

        local roleSet = {}
        for i = 1, #playerRoles do
            roleSet[playerRoles[i]] = true
        end
        for i = 1, #rule.roles do
            if roleSet[rule.roles[i]] then
                return true
            end
        end
        return false
    end

    if rule.ruleType == types.PERMISSION then
        if #rule.permissions == 0 then return false end
        if not context.hasPerm then return false end

        local requireAll = rule.matchMode == GtCam.Constants.MATCH_MODES.ALL
        for i = 1, #rule.permissions do
            local allowed = context.hasPerm(rule.jobId, rule.permissions[i], rule.providerId)
            if requireAll then
                if allowed ~= true then return false end
            else
                if allowed == true then return true end
            end
        end
        return requireAll
    end

    return false
end
