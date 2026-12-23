-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Calibration = {}
GtCam.Client.Calibration = Calibration

--- Compute the world-space clipped-safe camera origin, pivot, and default viewing rotation.
--- Origin = World Lens Position + Normalized World Forward Vector * Lens Clearance.
---@param camData table
---@return GtCamVector3 worldPos
---@return GtCamRotation defaultRot
---@return GtCamVector3 baseLensPos
---@return number clearance
function Calibration.computeLensTransform(camData)
    local baseLensPos = GtCam.Geometry.localToWorld(
        camData.position,
        camData.rotation,
        camData.lensOffset or { x = 0.0, y = 0.0, z = 0.0 }
    )
    local defaultRot = GtCam.Geometry.computeLensRotation(
        camData.rotation,
        camData.rotationOffset or { pitch = 0.0, roll = 0.0, yaw = 0.0 }
    )
    local clearance = GtCam.Utils.clamp(tonumber(camData.lensClearance) or 0.16, 0.05, 0.35)
    local worldPos = GtCam.Geometry.applyLensClearance(baseLensPos, defaultRot, clearance)
    return worldPos, defaultRot, baseLensPos, clearance
end
