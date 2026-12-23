-- GT CAM
-- Copyright (c) 2026 GT

local Auth = GtCam.Security.Authorization
local Errors = GtCam.Constants.ERRORS
local ok, fail = GtCam.Utils.ok, GtCam.Utils.fail

--- Build the authorized hierarchical tree payload sent to a specific client.
--- Restricted metadata (zones/cameras the player cannot view and is not admin for) is never sent.
---@param src integer
---@return table
local function buildTreePayload(src)
    local caps = Auth.getCapabilities(src)
    local isAdmin = false
    for _, allowed in pairs(caps) do
        if allowed then isAdmin = true break end
    end

    local zones = GtCam.Services.Zone.getAll()
    local treeZones = {}

    for i = 1, #zones do
        local z = zones[i]
        local canView = GtCam.Services.Permission.canAccessZone(src, z.id)
        if canView or isAdmin then
            local floors = GtCam.Services.Floor.getByZone(z.id)
            local treeFloors = {}
            local totalCameras = 0

            for fIdx = 1, #floors do
                local f = floors[fIdx]
                local cams = GtCam.Services.Camera.getByFloor(f.id)
                local treeCams = {}
                for cIdx = 1, #cams do
                    local c = cams[cIdx]
                    if canView or isAdmin then
                        treeCams[#treeCams + 1] = {
                            id = c.id,
                            cameraKey = c.cameraKey,
                            floorId = c.floorId,
                            zoneId = c.zoneId,
                            name = c.name,
                            description = c.description,
                            modelName = c.modelName,
                            status = c.status,
                            enabled = c.enabled,
                            canView = canView and c.enabled and c.status == GtCam.Constants.CAMERA_STATUS.ONLINE,
                            manualCalibration = c.manualCalibration,
                            horizontalLimit = c.horizontalLimit,
                            modelHorizontalLimit = (GtCam.Utils.getCameraModel(c.modelName) or {}).horizontalLimit or 45.0,
                            verticalMin = c.verticalMin,
                            verticalMax = c.verticalMax,
                            defaultFov = c.defaultFov,
                            minZoom = c.minZoom,
                            maxZoom = c.maxZoom,
                            lensOffset = isAdmin and c.lensOffset or nil,
                            lensClearance = isAdmin and c.lensClearance or nil,
                            rotationOffset = isAdmin and c.rotationOffset or nil,
                        }
                    end
                end
                totalCameras = totalCameras + #treeCams
                treeFloors[#treeFloors + 1] = {
                    id = f.id,
                    floorKey = f.floorKey,
                    zoneId = f.zoneId,
                    name = f.name,
                    level = f.level,
                    displayOrder = f.displayOrder,
                    minZ = f.minZ,
                    maxZ = f.maxZ,
                    classificationSource = f.classificationSource,
                    manualOverride = f.manualOverride,
                    cameras = treeCams,
                }
            end

            treeZones[#treeZones + 1] = {
                id = z.id,
                zoneKey = z.zoneKey,
                name = z.name,
                description = z.description,
                enabled = z.enabled,
                minZ = z.minZ,
                maxZ = z.maxZ,
                groundZ = z.groundZ,
                canView = canView,
                floorCount = #treeFloors,
                cameraCount = totalCameras,
                floors = treeFloors,
                accessRules = isAdmin and GtCam.Services.Permission.getRulesByZone(z.id) or nil,
            }
        end
    end

    return {
        zones = treeZones,
        capabilities = caps,
        isAdmin = isAdmin,
        framework = GtCam.Framework.getName(),
        providers = isAdmin and GtCam.Permissions.Registry.list() or {},
    }
end

--- Broadcast a refresh signal to other connected players when structure changes.
--- The acting client refreshes explicitly from its RPC completion callback to avoid duplicate requests.
---@param excludeSource integer?
local function notifyClientsRefresh(excludeSource)
    if not excludeSource then
        TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_REFRESH, -1)
        return
    end
    local players = GetPlayers()
    for i = 1, #players do
        local pid = tonumber(players[i])
        if pid and pid ~= excludeSource then
            TriggerClientEvent(GtCam.Constants.EVENTS.NET_CLIENT_REFRESH, pid)
        end
    end
