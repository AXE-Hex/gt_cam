-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Selector = {
    active = false,
}
GtCam.Client.Selector = Selector

local selectedEntity = 0
local selectedCandidate = nil

--- Stop laser selection mode and restore state.
function Selector.stop()
    if not Selector.active then return end
    Selector.active = false
    selectedEntity = 0
    selectedCandidate = nil
end

--- Submit the selected camera entity to the NUI registration dialog.
---@param candidate table
local function openRegistrationPrompt(candidate)
    Selector.stop()
    local zonesRes = GtCam.Client.Nui.rpc('getZonesForScan', {})
    if not zonesRes.ok then
        GtCam.Client.Notifications.show(zonesRes.message or 'Unable to fetch zones.', 'error')
        return
    end
    GtCam.Client.Nui.open({
        mode = 'registerCamera',
        candidate = candidate,
        zones = zonesRes.data,
    })
end

--- Start laser-style manual camera selection mode.
function Selector.start()
    if Selector.active then return end
    if GtCam.Client.ZoneBuilder and GtCam.Client.ZoneBuilder.active then
        GtCam.Client.ZoneBuilder.stop()
    end
    if GtCam.Client.Camera and GtCam.Client.Camera.isViewing() then
        GtCam.Client.Camera.close()
    end

    Selector.active = true
    GtCam.Client.Notifications.show('Camera selection active. Aim at a CCTV camera and press [E] to select, [BACKSPACE] to cancel.', 'info')

    CreateThread(function()
        local laser = Config.Selection.laserColor
        local hl = Config.Selection.highlightColor

        while Selector.active do
            Wait(0)
            local hit, endCoords, entity, camCoords = GtCam.Client.Raycast.fromCamera()
            local isCam = false
            local modelDef = nil

            if hit and entity ~= 0 and DoesEntityExist(entity) then
                local hash = GetEntityModel(entity)
                modelDef = GtCam.Utils.getCameraModel(hash)
                if modelDef then
                    isCam = true
                    selectedEntity = entity
                end
            else
                selectedEntity = 0
            end

            local lineColor = isCam and hl or laser
            DrawLine(
                camCoords.x, camCoords.y, camCoords.z - 0.08,
                endCoords.x, endCoords.y, endCoords.z,
                lineColor.r, lineColor.g, lineColor.b, lineColor.a
            )

            DrawMarker(
                28,
                endCoords.x, endCoords.y, endCoords.z,
                0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                0.08, 0.08, 0.08,
                lineColor.r, lineColor.g, lineColor.b, lineColor.a,
                false, false, 2, false, nil, nil, false
            )

            if isCam and modelDef then
                local pos = GetEntityCoords(selectedEntity)
                local rot = GetEntityRotation(selectedEntity, 2)
                local interiorId = GetInteriorFromEntity(selectedEntity)
                GtCam.Client.Notifications.drawHint(
                    ('~g~%s~s~ (%s)~n~Press ~INPUT_PICKUP~ [E] to register  |  ~INPUT_CELLPHONE_CANCEL~ Cancel'):format(modelDef.label, modelDef.model)
                )

                if IsControlJustReleased(0, 38) then -- E
                    selectedCandidate = {
                        modelName = modelDef.model,
                        modelLabel = modelDef.label,
                        modelHash = modelDef.hash,
                        position = { x = GtCam.Utils.round(pos.x, 3), y = GtCam.Utils.round(pos.y, 3), z = GtCam.Utils.round(pos.z, 3) },
                        rotation = { pitch = GtCam.Utils.round(rot.x, 2), roll = GtCam.Utils.round(rot.y, 2), yaw = GtCam.Utils.round(rot.z, 2) },
                        interiorId = interiorId or 0,
                        lensOffset = modelDef.lensOffset,
                        rotationOffset = modelDef.rotationOffset,
                        horizontalLimit = modelDef.horizontalLimit,
                        verticalMin = modelDef.verticalMin,
                        verticalMax = modelDef.verticalMax,
                        defaultFov = modelDef.defaultFov,
                        minZoom = modelDef.minZoom,
                        maxZoom = modelDef.maxZoom,
                    }
                    openRegistrationPrompt(selectedCandidate)
                    break
                end
            else
                GtCam.Client.Notifications.drawHint('Aim at a registered CCTV prop  |  ~INPUT_CELLPHONE_CANCEL~ Cancel')
            end

            if IsControlJustReleased(0, 177) or IsControlJustReleased(0, 194) then -- ESC / Backspace
                Selector.stop()
                GtCam.Client.Notifications.show('Camera selection cancelled.', 'info')
                break
            end
        end
    end)
end
