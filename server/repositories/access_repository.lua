-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Repositories = GtCam.Repositories or {}

local AccessRepo = {}
GtCam.Repositories.Access = AccessRepo

--- Hydrate child grade/role/permission rows for a set of access rule rows.
---@param ruleRows table[]
---@return GtCamAccessRule[]
local function hydrateRules(ruleRows)
    if #ruleRows == 0 then return {} end

    local ruleIds = {}
    local gradesByRule = {}
    local rolesByRule = {}
    local permsByRule = {}

    for i = 1, #ruleRows do
        local rid = tonumber(ruleRows[i].id)
        ruleIds[i] = rid
        gradesByRule[rid] = {}
        rolesByRule[rid] = {}
        permsByRule[rid] = {}
    end

    local placeholders = string.rep('?,', #ruleIds):sub(1, -2)

    local gradeRows = MySQL.query.await(
        ('SELECT rule_id, grade FROM gt_cam_access_rule_grades WHERE rule_id IN (%s) ORDER BY grade ASC'):format(placeholders),
        ruleIds
    ) or {}
    for i = 1, #gradeRows do
        local rid = tonumber(gradeRows[i].rule_id)
        if gradesByRule[rid] then
            gradesByRule[rid][#gradesByRule[rid] + 1] = tonumber(gradeRows[i].grade)
        end
    end

    local roleRows = MySQL.query.await(
        ('SELECT rule_id, role_id FROM gt_cam_access_rule_roles WHERE rule_id IN (%s) ORDER BY role_id ASC'):format(placeholders),
        ruleIds
    ) or {}
    for i = 1, #roleRows do
        local rid = tonumber(roleRows[i].rule_id)
        if rolesByRule[rid] then
            rolesByRule[rid][#rolesByRule[rid] + 1] = roleRows[i].role_id
        end
    end

    local permRows = MySQL.query.await(
        ('SELECT rule_id, permission_id FROM gt_cam_access_rule_permissions WHERE rule_id IN (%s) ORDER BY permission_id ASC'):format(placeholders),
        ruleIds
    ) or {}
    for i = 1, #permRows do
        local rid = tonumber(permRows[i].rule_id)
        if permsByRule[rid] then
            permsByRule[rid][#permsByRule[rid] + 1] = permRows[i].permission_id
        end
    end

    local hydrated = {}
    for i = 1, #ruleRows do
        local rid = tonumber(ruleRows[i].id)
        hydrated[i] = GtCam.Domain.AccessRule.fromRow(
            ruleRows[i],
            gradesByRule[rid],
            rolesByRule[rid],
            permsByRule[rid]
        )
    end
    return hydrated
end

--- Build child insert statements for a rule inside a transaction.
---@param ruleId integer
---@param data table
---@return table[]
local function buildChildQueries(ruleId, data)
    local queries = {}
    for i = 1, #(data.grades or {}) do
        queries[#queries + 1] = {
            query = 'INSERT INTO gt_cam_access_rule_grades (rule_id, grade) VALUES (?, ?)',
            values = { ruleId, data.grades[i] },
        }
    end
    for i = 1, #(data.roles or {}) do
        queries[#queries + 1] = {
            query = 'INSERT INTO gt_cam_access_rule_roles (rule_id, role_id) VALUES (?, ?)',
            values = { ruleId, data.roles[i] },
        }
    end
    for i = 1, #(data.permissions or {}) do
        queries[#queries + 1] = {
            query = 'INSERT INTO gt_cam_access_rule_permissions (rule_id, permission_id) VALUES (?, ?)',
            values = { ruleId, data.permissions[i] },
        }
    end
    return queries
end

--- Retrieve all access rules across all zones.
---@return GtCamAccessRule[]
function AccessRepo.findAll()
    local rows = MySQL.query.await(
        'SELECT * FROM gt_cam_zone_access_rules ORDER BY zone_id ASC, id ASC'
    ) or {}
    return hydrateRules(rows)
end

--- Retrieve all access rules belonging to a zone.
---@param zoneId integer
---@return GtCamAccessRule[]
function AccessRepo.findByZone(zoneId)
    local rows = MySQL.query.await(
        'SELECT * FROM gt_cam_zone_access_rules WHERE zone_id = ? ORDER BY id ASC',
        { zoneId }
    ) or {}
    return hydrateRules(rows)
end

--- Retrieve a single access rule by ID.
---@param ruleId integer
---@return GtCamAccessRule?
function AccessRepo.findById(ruleId)
    local rows = MySQL.query.await(
        'SELECT * FROM gt_cam_zone_access_rules WHERE id = ? LIMIT 1',
        { ruleId }
    ) or {}
    local hydrated = hydrateRules(rows)
    return hydrated[1]
end

--- Create a zone access rule and its child rows.
---@param data table
---@return integer?
function AccessRepo.create(data)
    local ruleId = MySQL.insert.await(
        [[
            INSERT INTO gt_cam_zone_access_rules
                (rule_key, zone_id, job_id, rule_type, provider_id, match_mode, enabled)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            data.ruleKey,
            data.zoneId,
            data.jobId,
            data.ruleType,
            data.providerId,
            data.matchMode or GtCam.Constants.MATCH_MODES.ANY,
            data.enabled and 1 or 0,
        }
    )

    if not ruleId then return nil end
    ruleId = tonumber(ruleId)

    local childQueries = buildChildQueries(ruleId, data)
    if #childQueries > 0 then
        local ok = MySQL.transaction.await(childQueries)
        if not ok then
            MySQL.update.await('DELETE FROM gt_cam_zone_access_rules WHERE id = ?', { ruleId })
            return nil
        end
    end

    return ruleId
end

--- Replace an existing access rule and its child rows atomically.
---@param ruleId integer
---@param data table
---@return boolean
function AccessRepo.update(ruleId, data)
    local queries = {
        {
            query = [[
                UPDATE gt_cam_zone_access_rules
                SET job_id = ?, rule_type = ?, provider_id = ?, match_mode = ?, enabled = ?
                WHERE id = ?
            ]],
            values = {
                data.jobId,
                data.ruleType,
                data.providerId,
                data.matchMode or GtCam.Constants.MATCH_MODES.ANY,
                data.enabled and 1 or 0,
                ruleId,
            },
        },
        { query = 'DELETE FROM gt_cam_access_rule_grades WHERE rule_id = ?', values = { ruleId } },
        { query = 'DELETE FROM gt_cam_access_rule_roles WHERE rule_id = ?', values = { ruleId } },
        { query = 'DELETE FROM gt_cam_access_rule_permissions WHERE rule_id = ?', values = { ruleId } },
    }

    local childQueries = buildChildQueries(ruleId, data)
    for i = 1, #childQueries do
        queries[#queries + 1] = childQueries[i]
    end

    return MySQL.transaction.await(queries) == true
end

--- Delete an access rule (child rows cascade automatically).
---@param ruleId integer
---@return boolean
function AccessRepo.delete(ruleId)
    local affected = MySQL.update.await(
        'DELETE FROM gt_cam_zone_access_rules WHERE id = ?',
        { ruleId }
    )
    return (affected or 0) > 0
end
