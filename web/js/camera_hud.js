// GT CAM - Copyright (c) 2026 GT

window.GtCamHud = (function () {
    const hud = document.getElementById('viewer-hud');
    const bottomBar = document.getElementById('viewer-bottom');
    const camNameEl = document.getElementById('viewer-cam-name');
    const zoneNameEl = document.getElementById('viewer-zone-name');
    const floorNameEl = document.getElementById('viewer-floor-name');
    const previewBadge = document.getElementById('viewer-preview-badge');
    const zoomEl = document.getElementById('viewer-zoom');
    const recBadge = document.getElementById('viewer-rec-badge');
    const recText = document.getElementById('viewer-rec-text');
    const clockDateEl = document.getElementById('viewer-clock-date');
    const clockTimeEl = document.getElementById('viewer-clock-time');
    const keyShot = document.getElementById('hud-key-shot');
    const keyRec = document.getElementById('hud-key-rec');
    const keyToggle = document.getElementById('hud-key-toggle');
    const keySelector = document.getElementById('hud-key-selector');
    const itemRec = document.getElementById('hud-item-rec');
    const itemShot = document.getElementById('hud-item-shot');
    const selectorBtn = document.getElementById('viewer-selector-btn');
    const selectorPanel = document.getElementById('viewer-selector-panel');
    const selectorSearch = document.getElementById('viewer-selector-search');
    const selectorList = document.getElementById('viewer-selector-list');

    let clockTimer = null;
    let serverEpochOffsetMs = 0;
    let clockCfg = { dateFormat: 'YYYY-MM-DD', use24Hour: true };
    let recActive = false;
    let recStartMs = 0;
    let currentCameraId = null;
    let currentZoneId = null;
    let selectorZones = [];
    let selectorOpen = false;

    function pad(n) {
        return String(n).padStart(2, '0');
    }

    function formatClock(nowMs) {
        const d = new Date(nowMs + serverEpochOffsetMs);
        const yyyy = d.getUTCFullYear();
        const mm = pad(d.getUTCMonth() + 1);
        const dd = pad(d.getUTCDate());

        let dateStr = `${yyyy}-${mm}-${dd}`;
        if (clockCfg.dateFormat === 'DD/MM/YYYY') dateStr = `${dd}/${mm}/${yyyy}`;
        else if (clockCfg.dateFormat === 'MM/DD/YYYY') dateStr = `${mm}/${dd}/${yyyy}`;

        let hours = d.getUTCHours();
        const mins = pad(d.getUTCMinutes());
        const secs = pad(d.getUTCSeconds());
        let timeStr = `${pad(hours)}:${mins}:${secs}`;
        if (clockCfg.use24Hour === false) {
            const suffix = hours >= 12 ? 'PM' : 'AM';
            hours = hours % 12 || 12;
            timeStr = `${pad(hours)}:${mins}:${secs} ${suffix}`;
        }
        return { dateStr, timeStr };
    }

    function formatDuration(ms) {
        const total = Math.max(0, Math.floor(ms / 1000));
        const h = pad(Math.floor(total / 3600));
        const m = pad(Math.floor((total % 3600) / 60));
        const s = pad(total % 60);
        return `${h}:${m}:${s}`;
    }

    function tick() {
        const now = Date.now();
        const { dateStr, timeStr } = formatClock(now);
        clockDateEl.textContent = dateStr;
        clockTimeEl.textContent = timeStr;
        if (recActive) {
            recText.textContent = `REC ${formatDuration(now - recStartMs)}`;
        }
    }

    function startClock() {
        stopClock();
        tick();
        clockTimer = setInterval(tick, 1000);
    }

    function stopClock() {
        if (clockTimer) {
            clearInterval(clockTimer);
            clockTimer = null;
        }
    }

    function setRecording(state) {
        const s = state || {};
        recActive = Boolean(s.active);
        if (recActive) {
            recStartMs = Date.now() - (Number(s.elapsedMs) || 0);
            recBadge.classList.add('is-recording');
            recText.textContent = `REC ${formatDuration(Date.now() - recStartMs)}`;
        } else if (s.finalizing) {
            recBadge.classList.remove('is-recording');
            recText.textContent = 'SAVING';
        } else {
            recBadge.classList.remove('is-recording');
            recText.textContent = 'LIVE';
        }
    }

    function updateState(data) {
        const v = data || {};
        hud.classList.toggle('hidden', !v.active);
        if (!v.active) {
            stopClock();
            setRecording({ active: false });
            return;
        }

        if (v.serverEpoch) {
            serverEpochOffsetMs = (Number(v.serverEpoch) * 1000) - Date.now();
        }
        if (v.clockConfig) {
            clockCfg = v.clockConfig;
        }

        camNameEl.textContent = v.name || 'Camera';
        zoneNameEl.textContent = v.zoneName || 'Zone';
        floorNameEl.textContent = v.floorName || 'Floor';
        currentCameraId = v.cameraId || null;
        currentZoneId = v.zoneId || null;
        previewBadge.classList.toggle('hidden', !v.preview);
        zoomEl.textContent = `${Number(v.zoom || 1).toFixed(2)}x`;

        const c = v.controls || {};
        keyShot.textContent = c.screenshotKey || 'F6';
        keyRec.textContent = c.recordKey || 'F7';
        keyToggle.textContent = c.toggleHudKey || 'H';
        if (keySelector) keySelector.textContent = c.selectorKey || 'TAB';

        const caps = v.mediaCapabilities || {};
        itemShot.classList.toggle('is-disabled', caps.screenshotAvailable === false);
        itemRec.classList.toggle('is-disabled', caps.recordingAvailable === false);

        bottomBar.classList.toggle('hidden', v.controlsVisible === false);
        setRecording({ active: false });
        startClock();
    }

    function setZoom(zoom) {
        zoomEl.textContent = `${Number(zoom || 1).toFixed(2)}x`;
    }

    function setControlsVisible(visible) {
        bottomBar.classList.toggle('hidden', !visible);
    }

    function renderSelectorList() {
        if (!selectorList) return;
        selectorList.innerHTML = '';
        const term = (selectorSearch && selectorSearch.value ? selectorSearch.value : '').trim().toLowerCase();

        // Prioritize the currently active zone first
        const orderedZones = selectorZones.slice().sort((a, b) => {
            if (a.id === currentZoneId) return -1;
            if (b.id === currentZoneId) return 1;
            return String(a.name).localeCompare(String(b.name));
        });

        let count = 0;
        let activeRow = null;

        for (const zone of orderedZones) {
            const zoneRows = [];
            for (const floor of zone.floors || []) {
                for (const cam of floor.cameras || []) {
                    if (!cam.canView) continue;
                    const haystack = `${cam.name} ${floor.name} ${zone.name}`.toLowerCase();
                    if (term && !haystack.includes(term)) continue;
                    zoneRows.push({ zone, floor, cam });
                }
            }
            if (zoneRows.length === 0) continue;

            const groupHeader = document.createElement('div');
            groupHeader.className = 'selector-group';
            groupHeader.textContent = zone.name;
            selectorList.appendChild(groupHeader);

            for (const entry of zoneRows) {
                count++;
                const row = document.createElement('button');
                row.type = 'button';
                row.className = 'selector-item';
                const isCurrent = entry.cam.id === currentCameraId;
                if (isCurrent) {
                    row.classList.add('is-current');
                    activeRow = row;
                }

                const dot = document.createElement('span');
                dot.className = `status-dot ${entry.cam.status || 'online'}`;
                const label = document.createElement('span');
                label.className = 'selector-item-name';
                label.textContent = entry.cam.name;
                const floorTag = document.createElement('span');
                floorTag.className = 'selector-item-floor';
                floorTag.textContent = entry.floor.name;

                row.appendChild(dot);
                row.appendChild(label);
                row.appendChild(floorTag);
                row.addEventListener('click', async () => {
                    const res = await fetch(`https://${typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'gt_cam'}/switchCamera`, {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
                        body: JSON.stringify({ cameraId: entry.cam.id }),
                    }).then((r) => r.json()).catch(() => null);
                    if (res && !res.ok && window.GtCamNotifications) {
                        window.GtCamNotifications.error(res.message || 'Unable to switch camera.');
                    }
                });
                selectorList.appendChild(row);
            }
        }

        if (count === 0) {
            const empty = document.createElement('div');
            empty.className = 'selector-empty';
            empty.textContent = 'No authorized cameras found.';
            selectorList.appendChild(empty);
        } else if (activeRow) {
            activeRow.scrollIntoView({ block: 'nearest' });
        }
    }

    function updateSelector(data) {
        const s = data || {};
        selectorOpen = Boolean(s.open);
        if (!selectorPanel) return;
        selectorPanel.classList.toggle('hidden', !selectorOpen);
        if (selectorOpen) {
            selectorZones = s.zones || [];
            if (selectorSearch) {
                selectorSearch.value = '';
            }
            renderSelectorList();
            if (selectorSearch) selectorSearch.focus();
        }
    }

    function isSelectorOpen() {
        return selectorOpen;
    }

    function closeSelectorFromUi() {
        if (!selectorOpen) return;
        fetch(`https://${typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'gt_cam'}/closeSelector`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: '{}',
        }).catch(() => {});
    }

    if (selectorBtn) {
        selectorBtn.addEventListener('click', () => {
            if (selectorOpen) closeSelectorFromUi();
        });
    }
    if (selectorSearch) {
        selectorSearch.addEventListener('input', renderSelectorList);
    }

    return { updateState, setZoom, setControlsVisible, setRecording, updateSelector, isSelectorOpen, closeSelectorFromUi };
})();
