-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Nui = {
    isOpen = false,
}
GtCam.Client.Nui = Nui

local nextRequestId = 1
---@type table<integer, promise>
local pendingRpc = {}
---@type table<string, promise>
local inflightReads = {}
local refreshTimerActive = false

local COALESCE_ACTIONS = {
    getTree = true,
    getDirectory = true,
    getZonesForScan = true,
}

--- Send a typed message to the NUI frame.
---@param action string
---@param data any?
function Nui.send(action, data)
    SendNUIMessage({
        action = action,
        data = data,
    })
end

--- Perform an asynchronous RPC request to the server and wait for the validated response.
--- Coalesces identical concurrent read requests to prevent duplicate traffic.
---@param action string
---@param payload table?
---@return GtCamResult
function Nui.rpc(action, payload)
    local coalesceKey = nil
    if COALESCE_ACTIONS[action] then
        coalesceKey = action
    elseif action == 'getJobDetails' and type(payload) == 'table' and type(payload.jobId) == 'string' then
        coalesceKey = 'getJobDetails:' .. payload.jobId
    end

    if coalesceKey and inflightReads[coalesceKey] then
        return Citizen.Await(inflightReads[coalesceKey])
    end

    local reqId = nextRequestId
    nextRequestId = nextRequestId + 1
    local p = promise.new()
    pendingRpc[reqId] = p
    if coalesceKey then
        inflightReads[coalesceKey] = p
    end

    TriggerServerEvent(GtCam.Constants.EVENTS.NET_RPC_REQUEST, reqId, action, payload or {})

    SetTimeout(12000, function()
        if pendingRpc[reqId] then
            pendingRpc[reqId] = nil
            if coalesceKey and inflightReads[coalesceKey] == p then
                inflightReads[coalesceKey] = nil
            end
            p:resolve(GtCam.Utils.fail(GtCam.Constants.ERRORS.TIMEOUT, 'Request timed out. Please try again.'))
        end
    end)

    local result = Citizen.Await(p)
    if coalesceKey and inflightReads[coalesceKey] == p then
        inflightReads[coalesceKey] = nil
    end
    return result
end

--- Open the GT CAM NUI browser and fetch the player's authorized tree.
---@param options table?
function Nui.open(options)
    local treeRes = Nui.rpc('getTree', {})
    if not treeRes.ok then
        GtCam.Client.Notifications.show(treeRes.message or 'Unable to open GT CAM.', 'error')
        return
    end

    Nui.isOpen = true
    SetNuiFocus(true, true)
    Nui.send('open', {
        tree = treeRes.data,
        options = options or {},
    })
end

--- Debounced tree refresh when other admins modify resources while this player has the UI open.
function Nui.refresh()
    if not Nui.isOpen or refreshTimerActive then return end
    refreshTimerActive = true
    SetTimeout(200, function()
        refreshTimerActive = false
        if not Nui.isOpen then return end
        local treeRes = Nui.rpc('getTree', {})
        if treeRes.ok then
            Nui.send('treeUpdated', treeRes.data)
        end
    end)
end

--- Close the NUI browser and release focus cleanly.
function Nui.close()
    if not Nui.isOpen then return end
    Nui.isOpen = false
    SetNuiFocus(false, false)
    Nui.send('close', {})
end

RegisterNetEvent(GtCam.Constants.EVENTS.NET_RPC_RESPONSE, function(requestId, result)
    local p = pendingRpc[requestId]
    if not p then return end
    pendingRpc[requestId] = nil
    p:resolve(result)
end)

RegisterNetEvent(GtCam.Constants.EVENTS.NET_CLIENT_REFRESH, function()
    Nui.refresh()
end)

RegisterNUICallback('close', function(_, cb)
    Nui.close()
    cb({ ok = true })
end)

RegisterNUICallback('rpc', function(body, cb)
    if type(body) ~= 'table' or type(body.action) ~= 'string' then
        cb(GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid NUI request.'))
        return
    end
    local res = Nui.rpc(body.action, body.payload)
    cb(res)
end)

RegisterNUICallback('viewCamera', function(body, cb)
    local camId = tonumber(body and body.cameraId)
    if not camId then
        cb(GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera ID.'))
        return
    end
    Nui.close()
    local res = GtCam.Client.Camera.open(camId, body and body.preview == true)
    cb(res)
end)

RegisterNUICallback('startZoneBuilder', function(_, cb)
    Nui.close()
    GtCam.Client.ZoneBuilder.start()
    cb({ ok = true })
end)

RegisterNUICallback('startCameraAdd', function(_, cb)
    Nui.close()
    GtCam.Client.Selector.start()
    cb({ ok = true })
end)

RegisterNUICallback('scanZone', function(body, cb)
    local zoneId = tonumber(body and body.zoneId)
    if not zoneId then
        cb(GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid zone ID.'))
        return
    end
    local res = GtCam.Client.Scanner.scanZone(zoneId)
    cb(res)
end)

RegisterNUICallback('switchCamera', function(body, cb)
    local camId = tonumber(body and body.cameraId)
    if not camId then
        cb(GtCam.Utils.fail(GtCam.Constants.ERRORS.INVALID_INPUT, 'Invalid camera ID.'))
        return
    end
    local res = GtCam.Client.Camera.switchTo(camId)
    cb(res)
end)

RegisterNUICallback('closeSelector', function(_, cb)
    GtCam.Client.ViewerHud.closeSelector()
    cb({ ok = true })
end)

RegisterNUICallback('openSelector', function(_, cb)
    GtCam.Client.ViewerHud.openSelector()
    cb({ ok = true })
end)