end

---@type table<string, string>
local ACTION_CATEGORIES = {
    getTree = 'read',
    getZonesForScan = 'read',
    getDirectory = 'registry',
    getJobDetails = 'registry',
    createZone = 'zone',
    updateZone = 'zone',
    deleteZone = 'zone',
    createFloor = 'floor',
    updateFloor = 'floor',
    deleteFloor = 'floor',
    mergeFloors = 'floor',
    registerCamera = 'write',
    updateCamera = 'write',
    deleteCamera = 'write',
    createAccessRule = 'write',
    updateAccessRule = 'write',
    deleteAccessRule = 'write',
    scanZoneBatch = 'scan',
    openCamera = 'view',
    closeCamera = 'view',
    captureScreenshot = 'capture',
    startRecording = 'capture',
    stopRecording = 'capture',
    listMedia = 'media',
    getMediaContent = 'media',
    renameMedia = 'media',
    deleteMedia = 'media',
}

---@type table<string, fun(src: integer, payload: table): GtCamResult>
local handlers = {}

handlers['getTree'] = function(src)
    return ok(buildTreePayload(src))
end

handlers['getDirectory'] = function(src)
    if not Auth.hasAdminCapability(src, 'access.manage') then
        return fail(Errors.FORBIDDEN, 'Access management permission required.')
    end
    return ok({
        jobs = GtCam.Services.Permission.getAvailableJobs(),
        providers = GtCam.Permissions.Registry.list(),
    })
end

handlers['getJobDetails'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'access.manage') then
        return fail(Errors.FORBIDDEN, 'Access management permission required.')
    end
    local valid, jobId = GtCam.Validation.string(payload.jobId, 1, 64)
    if not valid then
        return fail(Errors.INVALID_INPUT, 'Valid job ID required.')
    end
    return ok({
        jobId = jobId,
        grades = GtCam.Services.Permission.getAvailableJobGrades(jobId),
        roles = GtCam.Services.Permission.getAvailableJobRoles(jobId),
        permissions = GtCam.Services.Permission.getAvailableJobPermissions(jobId),
        providers = GtCam.Permissions.Registry.list(),
    })
end

handlers['createZone'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'zone.create') then
        return fail(Errors.FORBIDDEN, 'Zone creation permission required.')
    end
    local res = GtCam.Services.Zone.create(payload)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['updateZone'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'zone.edit') then
        return fail(Errors.FORBIDDEN, 'Zone edit permission required.')
    end
    local valid, id = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid zone ID.') end
    local res = GtCam.Services.Zone.update(id, payload)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['deleteZone'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'zone.delete') then
        return fail(Errors.FORBIDDEN, 'Zone deletion permission required.')
    end
    local valid, id = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid zone ID.') end
    local res = GtCam.Services.Zone.delete(id)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['createFloor'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'floor.manage') then
        return fail(Errors.FORBIDDEN, 'Floor management permission required.')
    end
    local valid, zoneId = GtCam.Validation.id(payload.zoneId)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid zone ID.') end
    local res = GtCam.Services.Floor.createManual(zoneId, payload)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['updateFloor'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'floor.manage') then
        return fail(Errors.FORBIDDEN, 'Floor management permission required.')
    end
    local valid, floorId = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid floor ID.') end
    local res = GtCam.Services.Floor.update(floorId, payload)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['deleteFloor'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'floor.manage') then
        return fail(Errors.FORBIDDEN, 'Floor management permission required.')
    end
    local valid, floorId = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid floor ID.') end
    local res = GtCam.Services.Floor.delete(floorId)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['mergeFloors'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'floor.manage') then
        return fail(Errors.FORBIDDEN, 'Floor management permission required.')
    end
    local okSrc, srcId = GtCam.Validation.id(payload.sourceFloorId)
    local okDst, dstId = GtCam.Validation.id(payload.targetFloorId)
    if not okSrc or not okDst then return fail(Errors.INVALID_INPUT, 'Invalid floor IDs.') end
    local res = GtCam.Services.Floor.merge(srcId, dstId)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['registerCamera'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'camera.register') then
        return fail(Errors.FORBIDDEN, 'Camera registration permission required.')
    end
    local res = GtCam.Services.Camera.register(payload, GtCam.Constants.REGISTRATION_SOURCES.MANUAL)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['scanZoneBatch'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'zone.scan') then
        return fail(Errors.FORBIDDEN, 'Zone scan permission required.')
    end
    local valid, zoneId = GtCam.Validation.id(payload.zoneId)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid zone ID.') end
    local res = GtCam.Services.Camera.registerDiscoveredBatch(zoneId, payload.candidates)
    if res.ok and res.data.newlyRegistered > 0 then notifyClientsRefresh(src) end
    return res
