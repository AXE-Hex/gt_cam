// GT CAM - Copyright (c) 2026 GT

window.GtCamApi = (function () {
    const resourceName = typeof GetParentResourceName === 'function'
        ? GetParentResourceName()
        : 'gt_cam';

    const DEFAULT_TIMEOUT_MS = 12000;
    const REGISTRY_CACHE_TTL_MS = 25000;

    const READ_ACTIONS = new Set(['getTree', 'getDirectory', 'getJobDetails', 'getZonesForScan']);
    const CACHEABLE_ACTIONS = new Set(['getDirectory', 'getJobDetails']);

    const inflightReads = new Map();
    const inflightWrites = new Set();
    const readCache = new Map();

    const ERROR_MESSAGES = {
        UNAUTHORIZED: 'Authentication required.',
        FORBIDDEN: 'You do not have permission to perform this action.',
        INVALID_INPUT: 'Invalid request data. Please check your input.',
        NOT_FOUND: 'The requested item was not found.',
        DUPLICATE: 'This entry already exists.',
        RATE_LIMITED: 'Too many actions too quickly. Please wait a moment.',
        OPERATION_IN_PROGRESS: 'This operation is already in progress.',
        TIMEOUT: 'The request timed out. Please try again.',
        UNAVAILABLE: 'The requested resource is currently unavailable.',
        DB_ERROR: 'A database error occurred while processing the request.',
        DB_UNAVAILABLE: 'Database is currently unavailable.',
        FRAMEWORK_UNAVAILABLE: 'Framework is currently unavailable.',
        PROVIDER_UNAVAILABLE: 'Permission provider is currently unavailable.',
        UNTRUSTED_RESOURCE: 'Action rejected due to resource trust policy.',
        CONFLICT: 'The action conflicts with the current state.',
        INTERNAL_ERROR: 'Unable to complete the operation.',
    };

    function normalizeError(res) {
        if (!res || typeof res !== 'object') {
            return {
                ok: false,
                code: 'INTERNAL_ERROR',
                message: ERROR_MESSAGES.INTERNAL_ERROR,
            };
        }
        if (res.ok) return res;
        const code = res.code || 'INTERNAL_ERROR';
        return {
            ok: false,
            code,
            message: res.message || ERROR_MESSAGES[code] || ERROR_MESSAGES.INTERNAL_ERROR,
            data: res.data,
        };
    }

    function buildKey(action, payload) {
        if (action === 'getJobDetails' && payload && payload.jobId) {
            return `getJobDetails:${payload.jobId}`;
        }
        return action;
    }

    function clearCache(action) {
        if (!action) {
            readCache.clear();
            return;
        }
        for (const key of readCache.keys()) {
            if (key === action || key.startsWith(`${action}:`)) {
                readCache.delete(key);
            }
        }
    }

    async function post(endpoint, body, timeoutMs) {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), timeoutMs || DEFAULT_TIMEOUT_MS);

        try {
            const res = await fetch(`https://${resourceName}/${endpoint}`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json; charset=UTF-8' },
                body: JSON.stringify(body || {}),
                signal: controller.signal,
            });
            const json = await res.json();
            return json;
        } catch (err) {
            if (err && err.name === 'AbortError') {
                return { ok: false, code: 'TIMEOUT', message: ERROR_MESSAGES.TIMEOUT };
            }
            return { ok: false, code: 'INTERNAL_ERROR', message: ERROR_MESSAGES.INTERNAL_ERROR };
        } finally {
            clearTimeout(timer);
        }
    }

    async function rpc(action, payload, options) {
        const opts = options || {};
        const isRead = READ_ACTIONS.has(action);
        const key = buildKey(action, payload);

        // Return cached read-only registry metadata when fresh
        if (CACHEABLE_ACTIONS.has(action) && !opts.bypassCache) {
            const cached = readCache.get(key);
            if (cached && Date.now() < cached.expiresAt) {
                return cached.value;
            }
        }

        // Coalesce identical in-flight read requests
        if (isRead && inflightReads.has(key)) {
            return inflightReads.get(key);
        }

        // Prevent duplicate concurrent write submissions for the same action + target
        const writeKey = !isRead ? `${action}:${JSON.stringify(payload || {})}` : null;
        if (writeKey && inflightWrites.has(writeKey)) {
            return {
                ok: false,
                code: 'OPERATION_IN_PROGRESS',
                message: ERROR_MESSAGES.OPERATION_IN_PROGRESS,
            };
        }

        const promise = post('rpc', { action, payload: payload || {} }, opts.timeoutMs)
            .then((raw) => {
                const normalized = normalizeError(raw);
                if (normalized.ok && CACHEABLE_ACTIONS.has(action)) {
                    readCache.set(key, {
                        value: normalized,
                        expiresAt: Date.now() + REGISTRY_CACHE_TTL_MS,
                    });
                }
                return normalized;
            })
            .finally(() => {
                if (isRead) inflightReads.delete(key);
                if (writeKey) inflightWrites.delete(writeKey);
            });

        if (isRead) inflightReads.set(key, promise);
        if (writeKey) inflightWrites.add(writeKey);
        return promise;
    }

    function close() {
        return post('close', {});
    }

    function viewCamera(cameraId, preview) {
        return post('viewCamera', { cameraId, preview: Boolean(preview) }).then(normalizeError);
    }

    function startZoneBuilder() {
        return post('startZoneBuilder', {});
    }

    function startCameraAdd() {
        return post('startCameraAdd', {});
    }

    function scanZone(zoneId) {
        return post('scanZone', { zoneId }, 20000).then(normalizeError);
    }

    return {
        rpc,
        clearCache,
        close,
        viewCamera,
        startZoneBuilder,
        startCameraAdd,
        scanZone,
    };
})();
