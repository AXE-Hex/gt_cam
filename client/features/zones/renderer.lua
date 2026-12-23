-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Client = GtCam.Client or {}

local Renderer = {}
GtCam.Client.ZoneRenderer = Renderer

--- Draw polygon perimeter and vertical boundary walls for a zone draft.
---@param points GtCamVector2[]
---@param minZ number
---@param maxZ number
function Renderer.drawZone(points, minZ, maxZ)
    local count = #points
    if count == 0 then return end

    for i = 1, count do
        local p = points[i]
        -- Vertical pillar
        DrawLine(p.x, p.y, minZ, p.x, p.y, maxZ, 56, 189, 248, 220)
        DrawMarker(28, p.x, p.y, minZ, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.16, 0.16, 0.16, 56, 189, 248, 210, false, false, 2, false, nil, nil, false)
        DrawMarker(28, p.x, p.y, maxZ, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.16, 0.16, 0.16, 34, 197, 94, 210, false, false, 2, false, nil, nil, false)

        if count >= 2 then
            local nextPt = points[(i % count) + 1]
            if i < count or count >= 3 then
                DrawLine(p.x, p.y, minZ, nextPt.x, nextPt.y, minZ, 56, 189, 248, 200)
                DrawLine(p.x, p.y, maxZ, nextPt.x, nextPt.y, maxZ, 34, 197, 94, 200)
            end
        end
    end
end
