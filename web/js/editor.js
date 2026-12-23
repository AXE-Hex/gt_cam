// GT CAM - Copyright (c) 2026 GT

window.GtCamEditor = (function () {
    function el(tag, className, text) {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined && text !== null) node.textContent = String(text);
        return node;
    }

    function fieldInput(labelText, type, value, full, helpText) {
        const wrap = el('div', full ? 'field full' : 'field');
        const labelRow = el('div', 'field-label-row');
        labelRow.appendChild(el('label', '', labelText));
        if (helpText && window.GtCamHelp) {
            labelRow.appendChild(window.GtCamHelp.createIcon(labelText, helpText));
        }
        wrap.appendChild(labelRow);
        const input = document.createElement(type === 'textarea' ? 'textarea' : 'input');
        if (type !== 'textarea') input.type = type;
        input.value = value !== undefined && value !== null ? value : '';
        if (type === 'number') input.step = 'any';
        wrap.appendChild(input);
        return { wrap, input };
    }

    async function runWithBusy(btn, fn) {
        if (!btn || btn.disabled) return;
        btn.disabled = true;
        try {
            await fn();
        } finally {
            btn.disabled = false;
        }
    }

    function renderCreateZone(container, draft, onSaved, notify) {
        container.innerHTML = '';
        const header = el('div', 'section-header');
        header.appendChild(el('div', 'section-title', 'Create New Zone'));
        container.appendChild(header);

        const card = el('div', 'panel-card');
        const grid = el('div', 'form-grid');
        const nameF = fieldInput('Zone Name', 'text', '', true);
        const descF = fieldInput('Description (optional)', 'textarea', '', true);
        const minZF = fieldInput('Min Z', 'number', draft.minZ);
        const maxZF = fieldInput('Max Z', 'number', draft.maxZ);
        const groundZF = fieldInput('Ground Floor Reference Z', 'number', draft.groundZ, true);

        grid.appendChild(nameF.wrap);
        grid.appendChild(descF.wrap);
        grid.appendChild(minZF.wrap);
        grid.appendChild(maxZF.wrap);
        grid.appendChild(groundZF.wrap);
        card.appendChild(grid);

        const actions = el('div', 'actions-row');
        const saveBtn = el('button', 'btn btn-primary', 'Save Zone');
        saveBtn.type = 'button';
        saveBtn.addEventListener('click', () => runWithBusy(saveBtn, async () => {
            const res = await window.GtCamApi.rpc('createZone', {
                name: nameF.input.value,
                description: descF.input.value,
                polygon: draft.polygon,
                minZ: Number(minZF.input.value),
                maxZ: Number(maxZF.input.value),
                groundZ: Number(groundZF.input.value),
            });
            if (res.ok) {
                notify('Zone created successfully.', 'success');
                onSaved(res.data ? { type: 'zone', id: res.data.id } : null);
            } else {
                notify(res.message || 'Unable to create zone.', 'error');
            }
        }));
        actions.appendChild(saveBtn);
        card.appendChild(actions);
        container.appendChild(card);
        nameF.input.focus();
    }

    function renderRegisterCamera(container, candidate, zones, onSaved, notify) {
        container.innerHTML = '';
        const header = el('div', 'section-header');
        header.appendChild(el('div', 'section-title', 'Register Selected Camera'));
        container.appendChild(header);

        const card = el('div', 'panel-card');
        const grid = el('div', 'form-grid');
        const nameF = fieldInput('Camera Name', 'text', candidate.modelLabel || 'Camera', true);
        const zoneWrap = el('div', 'field full');
        zoneWrap.appendChild(el('label', '', 'Assign Zone'));
        const zoneSelect = el('select');
        for (const z of zones || []) {
            const opt = el('option', '', `${z.name} (#${z.id})`);
            opt.value = z.id;
            zoneSelect.appendChild(opt);
        }
        zoneWrap.appendChild(zoneSelect);

        grid.appendChild(nameF.wrap);
        grid.appendChild(zoneWrap);
        card.appendChild(grid);

        const actions = el('div', 'actions-row');
        const saveBtn = el('button', 'btn btn-primary', 'Register Camera');
        saveBtn.type = 'button';
        saveBtn.disabled = !zones || zones.length === 0;
        saveBtn.addEventListener('click', () => runWithBusy(saveBtn, async () => {
            const res = await window.GtCamApi.rpc('registerCamera', {
                name: nameF.input.value,
                zoneId: Number(zoneSelect.value),
                modelName: candidate.modelName,
                modelHash: candidate.modelHash,
                position: candidate.position,
                rotation: candidate.rotation,
                interiorId: candidate.interiorId,
            });
            if (res.ok) {
                notify('Camera registered successfully.', 'success');
                onSaved(res.data ? { type: 'camera', id: res.data.id } : null);
            } else {
                notify(res.message || 'Unable to register camera.', 'error');
            }
        }));
        actions.appendChild(saveBtn);
        card.appendChild(actions);
        container.appendChild(card);
        nameF.input.focus();
    }

    async function renderZone(container, zone, caps, onRefresh, notify) {
        container.innerHTML = '';
        const header = el('div', 'section-header');
        const titleWrap = el('div');
        titleWrap.appendChild(el('div', 'section-title', zone.name));
        titleWrap.appendChild(el('div', 'section-subtitle', `${zone.floorCount} floors | ${zone.cameraCount} cameras`));
        header.appendChild(titleWrap);
        header.appendChild(el('span', zone.enabled ? 'badge badge-ok' : 'badge badge-warn', zone.enabled ? 'ENABLED' : 'DISABLED'));
        container.appendChild(header);

        if (caps['zone.edit'] || caps['zone.scan'] || caps['zone.delete']) {
            const card = el('div', 'panel-card');
            card.appendChild(el('h3', '', 'Zone Settings'));
            const grid = el('div', 'form-grid');
            const nameF = fieldInput('Zone Name', 'text', zone.name);
            const groundF = fieldInput('Ground Z', 'number', zone.groundZ);
            const minZF = fieldInput('Min Z', 'number', zone.minZ);
            const maxZF = fieldInput('Max Z', 'number', zone.maxZ);
            const descF = fieldInput('Description', 'textarea', zone.description || '', true);
            grid.appendChild(nameF.wrap);
            grid.appendChild(groundF.wrap);
            grid.appendChild(minZF.wrap);
            grid.appendChild(maxZF.wrap);
            grid.appendChild(descF.wrap);
            card.appendChild(grid);

            const enabledRow = el('label', 'checkbox-row');
            enabledRow.style.marginTop = '8px';
            const enabledCb = document.createElement('input');
            enabledCb.type = 'checkbox';
            enabledCb.checked = Boolean(zone.enabled);
            enabledRow.appendChild(enabledCb);
            enabledRow.appendChild(el('span', '', 'Zone enabled'));
            card.appendChild(enabledRow);

            const actions = el('div', 'actions-row');
            if (caps['zone.edit']) {
                const saveBtn = el('button', 'btn btn-primary btn-sm', 'Save Zone');
                saveBtn.type = 'button';
                saveBtn.addEventListener('click', () => runWithBusy(saveBtn, async () => {
                    const res = await window.GtCamApi.rpc('updateZone', {
                        id: zone.id,
                        name: nameF.input.value,
                        description: descF.input.value,
                        groundZ: Number(groundF.input.value),
                        minZ: Number(minZF.input.value),
                        maxZ: Number(maxZF.input.value),
                        enabled: enabledCb.checked,
                    });
                    if (res.ok) { notify('Zone updated successfully.', 'success'); onRefresh(); }
                    else notify(res.message || 'Unable to update zone.', 'error');
                }));
                actions.appendChild(saveBtn);
            }
            if (caps['zone.scan']) {
                const scanBtn = el('button', 'btn btn-sm', 'Scan Streamed Cameras');
                scanBtn.type = 'button';
                scanBtn.addEventListener('click', () => runWithBusy(scanBtn, async () => {
                    const res = await window.GtCamApi.scanZone(zone.id);
                    if (res.ok) {
                        const s = res.data;
                        notify(`Discovery completed: ${s.newlyRegistered} new, ${s.alreadyRegistered} existing, ${s.needsReview} review.`, 'success');
                        onRefresh();
                    } else {
                        notify(res.message || 'Zone discovery failed.', 'error');
                    }
                }));
                actions.appendChild(scanBtn);
            }
            if (caps['zone.delete']) {
                const delBtn = el('button', 'btn btn-danger btn-sm', `Delete Zone (${zone.cameraCount} cams)`);
                delBtn.type = 'button';
                delBtn.addEventListener('click', async () => {
                    const confirmed = await window.GtCamDialogs.danger({
                        title: 'Delete Zone',
                        message: `Are you sure you want to delete the zone "${zone.name}"?`,
                        details: [
                            `${zone.floorCount || 0} Floors`,
                            `${zone.cameraCount || 0} Camera registrations`,
                        ],
                        note: 'Original GTA V objects will not be deleted.',
                        confirmText: 'Delete Zone',
                    });
                    if (!confirmed) return;

                    await runWithBusy(delBtn, async () => {
                        const res = await window.GtCamApi.rpc('deleteZone', { id: zone.id });
                        if (res.ok) {
                            notify('Zone deleted successfully.', 'success');
                            onRefresh(null);
                        } else {
                            notify(res.message || 'Unable to delete zone.', 'error');
                        }
                    });
                });
                actions.appendChild(delBtn);
            }
            card.appendChild(actions);
            container.appendChild(card);
        }

        if (caps['floor.manage']) {
            const fCard = el('div', 'panel-card');
            fCard.appendChild(el('h3', '', 'Add Manual Floor'));
            const grid = el('div', 'form-grid');
            const nameF = fieldInput('Floor Name', 'text', '');
            const levelF = fieldInput('Level (0 = Ground, -1 = Basement)', 'number', '0');
            grid.appendChild(nameF.wrap);
            grid.appendChild(levelF.wrap);
            fCard.appendChild(grid);
            const actions = el('div', 'actions-row');
            const addFloorBtn = el('button', 'btn btn-sm', 'Create Floor');
            addFloorBtn.type = 'button';
            addFloorBtn.addEventListener('click', () => runWithBusy(addFloorBtn, async () => {
                const res = await window.GtCamApi.rpc('createFloor', {
                    zoneId: zone.id,
                    name: nameF.input.value,
                    level: Number(levelF.input.value),
                });
                if (res.ok) { notify('Floor created successfully.', 'success'); onRefresh(); }
                else notify(res.message || 'Unable to create floor.', 'error');
            }));
            actions.appendChild(addFloorBtn);
            fCard.appendChild(actions);
            container.appendChild(fCard);
        }

        if (caps['access.manage']) {
            await window.GtCamPermissions.renderPanel(container, zone, onRefresh, notify);
        }
    }

    function renderFloor(container, zone, floor, caps, onRefresh, notify) {
        container.innerHTML = '';
        const header = el('div', 'section-header');
        const titleWrap = el('div');
        titleWrap.appendChild(el('div', 'section-title', floor.name));
        titleWrap.appendChild(el('div', 'section-subtitle', `Zone: ${zone.name} | Level ${floor.level} | ${(floor.cameras || []).length} cameras`));
        header.appendChild(titleWrap);
        header.appendChild(el('span', 'badge', floor.classificationSource));
        container.appendChild(header);

        if (caps['floor.manage']) {
            const card = el('div', 'panel-card');
            card.appendChild(el('h3', '', 'Floor Settings'));
            const grid = el('div', 'form-grid');
            const nameF = fieldInput('Floor Name', 'text', floor.name);
            const orderF = fieldInput('Display Order', 'number', floor.displayOrder);
            const minZF = fieldInput('Min Z', 'number', floor.minZ);
            const maxZF = fieldInput('Max Z', 'number', floor.maxZ);
            grid.appendChild(nameF.wrap);
            grid.appendChild(orderF.wrap);
            grid.appendChild(minZF.wrap);
            grid.appendChild(maxZF.wrap);
            card.appendChild(grid);

            const actions = el('div', 'actions-row');
            const saveBtn = el('button', 'btn btn-primary btn-sm', 'Save Floor');
            saveBtn.type = 'button';
            saveBtn.addEventListener('click', () => runWithBusy(saveBtn, async () => {
                const res = await window.GtCamApi.rpc('updateFloor', {
                    id: floor.id,
                    name: nameF.input.value,
                    displayOrder: Number(orderF.input.value),
                    minZ: Number(minZF.input.value),
                    maxZ: Number(maxZF.input.value),
                });
                if (res.ok) { notify('Floor updated successfully.', 'success'); onRefresh(); }
                else notify(res.message || 'Unable to update floor.', 'error');
            }));
            actions.appendChild(saveBtn);

            if ((floor.cameras || []).length === 0) {
                const delBtn = el('button', 'btn btn-danger btn-sm', 'Delete Empty Floor');
                delBtn.type = 'button';
                delBtn.addEventListener('click', async () => {
                    const confirmed = await window.GtCamDialogs.danger({
                        title: 'Delete Floor',
                        message: `Are you sure you want to delete the empty floor "${floor.name}"?`,
                        confirmText: 'Delete Floor',
                    });
                    if (!confirmed) return;

                    await runWithBusy(delBtn, async () => {
                        const res = await window.GtCamApi.rpc('deleteFloor', { id: floor.id });
                        if (res.ok) {
                            notify('Floor deleted successfully.', 'success');
                            onRefresh({ type: 'zone', id: zone.id });
                        } else {
                            notify(res.message || 'Unable to delete floor.', 'error');
                        }
                    });
                });
                actions.appendChild(delBtn);
            }
            card.appendChild(actions);
            container.appendChild(card);
        }
    }

    function renderCamera(container, zone, floor, cam, caps, onRefresh, notify) {
        container.innerHTML = '';
        const header = el('div', 'section-header');
        const titleWrap = el('div');
        titleWrap.appendChild(el('div', 'section-title', cam.name));
        titleWrap.appendChild(el('div', 'section-subtitle', `${zone.name} / ${floor.name} | ${cam.modelName}`));
        header.appendChild(titleWrap);
        header.appendChild(el('span', cam.status === 'online' ? 'badge badge-ok' : 'badge badge-warn', cam.status));
        container.appendChild(header);

        const viewRow = el('div', 'actions-row');
        viewRow.style.marginTop = '0';
        viewRow.style.marginBottom = '12px';
        if (cam.canView) {
            const viewBtn = el('button', 'btn btn-primary', 'View Camera');
            viewBtn.type = 'button';
            viewBtn.addEventListener('click', () => runWithBusy(viewBtn, async () => {
                const res = await window.GtCamApi.viewCamera(cam.id, false);
                if (res && !res.ok) notify(res.message || 'Unable to open camera.', 'error');
            }));
            viewRow.appendChild(viewBtn);
        }
        if (caps['camera.calibrate']) {
            const prevBtn = el('button', 'btn', 'Preview Lens');
            prevBtn.type = 'button';
            prevBtn.addEventListener('click', () => runWithBusy(prevBtn, async () => {
                const res = await window.GtCamApi.viewCamera(cam.id, true);
                if (res && !res.ok) notify(res.message || 'Unable to preview camera.', 'error');
            }));
            viewRow.appendChild(prevBtn);
        }
        container.appendChild(viewRow);

        const metaCard = el('div', 'panel-card');
        metaCard.appendChild(el('h3', '', 'Properties'));
        const kv = el('div', 'meta-kv');
        kv.appendChild(el('div', 'meta-k', 'Camera ID')); kv.appendChild(el('div', 'meta-v', cam.id));
        kv.appendChild(el('div', 'meta-k', 'Model')); kv.appendChild(el('div', 'meta-v', cam.modelName));
        kv.appendChild(el('div', 'meta-k', 'Rotation Limit')); kv.appendChild(el('div', 'meta-v', `+/-${cam.horizontalLimit} deg`));
        kv.appendChild(el('div', 'meta-k', 'Zoom Range')); kv.appendChild(el('div', 'meta-v', `${cam.minZoom}x - ${cam.maxZoom}x`));
        metaCard.appendChild(kv);
        container.appendChild(metaCard);

        if (caps['camera.edit'] || caps['camera.calibrate'] || caps['camera.delete']) {
            const editCard = el('div', 'panel-card');
            editCard.appendChild(el('h3', '', 'Edit Camera'));
            const grid = el('div', 'form-grid');
            const nameF = fieldInput('Camera Name', 'text', cam.name);
            const floorWrap = el('div', 'field');
            floorWrap.appendChild(el('label', '', 'Assigned Floor'));
            const floorSelect = el('select');
            for (const f of zone.floors || []) {
                const opt = el('option', '', f.name);
                opt.value = f.id;
                if (f.id === cam.floorId) opt.selected = true;
                floorSelect.appendChild(opt);
            }
            floorWrap.appendChild(floorSelect);
            const descF = fieldInput('Description', 'textarea', cam.description || '', true);
            grid.appendChild(nameF.wrap);
            grid.appendChild(floorWrap);
            grid.appendChild(descF.wrap);
            editCard.appendChild(grid);

            const enRow = el('label', 'checkbox-row');
            enRow.style.marginTop = '8px';
            const enCb = document.createElement('input');
            enCb.type = 'checkbox';
            enCb.checked = Boolean(cam.enabled);
            enRow.appendChild(enCb);
            enRow.appendChild(el('span', '', 'Camera enabled'));
            editCard.appendChild(enRow);

            const actions = el('div', 'actions-row');
            if (caps['camera.edit']) {
                const saveBtn = el('button', 'btn btn-primary btn-sm', 'Save Camera');
                saveBtn.type = 'button';
                saveBtn.addEventListener('click', () => runWithBusy(saveBtn, async () => {
                    const res = await window.GtCamApi.rpc('updateCamera', {
                        id: cam.id,
                        name: nameF.input.value,
                        floorId: Number(floorSelect.value),
                        description: descF.input.value,
                        enabled: enCb.checked,
                    });
                    if (res.ok) { notify('Camera updated successfully.', 'success'); onRefresh(); }
                    else notify(res.message || 'Unable to update camera.', 'error');
                }));
                actions.appendChild(saveBtn);
            }
            if (caps['camera.delete']) {
                const delBtn = el('button', 'btn btn-danger btn-sm', 'Delete Registration');
                delBtn.type = 'button';
                delBtn.addEventListener('click', async () => {
                    const confirmed = await window.GtCamDialogs.danger({
                        title: 'Delete Camera Registration',
                        message: `Are you sure you want to remove "${cam.name}"?`,
                        note: 'The original GTA V map object will not be deleted.',
                        confirmText: 'Delete Camera',
                    });
                    if (!confirmed) return;

                    await runWithBusy(delBtn, async () => {
                        const res = await window.GtCamApi.rpc('deleteCamera', { id: cam.id });
                        if (res.ok) {
                            notify('Camera registration deleted successfully.', 'success');
                            onRefresh({ type: 'floor', id: floor.id });
                        } else {
                            notify(res.message || 'Unable to delete camera.', 'error');
                        }
                    });
                });
                actions.appendChild(delBtn);
            }
            editCard.appendChild(actions);
            container.appendChild(editCard);
        }

        if (caps['camera.calibrate'] && cam.lensOffset && cam.rotationOffset) {
            const calCard = el('div', 'panel-card');
            calCard.appendChild(el('h3', '', 'Lens Calibration & Rotation Range'));
            const g1 = el('div', 'form-grid-3');
            const lx = fieldInput('Lens X (m)', 'number', cam.lensOffset.x, false, 'Moves the virtual lens left/right along the camera model local X axis (meters).');
            const ly = fieldInput('Lens Y (m)', 'number', cam.lensOffset.y, false, 'Moves the virtual lens forward/backward along the camera model local Y axis (meters). Negative moves toward the front of typical GTA CCTV props.');
            const lz = fieldInput('Lens Z (m)', 'number', cam.lensOffset.z, false, 'Moves the virtual lens vertically relative to the physical camera model (meters). Positive moves up, negative moves down.');
            g1.appendChild(lx.wrap); g1.appendChild(ly.wrap); g1.appendChild(lz.wrap);
            const g2 = el('div', 'form-grid-3');
            g2.style.marginTop = '8px';
            const rp = fieldInput('Pitch Offset (deg)', 'number', cam.rotationOffset.pitch, false, 'Default upward or downward viewing tilt in degrees. Negative looks down.');
            const rr = fieldInput('Roll Offset (deg)', 'number', cam.rotationOffset.roll, false, 'Sideways roll tilt of the camera image in degrees.');
            const ry = fieldInput('Yaw Offset (deg)', 'number', cam.rotationOffset.yaw, false, 'Default horizontal viewing direction offset in degrees relative to the prop.');
            g2.appendChild(rp.wrap); g2.appendChild(rr.wrap); g2.appendChild(ry.wrap);

            const g3 = el('div', 'form-grid');
            g3.style.marginTop = '8px';
            const lc = fieldInput('Lens Clearance (m)', 'number', cam.lensClearance !== undefined ? cam.lensClearance : 0.16, false, 'Displaces the virtual camera origin forward along the lens direction (0.05 to 0.35 m) to prevent the physical housing from obstructing the view.');
            g3.appendChild(lc.wrap);

            // Compact 90 / 180 horizontal rotation range segmented control
            const rotWrap = el('div', 'field');
            const rotLabelRow = el('div', 'field-label-row');
            rotLabelRow.appendChild(el('label', '', 'Horizontal Rotation Range'));
            if (window.GtCamHelp) {
                rotLabelRow.appendChild(window.GtCamHelp.createIcon(
                    'Horizontal Rotation Range',
                    'Total horizontal angle from the calibrated center. 90 deg allows -45 to +45 deg; 180 deg allows -90 to +90 deg.'
                ));
            }
            rotWrap.appendChild(rotLabelRow);
            const seg = el('div', 'segmented-control');
            let selectedHLimit = (Number(cam.horizontalLimit) >= 67.5) ? 90 : 45;
            const btn90 = el('button', 'seg-btn', '90°');
            const btn180 = el('button', 'seg-btn', '180°');
            btn90.type = 'button';
            btn180.type = 'button';
            const syncSeg = () => {
                btn90.classList.toggle('active', selectedHLimit === 45);
                btn180.classList.toggle('active', selectedHLimit === 90);
            };
            btn90.addEventListener('click', () => { selectedHLimit = 45; syncSeg(); });
            btn180.addEventListener('click', () => { selectedHLimit = 90; syncSeg(); });
            syncSeg();
            seg.appendChild(btn90);
            seg.appendChild(btn180);
            rotWrap.appendChild(seg);
            const modelDefaultDeg = (Number(cam.modelHorizontalLimit) >= 67.5) ? 180 : 90;
            const overrideHint = el('div', 'rule-sub', `Model Default: ${modelDefaultDeg}° | Current: ${selectedHLimit * 2}°${cam.manualCalibration ? ' (Manual override)' : ''}`);
            rotWrap.appendChild(overrideHint);
            g3.appendChild(rotWrap);

            calCard.appendChild(g1);
            calCard.appendChild(g2);
            calCard.appendChild(g3);

            const actions = el('div', 'actions-row');
            const saveCal = el('button', 'btn btn-primary btn-sm', 'Save Calibration');
            saveCal.type = 'button';
            saveCal.addEventListener('click', () => runWithBusy(saveCal, async () => {
                const res = await window.GtCamApi.rpc('updateCamera', {
                    id: cam.id,
                    isCalibration: true,
                    manualCalibration: true,
                    horizontalLimit: selectedHLimit,
                    lensOffset: { x: Number(lx.input.value), y: Number(ly.input.value), z: Number(lz.input.value) },
                    lensClearance: Number(lc.input.value),
                    rotationOffset: { pitch: Number(rp.input.value), roll: Number(rr.input.value), yaw: Number(ry.input.value) },
                });
                if (res.ok) { notify('Calibration saved successfully.', 'success'); onRefresh(); }
                else notify(res.message || 'Unable to save calibration.', 'error');
            }));
            const resetCal = el('button', 'btn btn-sm', 'Reset to Model Defaults');
            resetCal.type = 'button';
            resetCal.addEventListener('click', async () => {
                const confirmed = await window.GtCamDialogs.confirm({
                    title: 'Reset Camera Calibration',
                    message: `Reset lens and orientation offsets for "${cam.name}" back to model defaults?`,
                    confirmText: 'Reset Defaults',
                });
                if (!confirmed) return;

                await runWithBusy(resetCal, async () => {
                    const res = await window.GtCamApi.rpc('updateCamera', {
                        id: cam.id,
                        isCalibration: true,
                        resetCalibration: true,
                    });
                    if (res.ok) { notify('Calibration reset to model defaults.', 'success'); onRefresh(); }
                    else notify(res.message || 'Unable to reset calibration.', 'error');
                });
            });
            actions.appendChild(saveCal);
            actions.appendChild(resetCal);
            calCard.appendChild(actions);
            container.appendChild(calCard);
        }
    }

    return { renderCreateZone, renderRegisterCamera, renderZone, renderFloor, renderCamera };
})();