end

handlers['getZonesForScan'] = function(src)
    if not Auth.hasAdminCapability(src, 'zone.scan') and not Auth.hasAdminCapability(src, 'camera.register') then
        return fail(Errors.FORBIDDEN, 'Permission required.')
    end
    return ok(GtCam.Services.Zone.getAll())
end

handlers['updateCamera'] = function(src, payload)
    local cap = payload.isCalibration and 'camera.calibrate' or 'camera.edit'
    if not Auth.hasAdminCapability(src, cap) then
        return fail(Errors.FORBIDDEN, 'Insufficient permission to modify camera.')
    end
    local valid, id = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid camera ID.') end
    local res = GtCam.Services.Camera.update(id, payload)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['deleteCamera'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'camera.delete') then
        return fail(Errors.FORBIDDEN, 'Camera deletion permission required.')
    end
    local valid, id = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid camera ID.') end
    local res = GtCam.Services.Camera.delete(id)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['createAccessRule'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'access.manage') then
        return fail(Errors.FORBIDDEN, 'Access management permission required.')
    end
    local valid, zoneId = GtCam.Validation.id(payload.zoneId)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid zone ID.') end
    local res = GtCam.Services.Permission.createRule(zoneId, payload)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['updateAccessRule'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'access.manage') then
        return fail(Errors.FORBIDDEN, 'Access management permission required.')
    end
    local valid, id = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid access rule ID.') end
    local res = GtCam.Services.Permission.updateRule(id, payload)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['deleteAccessRule'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'access.manage') then
        return fail(Errors.FORBIDDEN, 'Access management permission required.')
    end
    local valid, id = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid access rule ID.') end
    local res = GtCam.Services.Permission.deleteRule(id)
    if res.ok then notifyClientsRefresh(src) end
    return res
end

handlers['openCamera'] = function(src, payload)
    local valid, id = GtCam.Validation.id(payload.cameraId)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid camera ID.') end

    local cam = GtCam.Services.Camera.getById(id)
    if not cam then return fail(Errors.NOT_FOUND, 'Camera not found.') end
    if not cam.enabled or cam.status ~= GtCam.Constants.CAMERA_STATUS.ONLINE then
        return fail(Errors.UNAVAILABLE, 'Camera is currently unavailable.')
    end

    local canView = GtCam.Services.Permission.canAccessZone(src, cam.zoneId)
    local isCalibrationPreview = payload.preview == true and Auth.hasAdminCapability(src, 'camera.calibrate')
    if not canView and not isCalibrationPreview then
        return fail(Errors.FORBIDDEN, 'You do not have permission to view this camera.')
    end

    local zone = GtCam.Services.Zone.getById(cam.zoneId)
    local floor = GtCam.Services.Floor.getById(cam.floorId)
    if not isCalibrationPreview then
        GtCam.Services.Permission.setActiveSession(src, cam.id, cam.zoneId)
    end

    return ok({
        id = cam.id,
        name = cam.name,
        zoneId = cam.zoneId,
        zoneName = zone and zone.name or 'Unknown Zone',
        floorId = cam.floorId,
        floorName = floor and floor.name or 'Unknown Floor',
        modelName = cam.modelName,
        position = cam.position,
        rotation = cam.rotation,
        lensOffset = cam.lensOffset,
        lensClearance = cam.lensClearance or 0.16,
        rotationOffset = cam.rotationOffset,
        horizontalLimit = cam.horizontalLimit,
        verticalMin = cam.verticalMin,
        verticalMax = cam.verticalMax,
        defaultFov = cam.defaultFov,
        minZoom = cam.minZoom,
        maxZoom = cam.maxZoom,
        status = cam.status,
        preview = isCalibrationPreview,
        serverEpoch = os.time(),
        clockConfig = Config.Clock,
        mediaCapabilities = GtCam.Services.Media.getCapabilities(),
    })
