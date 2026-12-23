-- GT CAM
-- Copyright (c) 2026 GT

Config = Config or {}

--- Administrative authorization configuration.
--- Administrative capabilities are completely separate from camera viewing access.
--- Deny-by-default: players must satisfy at least one configured ACE or framework permission.
Config.AdminPermissions = {
    --- Global ACE permission granting all administrative capabilities.
    masterAce = 'gt_cam.admin',

    --- Framework permission groups accepted as administrators (checked via framework HasPermission).
    --- Empty by default to avoid granting unintended access; configure explicitly if desired.
    frameworkGroups = { 'admin', 'god' },

    --- Per-capability ACE permissions.
    capabilities = {
        ['camera.register'] = 'gt_cam.camera.register',
        ['camera.edit'] = 'gt_cam.camera.edit',
        ['camera.delete'] = 'gt_cam.camera.delete',
        ['camera.calibrate'] = 'gt_cam.camera.calibrate',
        ['zone.create'] = 'gt_cam.zone.create',
        ['zone.edit'] = 'gt_cam.zone.edit',
        ['zone.delete'] = 'gt_cam.zone.delete',
        ['zone.scan'] = 'gt_cam.zone.scan',
        ['floor.manage'] = 'gt_cam.floor.manage',
        ['access.manage'] = 'gt_cam.access.manage',
        ['media.capture'] = 'gt_cam.media.capture',
        ['media.record'] = 'gt_cam.media.record',
        ['media.view_screenshots'] = 'gt_cam.media.view_screenshots',
        ['media.view_recordings'] = 'gt_cam.media.view_recordings',
        ['media.delete'] = 'gt_cam.media.delete',
        ['media.manage'] = 'gt_cam.media.manage',
    },
}

--- Trusted server resources allowed to register external permission providers.
--- Add resource names explicitly (e.g. ['gt_jobs'] = true).
Config.TrustedPermissionProviders = {}

--- Trusted server resources allowed to invoke privileged integration exports
--- (e.g. setting temporary camera status). Add resource names explicitly.
Config.TrustedIntegrationResources = {}
