-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Scanner = {}
GtCam.Client.Scanner = Scanner

--- Scan currently streamed world objects inside the given zone and submit candidates to the server.
--- Note: FiveM streams objects and MLO interiors dynamically around the player. Run additional scans
--- after moving through unstreamed floors or wings to improve coverage.
---@param zoneId integer
---@return GtCamResult
function Scanner.scanZone(zoneId)
    local zonesRes = GtCam.Client.Nui.rpc('getZonesForScan', {})
    if not zonesRes.ok then
        return zonesRes
    end

    local targetZone = nil
    for i = 1, #zonesRes.data do
        if zonesRes.data[i].id == zoneId then
            targetZone = zonesRes.data[i]
            break
        end
    end

    if not targetZone then
        return GtCam.Utils.fail(GtCam.Constants.ERRORS.NOT_FOUND, 'Zone not found.')
    end

    local objects = GetGamePool('CObject')
    local candidates = {}
    local maxBatch = Config.Discovery.maxObjectsPerBatch or 150

    for i = 1, #objects do
        local entity = objects[i]
        if DoesEntityExist(entity) then
            local hash = GetEntityModel(entity)
            local modelDef = GtCam.Utils.getCameraModel(hash)
            if modelDef then
                local coords = GetEntityCoords(entity)
                local pos = { x = coords.x, y = coords.y, z = coords.z }
                if GtCam.Geometry.pointInZone(pos, targetZone.polygon, targetZone.minZ, targetZone.maxZ) then
                    local rot = GetEntityRotation(entity, 2)
                    local interiorId = GetInteriorFromEntity(entity)
                    candidates[#candidates + 1] = {
                        modelName = modelDef.model,
                        modelHash = hash,
                        position = { x = GtCam.Utils.round(pos.x, 3), y = GtCam.Utils.round(pos.y, 3), z = GtCam.Utils.round(pos.z, 3) },
                        rotation = { pitch = GtCam.Utils.round(rot.x, 2), roll = GtCam.Utils.round(rot.y, 2), yaw = GtCam.Utils.round(rot.z, 2) },
                        interiorId = interiorId or 0,
                    }
                    if #candidates >= maxBatch then
                        break
                    end
                end
            end
        end
    end

    local submitRes = GtCam.Client.Nui.rpc('scanZoneBatch', {
        zoneId = zoneId,
        candidates = candidates,
    })

    if submitRes.ok then
        local s = submitRes.data
        s.streamedObjectsChecked = #objects
        s.candidatesFound = #candidates
        s.coverageNote = 'Only currently streamed objects were inspected. Move through other floors or interiors and rescan for full coverage.'
        GtCam.Client.Notifications.show(
            ('Scan complete: %d new, %d existing, %d need floor review.'):format(s.newlyRegistered, s.alreadyRegistered, s.needsReview),
            'success'
        )
    else
        GtCam.Client.Notifications.show(submitRes.message or 'Zone scan failed.', 'error')
    end

    return submitRes
end

--- Scan the zone the player is currently standing inside, or accept an explicit zoneId.
---@param zoneIdArg any?
function Scanner.scanByCommand(zoneIdArg)
    local explicitId = tonumber(zoneIdArg)
    if explicitId then
        Scanner.scanZone(explicitId)
        return
    end

    local zonesRes = GtCam.Client.Nui.rpc('getZonesForScan', {})
    if not zonesRes.ok then
        GtCam.Client.Notifications.show(zonesRes.message or 'Unable to fetch zones.', 'error')
        return
    end

    local coords = GetEntityCoords(PlayerPedId())
    local pos = { x = coords.x, y = coords.y, z = coords.z }
    for i = 1, #zonesRes.data do
        local z = zonesRes.data[i]
        if GtCam.Geometry.pointInZone(pos, z.polygon, z.minZ, z.maxZ) then
            Scanner.scanZone(z.id)
            return
        end
    end

    GtCam.Client.Notifications.show('Stand inside a zone or specify a zone ID: /cam_scan <zoneId>.', 'warning')
end
