-- GT CAM
-- Copyright (c) 2026 GT

Config = Config or {}

--- Automatic floor classification settings.
Config.Floors = {
    --- Typical floor-to-floor vertical height in meters.
    defaultFloorHeight = 4.0,

    --- Maximum Z distance between cameras to remain in the same vertical cluster.
    clusterThreshold = 2.6,

    --- Tolerance around an existing floor's elevation bounds when matching discovered cameras.
    existingFloorMargin = 0.75,

    --- Distance from a floor center beyond which automatic classification is flagged for manual review.
    reviewThreshold = 1.65,

    --- Naming templates keyed by floor index relative to the ground-floor reference elevation.
    groundFloorName = 'Ground Floor',
    upperFloorFormat = 'Floor %d',
    basementFloorFormat = 'Basement %d',
    reviewFloorName = 'Unclassified (Review)',
}
