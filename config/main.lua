-- GT CAM
-- Copyright (c) 2026 GT

Config = Config or {}

--- Framework selection: 'auto', 'qbox', or 'qbcore'.
--- When 'auto' is selected, qbx_core is checked before qb-core because Qbox exposes a qb-core compatibility bridge.
Config.Framework = 'auto'

--- Priority order used when Config.Framework is 'auto' and multiple frameworks are detected.
Config.FrameworkPriority = { 'qbox', 'qbcore' }

--- Notification adapter: 'auto', 'ox_lib', 'framework', or 'chat'.
Config.Notifications = 'auto'

--- Automatically run non-destructive schema migration SQL on startup if tables do not exist.
--- Set to false if you prefer applying database/migrations/001_initial.sql manually.
Config.AutoMigrate = true

--- Camera viewing defaults and safety limits.
Config.Viewing = {
    defaultFov = 60.0,
    minZoom = 1.0,
    maxZoom = 3.0,
    zoomStep = 0.25,
    zoomSmoothing = 10.0,
    rotationSmoothing = 12.0,
    horizontalSensitivity = 110.0,
    verticalSensitivity = 80.0,
    revalidationIntervalMs = 15000,
    streamingFocusTimeoutMs = 5000,
    loadSceneRadius = 60.0,
}

--- Manual camera selection (raycast/laser) settings.
Config.Selection = {
    maxDistance = 45.0,
    raycastFlags = 16, -- Objects only (world props and map objects)
    laserColor = { r = 56, g = 189, b = 248, a = 220 },
    highlightColor = { r = 34, g = 197, b = 94, a = 210 },
}

--- Zone creation and geometry limits.
Config.Zones = {
    minPoints = 3,
    maxPoints = 32,
    minVerticalHeight = 2.0,
    maxVerticalHeight = 200.0,
    maxZoneRadius = 350.0,
    defaultHeight = 12.0,
    minPointDistance = 0.75,
}

--- Zone discovery scan settings.
Config.Discovery = {
    duplicatePositionTolerance = 0.65,
    duplicateHeadingTolerance = 12.0,
    maxObjectsPerBatch = 150,
    scanCooldownMs = 1500,
}

--- Per-category token-bucket rate limits (per player).
--- maxBurst: immediate requests allowed back-to-back without throttling.
--- refillPerSec: sustained tokens replenished per second.
Config.RateLimits = {
    read = { maxBurst = 12, refillPerSec = 6 },
    registry = { maxBurst = 10, refillPerSec = 4 },
    write = { maxBurst = 6, refillPerSec = 2 },
    zone = { maxBurst = 6, refillPerSec = 2 },
    floor = { maxBurst = 6, refillPerSec = 2 },
    scan = { maxBurst = 2, refillPerSec = 0.5 },
    view = { maxBurst = 5, refillPerSec = 2 },
    capture = { maxBurst = 3, refillPerSec = 1 },
    media = { maxBurst = 10, refillPerSec = 4 },
}

--- Cache lifetimes in milliseconds.
Config.Cache = {
    jobsTtlMs = 30000,
    permissionTtlMs = 10000,
    maxPermissionEntries = 2048,
}

--- Resource logging verbosity: 'error', 'warn', 'info', 'debug'.
Config.LogLevel = 'info'
