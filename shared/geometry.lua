-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Geometry = {}

local EPSILON = 1e-6

--- Test whether a 2D point lies inside a polygon using ray casting.
---@param point GtCamVector2
---@param polygon GtCamVector2[]
---@return boolean
function GtCam.Geometry.pointInPolygon(point, polygon)
    local count = #polygon
    if count < 3 then return false end

    local inside = false
    local px, py = point.x, point.y
    local j = count

    for i = 1, count do
        local xi, yi = polygon[i].x, polygon[i].y
        local xj, yj = polygon[j].x, polygon[j].y
        local intersects = ((yi > py) ~= (yj > py))
            and (px < (xj - xi) * (py - yi) / ((yj - yi) + EPSILON) + xi)
        if intersects then
            inside = not inside
        end
        j = i
    end

    return inside
end

--- Test whether a 3D point lies within a zone's horizontal polygon and vertical bounds.
---@param point GtCamVector3
---@param polygon GtCamVector2[]
---@param minZ number
---@param maxZ number
---@return boolean
function GtCam.Geometry.pointInZone(point, polygon, minZ, maxZ)
    if point.z < minZ or point.z > maxZ then
        return false
    end
    return GtCam.Geometry.pointInPolygon(point, polygon)
end

--- Compute orientation of ordered triplet (p, q, r): 0 colinear, 1 clockwise, 2 counterclockwise.
---@param p GtCamVector2
---@param q GtCamVector2
---@param r GtCamVector2
---@return integer
local function orientation(p, q, r)
    local val = (q.y - p.y) * (r.x - q.x) - (q.x - p.x) * (r.y - q.y)
    if math.abs(val) < EPSILON then return 0 end
    return val > 0 and 1 or 2
end

--- Check if point q lies on segment pr assuming colinearity.
---@param p GtCamVector2
---@param q GtCamVector2
---@param r GtCamVector2
---@return boolean
local function onSegment(p, q, r)
    return q.x <= math.max(p.x, r.x) + EPSILON
        and q.x >= math.min(p.x, r.x) - EPSILON
        and q.y <= math.max(p.y, r.y) + EPSILON
        and q.y >= math.min(p.y, r.y) - EPSILON
end

--- Test whether two 2D line segments intersect (excluding shared endpoints when strict).
---@param a1 GtCamVector2
---@param a2 GtCamVector2
---@param b1 GtCamVector2
---@param b2 GtCamVector2
---@return boolean
function GtCam.Geometry.segmentsIntersect(a1, a2, b1, b2)
    local o1 = orientation(a1, a2, b1)
    local o2 = orientation(a1, a2, b2)
    local o3 = orientation(b1, b2, a1)
    local o4 = orientation(b1, b2, a2)

    if o1 ~= o2 and o3 ~= o4 then
        return true
    end

    if o1 == 0 and onSegment(a1, b1, a2) then return true end
    if o2 == 0 and onSegment(a1, b2, a2) then return true end
    if o3 == 0 and onSegment(b1, a1, b2) then return true end
    if o4 == 0 and onSegment(b1, a2, b2) then return true end

    return false
end

--- Detect self-intersection in a simple closed polygon.
---@param polygon GtCamVector2[]
---@return boolean
function GtCam.Geometry.hasSelfIntersection(polygon)
    local count = #polygon
    if count < 4 then return false end

    for i = 1, count do
        local iNext = (i % count) + 1
        local a1, a2 = polygon[i], polygon[iNext]

        for j = i + 2, count do
            local jNext = (j % count) + 1
            -- Skip adjacent edges sharing a vertex
            if i ~= jNext then
                local b1, b2 = polygon[j], polygon[jNext]
                if GtCam.Geometry.segmentsIntersect(a1, a2, b1, b2) then
                    return true
                end
            end
        end
    end

    return false
end

--- Compute the signed area of a 2D polygon using the shoelace formula.
---@param polygon GtCamVector2[]
---@return number
function GtCam.Geometry.polygonArea(polygon)
    local count = #polygon
    if count < 3 then return 0.0 end

    local sum = 0.0
    local j = count
    for i = 1, count do
        sum = sum + (polygon[j].x * polygon[i].y - polygon[i].x * polygon[j].y)
        j = i
    end
    return sum * 0.5
end

