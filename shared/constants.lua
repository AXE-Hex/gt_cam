-- GT CAM
-- Copyright (c) 2026 GT

GtCam = GtCam or {}

GtCam.Constants = {
    RESOURCE_NAME = GetCurrentResourceName(),
    VERSION = '0.1.0',

    ACCESS_RULE_TYPES = {
        JOB = 'job',
        GRADE = 'grade',
        ROLE = 'role',
        PERMISSION = 'permission',
    },

    MATCH_MODES = {
        ANY = 'any',
        ALL = 'all',
    },

    REGISTRATION_SOURCES = {
        MANUAL = 'manual',
        DISCOVERY = 'discovery',
    },

    FLOOR_SOURCES = {
        AUTO = 'auto',
        MANUAL = 'manual',
        REVIEW = 'review',
    },

    CAMERA_STATUS = {
        ONLINE = 'online',
        OFFLINE = 'offline',
        DISABLED = 'disabled',
        UNAVAILABLE = 'unavailable',
    },

    ERRORS = {
        OK = 'OK',
        UNAUTHORIZED = 'UNAUTHORIZED',
        FORBIDDEN = 'FORBIDDEN',
        INVALID_INPUT = 'INVALID_INPUT',
        NOT_FOUND = 'NOT_FOUND',
        DUPLICATE = 'DUPLICATE',
        RATE_LIMITED = 'RATE_LIMITED',
        OPERATION_IN_PROGRESS = 'OPERATION_IN_PROGRESS',
        TIMEOUT = 'TIMEOUT',
        UNAVAILABLE = 'UNAVAILABLE',
        DB_ERROR = 'DB_ERROR',
        DB_UNAVAILABLE = 'DB_UNAVAILABLE',
        FRAMEWORK_UNAVAILABLE = 'FRAMEWORK_UNAVAILABLE',
        PROVIDER_UNAVAILABLE = 'PROVIDER_UNAVAILABLE',
        UNTRUSTED_RESOURCE = 'UNTRUSTED_RESOURCE',
        CONFLICT = 'CONFLICT',
        INTERNAL_ERROR = 'INTERNAL_ERROR',
    },

    EVENTS = {
        -- Local resource events
        CAMERA_REGISTERED = 'gt_cam:camera:registered',
        CAMERA_UPDATED = 'gt_cam:camera:updated',
        CAMERA_REMOVED = 'gt_cam:camera:removed',
        CAMERA_STATUS_CHANGED = 'gt_cam:camera:statusChanged',
        ZONE_CREATED = 'gt_cam:zone:created',
        ZONE_UPDATED = 'gt_cam:zone:updated',
        ZONE_REMOVED = 'gt_cam:zone:removed',
        FLOOR_UPDATED = 'gt_cam:floor:updated',
        ACCESS_UPDATED = 'gt_cam:access:updated',
        ACCESS_REVOKED = 'gt_cam:access:revoked',
        MEDIA_SCREENSHOT = 'gt_cam:media:screenshotCaptured',
        MEDIA_QUEUED = 'gt_cam:media:queued',
        MEDIA_PROCESSING_STARTED = 'gt_cam:media:processingStarted',
        MEDIA_SCREENSHOT_CREATED = 'gt_cam:media:screenshotCreated',
        MEDIA_REC_STARTED = 'gt_cam:media:recordingStarted',
        MEDIA_REC_STOPPED = 'gt_cam:media:recordingStopped',
        MEDIA_REC_COMPLETED = 'gt_cam:media:recordingCompleted',
        MEDIA_REC_FAILED = 'gt_cam:media:recordingFailed',
        MEDIA_PROCESSING_FAILED = 'gt_cam:media:processingFailed',
        MEDIA_UPDATED = 'gt_cam:media:updated',
        MEDIA_DELETED = 'gt_cam:media:deleted',
        MEDIA_ACCESS_CHANGED = 'gt_cam:media:accessChanged',

        -- Network events
        NET_RPC_REQUEST = 'gt_cam:net:rpc:request',
        NET_RPC_RESPONSE = 'gt_cam:net:rpc:response',
        NET_CLIENT_COMMAND = 'gt_cam:net:client:command',
        NET_CLIENT_NOTIFY = 'gt_cam:net:client:notify',
        NET_CLIENT_REVOKE = 'gt_cam:net:client:revoke',
        NET_CLIENT_REFRESH = 'gt_cam:net:client:refresh',
        NET_CLIENT_REC_STATUS = 'gt_cam:net:client:recordingStatus',
    },
}

--- Populate model hash lookup table once at load time for O(1) discovery matching.
local function buildModelHashMap()
    local hashes = {}
    if type(Config.CameraModels) ~= 'table' then
        Config.CameraModelHashes = hashes
        return
    end

    for modelName, definition in pairs(Config.CameraModels) do
        local hash = GetHashKey(modelName)
        definition.hash = hash
        hashes[hash] = definition
    end

    Config.CameraModelHashes = hashes
end

buildModelHashMap()
