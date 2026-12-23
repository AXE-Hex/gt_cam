-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Builder = {
    active = false,
}
GtCam.Client.ZoneBuilder = Builder

---@type GtCamVector2[]
local points = {}
local minZ = 0.0
local maxZ = 12.0
local groundZ = 0.0

--- Stop the zone builder and clear draft points.
function Builder.stop()
    Builder.active = false
    points = {}
end

--- Open the NUI creation modal pre-filled with the captured polygon and elevations.
local function finishZone()
    local ok, err = GtCam.Validation.zoneGeometry(points, minZ, maxZ)
    if not ok then
        GtCam.Client.Notifications.show(err or 'Invalid zone geometry.', 'error')
        return
    end

    local captured = {
        polygon = GtCam.Utils.deepCopy(points),
        minZ = GtCam.Utils.round(minZ, 2),
        maxZ = GtCam.Utils.round(maxZ, 2),
        groundZ = GtCam.Utils.round(groundZ, 2),
    }
    Builder.stop()
    GtCam.Client.Nui.open({
        mode = 'createZone',
        zoneDraft = captured,
    })
end

--- Start interactive 3D polygon zone creation.
function Builder.start()
    if Builder.active then return end
    if GtCam.Client.Selector and GtCam.Client.Selector.active then
        GtCam.Client.Selector.stop()
    end

    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    points = {}
    groundZ = coords.z
    minZ = coords.z - 2.0
    maxZ = coords.z + (Config.Zones.defaultHeight or 12.0)
    Builder.active = true

    GtCam.Client.Notifications.show('Zone builder started. [E] Add Point, [Z] Undo, [Up/Down] MaxZ, [PgUp/PgDn] MinZ, [Enter] Confirm, [Backspace] Cancel.', 'info')

    CreateThread(function()
        while Builder.active do
            Wait(0)
            local pCoords = GetEntityCoords(PlayerPedId())
            GtCam.Client.ZoneRenderer.drawZone(points, minZ, maxZ)

            DrawMarker(
                28,
                pCoords.x, pCoords.y, pCoords.z - 0.85,
                0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                0.22, 0.22, 0.22,
                250, 204, 21, 200,
                false, false, 2, false, nil, nil, false
            )

            GtCam.Client.Notifications.drawHint(
                ('Points: %d/%d | Z: %.1f to %.1f (Ground: %.1f)~n~[E] Add | [Z] Undo | [Up/Dn] Top | [PgUp/Dn] Base | [G] Ground | [ENTER] Save | [BACK] Cancel')
                    :format(#points, Config.Zones.maxPoints, minZ, maxZ, groundZ)
            )

            if IsControlJustReleased(0, 38) then -- E: add point
                if #points >= Config.Zones.maxPoints then
                    GtCam.Client.Notifications.show('Maximum polygon point limit reached.', 'warning')
                else
                    points[#points + 1] = {
                        x = GtCam.Utils.round(pCoords.x, 2),
                        y = GtCam.Utils.round(pCoords.y, 2),
                    }
                    GtCam.Client.Notifications.show(('Added point %d.'):format(#points), 'info')
                end
            elseif IsControlJustReleased(0, 20) then -- Z: undo last point
                if #points > 0 then
                    points[#points] = nil
                    GtCam.Client.Notifications.show('Removed last point.', 'info')
                end
            elseif IsControlPressed(0, 172) then -- Arrow Up: raise maxZ
                maxZ = maxZ + 0.2
            elseif IsControlPressed(0, 173) then -- Arrow Down: lower maxZ
                maxZ = math.max(minZ + Config.Zones.minVerticalHeight, maxZ - 0.2)
            elseif IsControlPressed(0, 10) then -- Page Up: raise minZ
                minZ = math.min(maxZ - Config.Zones.minVerticalHeight, minZ + 0.2)
            elseif IsControlPressed(0, 11) then -- Page Down: lower minZ
                minZ = minZ - 0.2
            elseif IsControlJustReleased(0, 47) then -- G: set groundZ to current position
                groundZ = pCoords.z
                GtCam.Client.Notifications.show(('Ground reference set to %.2fm.'):format(groundZ), 'info')
            elseif IsControlJustReleased(0, 191) then -- Enter: finish
                finishZone()
                break
            elseif IsControlJustReleased(0, 177) or IsControlJustReleased(0, 194) then -- Cancel
                Builder.stop()
                GtCam.Client.Notifications.show('Zone builder cancelled.', 'info')
                break
            end
        end
    end)
end
