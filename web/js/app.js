// GT CAM - Copyright (c) 2026 GT

(function () {
    const appEl = document.getElementById('app');
    const viewerHud = document.getElementById('viewer-hud');
    const treeContainer = document.getElementById('tree-container');
    const inspector = document.getElementById('inspector-content');
    const searchInput = document.getElementById('search-input');
    const banner = document.getElementById('status-banner');
    const fwBadge = document.getElementById('framework-badge');
    const btnAddCam = document.getElementById('btn-add-cam');
    const btnNewZone = document.getElementById('btn-new-zone');

    let state = {
        zones: [],
        capabilities: {},
        framework: 'none',
        selected: null,
    };

    function notify(message, kind) {
        if (window.GtCamNotifications) {
            window.GtCamNotifications.show(message, kind);
        }
        banner.textContent = message;
        banner.className = `banner ${kind || 'info'}`;
        banner.classList.remove('hidden');
        setTimeout(() => banner.classList.add('hidden'), 4000);
    }

    function findSelection(target) {
        if (!target || !target.type) return null;
        for (const z of state.zones) {
            if (target.type === 'zone' && z.id === target.id) {
                return { type: 'zone', id: z.id, zone: z };
            }
            for (const f of z.floors || []) {
                if (target.type === 'floor' && f.id === target.id) {
                    return { type: 'floor', id: f.id, zone: z, floor: f };
                }
                for (const c of f.cameras || []) {
                    if (target.type === 'camera' && c.id === target.id) {
                        return { type: 'camera', id: c.id, zone: z, floor: f, camera: c };
                    }
                }
            }
        }
        return null;
    }

    function renderInspector(sel) {
        if (!sel) {
            inspector.innerHTML = '<div class="empty-state">Select a zone, floor, or camera from the hierarchy.</div>';
            return;
        }
        if (sel.type === 'zone') {
            window.GtCamEditor.renderZone(inspector, sel.zone, state.capabilities, refreshTree, notify);
        } else if (sel.type === 'floor') {
            window.GtCamEditor.renderFloor(inspector, sel.zone, sel.floor, state.capabilities, refreshTree, notify);
        } else if (sel.type === 'camera') {
            window.GtCamEditor.renderCamera(inspector, sel.zone, sel.floor, sel.camera, state.capabilities, refreshTree, notify);
        }
    }

    async function refreshTree(nextSelection) {
        const res = await window.GtCamApi.rpc('getTree', {});
        if (!res.ok) {
            notify(res.message || 'Failed to refresh camera list.', 'error');
            return;
        }
        const target = nextSelection === undefined ? state.selected : nextSelection;
        applyTree(res.data);
        state.selected = findSelection(target);
        renderTree();
        renderInspector(state.selected);
    }

    function applyTree(data) {
        state.zones = data.zones || [];
        state.capabilities = data.capabilities || {};
        state.framework = data.framework || 'none';
        fwBadge.textContent = state.framework.toUpperCase();
        btnAddCam.classList.toggle('hidden', !state.capabilities['camera.register']);
        btnNewZone.classList.toggle('hidden', !state.capabilities['zone.create']);
        renderTree();
    }

    function renderTree() {
        window.GtCamTree.render(treeContainer, state.zones, searchInput.value, state.selected, (sel) => {
            state.selected = sel;
            renderTree();
            renderInspector(sel);
        });
    }

    document.getElementById('btn-close').addEventListener('click', () => {
        if (window.GtCamDialogs && window.GtCamDialogs.isOpen()) {
            window.GtCamDialogs.cancel();
            return;
        }
        window.GtCamApi.close();
    });
    btnAddCam.addEventListener('click', () => window.GtCamApi.startCameraAdd());
    btnNewZone.addEventListener('click', () => window.GtCamApi.startZoneBuilder());
    document.getElementById('btn-expand-all').addEventListener('click', () => {
        window.GtCamTree.expandAll(state.zones);
        renderTree();
    });
    document.getElementById('btn-collapse-all').addEventListener('click', () => {
        window.GtCamTree.collapseAll();
        renderTree();
    });
    searchInput.addEventListener('input', renderTree);

    // Escape/TAB closes active selector, help popover, or modal before closing main panel
    window.addEventListener('keydown', (e) => {
        if (e.key === 'Tab' && window.GtCamHud && window.GtCamHud.isSelectorOpen()) {
            e.preventDefault();
            window.GtCamHud.closeSelectorFromUi();
            return;
        }
        if (e.key !== 'Escape') return;
        if (window.GtCamHelp && window.GtCamHelp.isOpen()) {
            e.preventDefault();
            window.GtCamHelp.close();
            return;
        }
        if (window.GtCamHud && window.GtCamHud.isSelectorOpen()) {
            e.preventDefault();
            window.GtCamHud.closeSelectorFromUi();
            return;
        }
        if (window.GtCamDialogs && window.GtCamDialogs.isOpen()) {
            e.preventDefault();
            window.GtCamDialogs.cancel();
            return;
        }
        if (!appEl.classList.contains('hidden')) {
            window.GtCamApi.close();
        }
    });

    window.addEventListener('message', (event) => {
        const msg = event.data || {};
        if (msg.action === 'open') {
            appEl.classList.remove('hidden');
            banner.classList.add('hidden');
            applyTree(msg.data.tree || {});

            const opts = msg.data.options || {};
            if (opts.mode === 'createZone' && opts.zoneDraft) {
                window.GtCamEditor.renderCreateZone(inspector, opts.zoneDraft, refreshTree, notify);
            } else if (opts.mode === 'registerCamera' && opts.candidate) {
                window.GtCamEditor.renderRegisterCamera(inspector, opts.candidate, opts.zones || [], refreshTree, notify);
            } else if (opts.selectCameraId) {
                const found = findSelection({ type: 'camera', id: opts.selectCameraId });
                if (found) {
                    state.selected = found;
                    window.GtCamTree.expandAll([found.zone]);
                    renderTree();
                    renderInspector(found);
                }
            }
        } else if (msg.action === 'treeUpdated') {
            const prev = state.selected;
            applyTree(msg.data || {});
            state.selected = findSelection(prev);
            renderTree();
        } else if (msg.action === 'close') {
            if (window.GtCamDialogs && window.GtCamDialogs.isOpen()) {
                window.GtCamDialogs.cancel();
            }
            appEl.classList.add('hidden');
        } else if (msg.action === 'viewerState') {
            window.GtCamHud.updateState(msg.data || {});
        } else if (msg.action === 'viewerZoom') {
            window.GtCamHud.setZoom(msg.data && msg.data.zoom);
        } else if (msg.action === 'viewerControlsToggle') {
            window.GtCamHud.setControlsVisible(msg.data && msg.data.visible);
        } else if (msg.action === 'viewerRecording') {
            window.GtCamHud.setRecording(msg.data || {});
        } else if (msg.action === 'viewerSelector') {
            window.GtCamHud.updateSelector(msg.data || {});
        }
    });
})();