--- Compute the approximate centroid and max radius of a 2D polygon.
---@param polygon GtCamVector2[]
---@return GtCamVector2 center
---@return number maxRadius
function GtCam.Geometry.polygonBounds(polygon)
    local count = #polygon
    if count == 0 then
        return { x = 0.0, y = 0.0 }, 0.0
    end

    local sumX, sumY = 0.0, 0.0
    for i = 1, count do
        sumX = sumX + polygon[i].x
        sumY = sumY + polygon[i].y
    end

    local cx, cy = sumX / count, sumY / count
    local maxRadius = 0.0
    for i = 1, count do
        local dx = polygon[i].x - cx
        local dy = polygon[i].y - cy
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist > maxRadius then maxRadius = dist end
    end

    return { x = cx, y = cy }, maxRadius
end

--- Compute Euclidean 3D distance between two positions.
---@param a GtCamVector3
---@param b GtCamVector3
---@return number
function GtCam.Geometry.distance3D(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    local dz = a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- Transform a model-local offset vector into world coordinates using GTA ZXY Euler rotation (order 2).
--- Matches GetOffsetFromEntityInWorldCoords behavior without requiring a live entity handle.
---@param origin GtCamVector3
---@param entityRot GtCamRotation
---@param localOffset GtCamVector3
---@return GtCamVector3
function GtCam.Geometry.localToWorld(origin, entityRot, localOffset)
    local rx = math.rad(entityRot.pitch or 0.0)
    local ry = math.rad(entityRot.roll or 0.0)
    local rz = math.rad(entityRot.yaw or 0.0)

    local cx, sx = math.cos(rx), math.sin(rx)
    local cy, sy = math.cos(ry), math.sin(ry)
    local cz, sz = math.cos(rz), math.sin(rz)

    local lx, ly, lz = localOffset.x or 0.0, localOffset.y or 0.0, localOffset.z or 0.0

    -- Basis vectors for GTA Euler order Z-X-Y (yaw, pitch, roll)
    local rightX = cz * cy - sz * sx * sy
    local rightY = sz * cy + cz * sx * sy
    local rightZ = -cx * sy

    local fwdX = -sz * cx
    local fwdY = cz * cx
    local fwdZ = sx

    local upX = cz * sy + sz * sx * cy
    local upY = sz * sy - cz * sx * cy
    local upZ = cx * cy

    return {
        x = origin.x + rightX * lx + fwdX * ly + upX * lz,
        y = origin.y + rightY * lx + fwdY * ly + upY * lz,
        z = origin.z + rightZ * lx + fwdZ * ly + upZ * lz,
    }
end

--- Compute the world-space default viewing rotation for a camera from object rotation and model offset.
---@param entityRot GtCamRotation
---@param rotOffset GtCamRotation
---@return GtCamRotation
function GtCam.Geometry.computeLensRotation(entityRot, rotOffset)
    return {
        pitch = GtCam.Utils.clamp((entityRot.pitch or 0.0) + (rotOffset.pitch or 0.0), -89.0, 89.0),
        roll = GtCam.Utils.normalizeAngle((entityRot.roll or 0.0) + (rotOffset.roll or 0.0)),
        yaw = GtCam.Utils.normalizeAngle((entityRot.yaw or 0.0) + (rotOffset.yaw or 0.0)),
    }
end

--- Convert a GTA Euler camera rotation (pitch, roll, yaw in degrees) into a normalized world forward vector.
---@param rot GtCamRotation
---@return GtCamVector3
function GtCam.Geometry.rotationToForward(rot)
    local pitch = math.rad(rot.pitch or 0.0)
    local yaw = math.rad(rot.yaw or 0.0)
    local cosPitch = math.abs(math.cos(pitch))
    return {
        x = -math.sin(yaw) * cosPitch,
        y = math.cos(yaw) * cosPitch,
        z = math.sin(pitch),
    }
end

--- Compute the clipped-safe camera origin in front of the physical lens:
--- Origin = World Lens Position + Normalized World Forward Vector * Lens Clearance.
---@param baseLensPos GtCamVector3
---@param lensRot GtCamRotation
---@param clearance number?
---@return GtCamVector3
function GtCam.Geometry.applyLensClearance(baseLensPos, lensRot, clearance)
    local safeClearance = GtCam.Utils.clamp(tonumber(clearance) or 0.14, 0.05, 0.35)
    local fwd = GtCam.Geometry.rotationToForward(lensRot)
    return {
        x = baseLensPos.x + fwd.x * safeClearance,
        y = baseLensPos.y + fwd.y * safeClearance,
        z = baseLensPos.z + fwd.z * safeClearance,
    }
end
