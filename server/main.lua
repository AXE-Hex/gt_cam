-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.State = {
    ready = false,
}

--- Verify oxmysql is running and optionally apply the initial non-destructive migration.
---@return boolean
local function initializeDatabase()
    if GetResourceState('oxmysql') ~= 'started' then
        GtCam.Utils.log('error', 'Mandatory dependency "oxmysql" is not started. GT CAM cannot initialize.')
        return false
    end

    local okPing, pingRes = pcall(function()
        return MySQL.scalar.await('SELECT 1')
    end)
    if not okPing or tonumber(pingRes) ~= 1 then
        GtCam.Utils.log('error', 'Database connectivity check failed. Verify mysql_connection_string.')
        return false
    end

    if Config.AutoMigrate then
        local migrations = { '001_initial', '002_media' }
        for _, version in ipairs(migrations) do
            local sql = LoadResourceFile(GtCam.Constants.RESOURCE_NAME, ('database/migrations/%s.sql'):format(version))
            if type(sql) == 'string' and sql ~= '' then
                local stripped = sql:gsub('%-%-[^\r\n]*', '')
                for statement in stripped:gmatch('[^;]+') do
                    local trimmed = GtCam.Utils.trim(statement)
                    if trimmed ~= '' then
                        local okStmt, err = pcall(function()
                            MySQL.query.await(trimmed)
                        end)
                        if not okStmt then
                            GtCam.Utils.log('error', 'Migration %s statement failed: %s', version, tostring(err))
                            return false
                        end
                    end
                end
                pcall(function()
                    MySQL.insert.await(
                        'INSERT IGNORE INTO gt_cam_migrations (version) VALUES (?)',
                        { version }
                    )
                end)
            end
        end

        -- Non-destructive column additions for existing tables
        local additions = {
            { tbl = 'gt_cam_cameras', col = 'lens_clearance', sql = 'ALTER TABLE gt_cam_cameras ADD COLUMN `lens_clearance` DOUBLE NOT NULL DEFAULT 0.16 AFTER `lens_offset_z`' },
            { tbl = 'gt_cam_media', col = 'owner_job', sql = 'ALTER TABLE gt_cam_media ADD COLUMN `owner_job` VARCHAR(64) NULL DEFAULT NULL AFTER `floor_name`' },
            { tbl = 'gt_cam_media', col = 'processing_error', sql = 'ALTER TABLE gt_cam_media ADD COLUMN `processing_error` VARCHAR(255) NULL DEFAULT NULL AFTER `capture_status`' },
            { tbl = 'gt_cam_media', col = 'completed_at', sql = 'ALTER TABLE gt_cam_media ADD COLUMN `completed_at` VARCHAR(32) NULL DEFAULT NULL AFTER `captured_at`' },
        }
        for _, item in ipairs(additions) do
            local okCol, hasCol = pcall(function()
                return MySQL.scalar.await([[
                    SELECT COUNT(*) FROM information_schema.COLUMNS
                    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?
                ]], { item.tbl, item.col })
            end)
            if okCol and tonumber(hasCol) == 0 then
                pcall(function()
                    MySQL.query.await(item.sql)
                end)
            end
        end
    end

    return true
end

--- Load all persistent caches in dependency order.
local function loadCaches()
    GtCam.Services.Zone.refreshCache()
    GtCam.Services.Floor.refreshCache()
    GtCam.Services.Camera.refreshCache()
    GtCam.Services.Permission.refreshCache()
end

--- Register configurable server-validated commands.
local function registerCommands()
    local cmds = Config.Commands or {}

    local function bindCommand(name, action, requiredCap, passArgs)
        if not name or name == '' then return end
        RegisterCommand(name, function(src, args)
            if src == 0 then
                GtCam.Utils.log('info', 'Command "/%s" must be run by a player in-game.', name)
                return
            end
            if requiredCap and not GtCam.Security.Authorization.hasAdminCapability(src, requiredCap) then
                TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_NOTIFY, src, 'You do not have permission to use this command.', 'error')
                return
            end
            TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_COMMAND, src, action, passArgs and args or {})
        end, false)
    end

    bindCommand(cmds.add, 'add', 'camera.register')
    bindCommand(cmds.zone, 'zone', 'zone.create')
    bindCommand(cmds.scan, 'scan', 'zone.scan', true)
    bindCommand(cmds.list, 'list', nil)
    bindCommand(cmds.edit, 'edit', 'camera.edit', true)
    bindCommand(cmds.view, 'view', nil, true)
    bindCommand(cmds.exit, 'exit', nil)
    bindCommand(cmds.cancel, 'cancel', nil)
    bindCommand(cmds.help, 'help', nil)
end

--- Controlled periodic revalidation loop for active viewing sessions.
local function startSessionRevalidationLoop()
    CreateThread(function()
        local interval = Config.Viewing.revalidationIntervalMs or 15000
        while GtCam.State.ready do
            Wait(interval)
            if GtCam.State.ready then
                GtCam.Services.Permission.revalidateActiveSessions()
            end
        end
    end)
end

CreateThread(function()
    local dbReady = initializeDatabase()
    if not dbReady then
        GtCam.Utils.log('error', 'GT CAM startup aborted due to database failure.')
        return
    end

    GtCam.Framework.detect()
    loadCaches()
    registerCommands()

    GtCam.State.ready = true
    startSessionRevalidationLoop()

    local zoneCount = #GtCam.Services.Zone.getAll()
    local camCount = #GtCam.Services.Camera.getAll()
    GtCam.Utils.log('info', 'GT CAM v%s ready (framework=%s, zones=%d, cameras=%d).',
        GtCam.Constants.VERSION, GtCam.Framework.getName(), zoneCount, camCount)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GtCam.Constants.RESOURCE_NAME then return end
    GtCam.State.ready = false
end)
