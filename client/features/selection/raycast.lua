-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Raycast = {}
GtCam.Client.Raycast = Raycast

--- Convert Euler camera rotation (degrees) into a normalized world forward vector.
---@param rot vector3
---@return vector3
function Raycast.rotationToDirection(rot)
    local rx = math.rad(rot.x)
    local rz = math.rad(rot.z)
    local absCosX = math.abs(math.cos(rx))
    return vector3(-math.sin(rz) * absCosX, math.cos(rz) * absCosX, math.sin(rx))
end

--- Perform a line-of-sight raycast from the active gameplay camera.
---@param maxDistance number?
---@param flags integer?
---@return boolean hit
---@return vector3 endCoords
---@return integer entityHit
---@return vector3 camCoords
function Raycast.fromCamera(maxDistance, flags)
    local dist = maxDistance or Config.Selection.maxDistance or 45.0
    local camCoords = GetGameplayCamCoord()
    local camRot = GetGameplayCamRot(2)
    local dir = Raycast.rotationToDirection(camRot)
    local dest = camCoords + (dir * dist)
    local ped = PlayerPedId()

    local handle = StartExpensiveSynchronousShapeTestLosProbe(
        camCoords.x, camCoords.y, camCoords.z,
        dest.x, dest.y, dest.z,
        flags or Config.Selection.raycastFlags or 16,
        ped,
        0
    )
    local _, hit, endCoords, _, entityHit = GetShapeTestResult(handle)
    return hit == 1 or hit == true, endCoords, entityHit or 0, camCoords
end
