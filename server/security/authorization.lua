-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}
GtCam.Security = GtCam.Security or {}

local Auth = {}
GtCam.Security.Authorization = Auth

local DEFAULT_BUCKET = { maxBurst = 8, refillPerSec = 3 }
local STALE_ENTRY_MS = 120000
local lastSweepAt = 0

---@type table<integer, table<string, { tokens: number, lastRefill: integer }>>
local rateBuckets = {}

--- Check whether a player has a specific administrative capability.
--- Deny-by-default: requires master ACE, capability ACE, or configured framework permission group.
---@param source integer
---@param capability string?
---@return boolean
function Auth.hasAdminCapability(source, capability)
    if not source or source <= 0 then return false end

    local cfg = Config.AdminPermissions
    if not cfg then return false end

    if cfg.masterAce and IsPlayerAceAllowed(source, cfg.masterAce) then
        return true
    end

    if capability and cfg.capabilities and cfg.capabilities[capability] then
        if IsPlayerAceAllowed(source, cfg.capabilities[capability]) then
            return true
        end
    end

    if type(cfg.frameworkGroups) == 'table' and GtCam.Framework.isReady() then
        for i = 1, #cfg.frameworkGroups do
            if GtCam.Framework.hasPermission(source, cfg.frameworkGroups[i]) then
                return true
            end
        end
    end

    return false
end

--- Check whether a player holds any administrative capability (used to expose UI controls).
---@param source integer
---@return table<string, boolean>
function Auth.getCapabilities(source)
    local result = {}
    local caps = Config.AdminPermissions and Config.AdminPermissions.capabilities or {}
    for capName in pairs(caps) do
        result[capName] = Auth.hasAdminCapability(source, capName)
    end
    return result
end

--- Return true if the player has at least one admin capability.
---@param source integer
---@return boolean
function Auth.isAnyAdmin(source)
    local caps = Auth.getCapabilities(source)
    for _, allowed in pairs(caps) do
        if allowed then return true end
    end
    return false
end

--- Periodically prune stale token buckets so memory stays bounded.
---@param now integer
local function sweepStaleBuckets(now)
    if (now - lastSweepAt) < 60000 then return end
    lastSweepAt = now

    for src, buckets in pairs(rateBuckets) do
        local hasActive = false
        for name, entry in pairs(buckets) do
            if (now - entry.lastRefill) > STALE_ENTRY_MS then
                buckets[name] = nil
            else
                hasActive = true
            end
        end
        if not hasActive then
            rateBuckets[src] = nil
        end
    end
end

--- Enforce a per-player per-category token-bucket rate limit.
--- Allows normal interactive bursts while preventing sustained spam or floods.
---@param source integer
---@param category string
---@return boolean allowed
---@return integer retryAfterMs
function Auth.checkRateLimit(source, category)
    if not source or source <= 0 then return false, 0 end

    local now = GetGameTimer()
    sweepStaleBuckets(now)

    local policy = (Config.RateLimits and Config.RateLimits[category]) or DEFAULT_BUCKET
    local maxBurst = math.max(1, tonumber(policy.maxBurst) or DEFAULT_BUCKET.maxBurst)
    local refillPerSec = math.max(0.1, tonumber(policy.refillPerSec) or DEFAULT_BUCKET.refillPerSec)

    local playerBuckets = rateBuckets[source]
    if not playerBuckets then
        playerBuckets = {}
        rateBuckets[source] = playerBuckets
    end

    local entry = playerBuckets[category]
    if not entry then
        playerBuckets[category] = {
            tokens = maxBurst - 1,
            lastRefill = now,
        }
        return true, 0
    end

    local elapsedSec = math.max(0, now - entry.lastRefill) / 1000.0
    local refilled = math.min(maxBurst, entry.tokens + (elapsedSec * refillPerSec))
    entry.lastRefill = now

    if refilled < 1.0 then
        entry.tokens = refilled
        local waitMs = math.ceil(((1.0 - refilled) / refillPerSec) * 1000.0)
        return false, waitMs
    end

    entry.tokens = refilled - 1.0
    return true, 0
end

--- Clear rate-limit tracking when a player disconnects.
AddEventHandler('playerDropped', function()
    rateBuckets[source] = nil
end)