end

handlers['closeCamera'] = function(src)
    GtCam.Services.Permission.clearActiveSession(src)
    GtCam.Services.Media.stopRecording(src)
    return ok({ closed = true })
end

handlers['captureScreenshot'] = function(src, payload)
    return GtCam.Services.Media.captureScreenshot(src, payload)
end

handlers['startRecording'] = function(src, payload)
    return GtCam.Services.Media.startRecording(src, payload)
end

handlers['stopRecording'] = function(src)
    return GtCam.Services.Media.stopRecording(src)
end

handlers['listMedia'] = function(src, payload)
    return GtCam.Services.Media.listForPlayer(src, payload)
end

handlers['getMediaContent'] = function(src, payload)
    local valid, id = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid media ID.') end
    return GtCam.Services.Media.getContent(src, id)
end

handlers['renameMedia'] = function(src, payload)
    if not Auth.hasAdminCapability(src, 'media.manage') then
        return fail(Errors.FORBIDDEN, 'Media management permission required.')
    end
    local valid, id = GtCam.Validation.id(payload.id)
    local okTitle, title = GtCam.Validation.string(payload.title, 1, 128)
    if not valid or not okTitle then
        return fail(Errors.INVALID_INPUT, 'Valid media ID and title are required.')
    end
    local updated = GtCam.Repositories.Media.rename(id, title)
    if not updated then return fail(Errors.NOT_FOUND, 'Media item not found.') end
    return ok({ id = id, title = title })
end

handlers['deleteMedia'] = function(src, payload)
    local valid, id = GtCam.Validation.id(payload.id)
    if not valid then return fail(Errors.INVALID_INPUT, 'Invalid media ID.') end
    return GtCam.Services.Media.delete(src, id)
end

--- Central RPC endpoint handling validated client requests.
RegisterNetEvent(GtCam.Constants.EVENTS.NET_RPC_REQUEST, function(requestId, action, payload)
    local src = source
    if type(requestId) ~= 'number' or type(action) ~= 'string' then return end

    if not GtCam.State or not GtCam.State.ready then
        TriggerClientEvent(GtCam.Constants.EVENTS.NET_RPC_RESPONSE, src, requestId, fail(Errors.DB_UNAVAILABLE, 'GT CAM is not ready yet.'))
        return
    end

    local handler = handlers[action]
    if not handler then
        TriggerClientEvent(GtCam.Constants.EVENTS.NET_RPC_RESPONSE, src, requestId, fail(Errors.INVALID_INPUT, 'Unknown action.'))
        return
    end

    local category = ACTION_CATEGORIES[action] or 'read'
    local allowed, retryAfterMs = Auth.checkRateLimit(src, category)
    if not allowed then
        TriggerClientEvent(
            GtCam.Constants.EVENTS.NET_RPC_RESPONSE,
            src,
            requestId,
            fail(
                Errors.RATE_LIMITED,
                ('Rate limit reached for %s operations. Retry in %.1fs.'):format(category, math.max(0.1, retryAfterMs / 1000.0)),
                { retryAfterMs = retryAfterMs, category = category }
            )
        )
        return
    end

    local callOk, result = pcall(handler, src, type(payload) == 'table' and payload or {})
    if not callOk then
        GtCam.Utils.log('error', 'RPC "%s" failed: %s', action, tostring(result))
        TriggerClientEvent(GtCam.Constants.EVENTS.NET_RPC_RESPONSE, src, requestId, fail(Errors.INTERNAL_ERROR, 'Internal server error.'))
        return
    end

    if requestId > 0 then
        TriggerClientEvent(GtCam.Constants.EVENTS.NET_RPC_RESPONSE, src, requestId, result)
    end
end)
