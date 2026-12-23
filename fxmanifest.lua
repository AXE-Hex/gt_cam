-- GT CAM
-- Copyright (c) 2026 GT

fx_version 'cerulean'
game 'gta5'

name 'gt_cam'
author 'GT'
version '0.1.0'
description 'Reusable CCTV camera management infrastructure for FiveM'

dependencies {
    '/onesync',
    'oxmysql',
}

shared_scripts {
    'config/main.lua',
    'config/commands.lua',
    'config/permissions.lua',
    'config/camera_models.lua',
    'config/floors.lua',
    'config/media.lua',
    'shared/constants.lua',
    'shared/types.lua',
    'shared/utils.lua',
    'shared/geometry.lua',
    'shared/validation.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/domain/camera.lua',
    'server/domain/zone.lua',
    'server/domain/floor.lua',
    'server/domain/access_rule.lua',
    'server/domain/media.lua',
    'server/repositories/zone_repository.lua',
    'server/repositories/floor_repository.lua',
    'server/repositories/camera_repository.lua',
    'server/repositories/access_repository.lua',
    'server/repositories/media_repository.lua',
    'server/adapters/media_storage.lua',
    'server/framework/qbox.lua',
    'server/framework/qbcore.lua',
    'server/framework/bridge.lua',
    'server/permissions/provider.lua',
    'server/permissions/registry.lua',
    'server/security/authorization.lua',
    'server/services/floor_service.lua',
    'server/services/permission_service.lua',
    'server/services/zone_service.lua',
    'server/services/camera_service.lua',
    'server/services/media_service.lua',
    'server/api/exports.lua',
    'server/api/events.lua',
    'server/main.lua',
}

client_scripts {
    'client/adapters/notifications.lua',
    'client/adapters/nui.lua',
    'client/features/selection/raycast.lua',
    'client/features/selection/selector.lua',
    'client/features/zones/renderer.lua',
    'client/features/zones/builder.lua',
    'client/features/discovery/scanner.lua',
    'client/features/viewing/controls.lua',
    'client/features/viewing/calibration.lua',
    'client/features/viewing/hud.lua',
    'client/features/viewing/camera.lua',
    'client/features/media/capture.lua',
    'client/features/media/recording.lua',
    'client/features/editor/editor.lua',
    'client/main.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/css/main.css',
    'web/js/notifications.js',
    'web/js/dialogs.js',
    'web/js/help.js',
    'web/js/api.js',
    'web/js/tree.js',
    'web/js/permissions.js',
    'web/js/editor.js',
    'web/js/camera_hud.js',
    'web/js/app.js',
    'database/migrations/001_initial.sql',
    'database/migrations/002_media.sql',
}
