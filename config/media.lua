-- GT CAM
-- Copyright (c) 2026 GT

Config = Config or {}

--- Real-world HUD clock configuration.
Config.Clock = {
    --- Date display format: 'YYYY-MM-DD', 'DD/MM/YYYY', or 'MM/DD/YYYY'.
    dateFormat = 'YYYY-MM-DD',
    --- true for 24-hour clock, false for 12-hour clock with AM/PM.
    use24Hour = true,
    --- Display label for server-authoritative UTC offset (e.g. 'UTC', 'SERVER').
    timezoneLabel = 'SERVER',
}

--- Viewing HUD and media capture keybinds (FiveM control/key names).
Config.Controls = {
    screenshotKey = 'F6',
    recordKey = 'F7',
    toggleHudKey = 'H',
    selectorKey = 'TAB',
    screenshotControl = 167, -- F6
    recordControl = 168,     -- F7
    toggleHudControl = 74,   -- H
    selectorControl = 37,    -- TAB
}

--- Screenshot and video recording configuration.
Config.Media = {
    --- Capture provider resource name ('auto' checks 'screencapture').
    provider = 'auto',

    --- Screenshot settings (real game-view capture via screencapture).
    screenshot = {
        encoding = 'webp', -- 'webp', 'jpg', or 'png'
        maxWidth = 1280,
        maxHeight = 720,
        maxBytes = 5 * 1024 * 1024,
        cooldownMs = 1500,
        cleanCapture = true, -- Temporarily hide viewing control guide during capture
    },

    --- Video recording settings (uses experimental WebM/VP9 capture from screencapture).
    recording = {
        enabled = true,
        maxDurationSec = 300, -- 5 minutes
        maxWidth = 1280,
        maxHeight = 720,
        targetFps = 24,
        format = 'webm',
        maxBytes = 80 * 1024 * 1024,
        audioEnabled = false,
        maxConcurrentGlobal = 4,
    },

    --- Local server storage limits (inside gt_cam/media_data).
    storage = {
        folder = 'media_data',
        maxTotalBytes = 512 * 1024 * 1024, -- 512 MB soft quota
        pageSize = 24,
        retentionDays = 30,
    },
}
