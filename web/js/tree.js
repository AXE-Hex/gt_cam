// GT CAM - Copyright (c) 2026 GT

window.GtCamTree = (function () {
    const expandedZones = new Set();
    const expandedFloors = new Set();

    function el(tag, className, text) {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined && text !== null) node.textContent = String(text);
        return node;
    }

    function expandAll(zones) {
        for (const z of zones) {
            expandedZones.add(z.id);
            for (const f of z.floors || []) {
                expandedFloors.add(f.id);
            }
        }
    }

    function collapseAll() {
        expandedZones.clear();
        expandedFloors.clear();
    }

    function render(container, zones, query, selected, onSelect) {
        container.innerHTML = '';
        const term = (query || '').trim().toLowerCase();

        if (!zones || zones.length === 0) {
            container.appendChild(el('div', 'empty-state', 'No cameras available.'));
            return;
        }

        let visibleZones = 0;

        for (const zone of zones) {
            const zoneMatches = term === '' || zone.name.toLowerCase().includes(term);
            const matchedFloors = [];

            for (const floor of zone.floors || []) {
                const floorMatches = zoneMatches || floor.name.toLowerCase().includes(term);
                const matchedCams = [];
                for (const cam of floor.cameras || []) {
                    if (floorMatches || cam.name.toLowerCase().includes(term) || (cam.modelName || '').toLowerCase().includes(term)) {
                        matchedCams.push(cam);
                    }
                }
                if (floorMatches || matchedCams.length > 0) {
                    matchedFloors.push({ floor, cameras: matchedCams });
                }
            }

            if (!zoneMatches && matchedFloors.length === 0) continue;
            visibleZones++;

            const zExpanded = term !== '' || expandedZones.has(zone.id);
            const zRow = el('div', 'tree-row');
            if (selected && selected.type === 'zone' && selected.id === zone.id) {
                zRow.classList.add('selected');
            }
            zRow.appendChild(el('span', 'tree-chevron', zExpanded ? 'v' : '>'));
            zRow.appendChild(el('span', 'tree-label', zone.name));
            zRow.appendChild(el('span', 'tree-count', zone.cameraCount || 0));
            zRow.addEventListener('click', () => {
                if (expandedZones.has(zone.id)) expandedZones.delete(zone.id);
                else expandedZones.add(zone.id);
                onSelect({ type: 'zone', id: zone.id, zone });
            });
            container.appendChild(zRow);

            if (!zExpanded) continue;

            for (const entry of matchedFloors) {
                const floor = entry.floor;
                const fExpanded = term !== '' || expandedFloors.has(floor.id);
                const fRow = el('div', 'tree-row tree-indent-1');
                if (selected && selected.type === 'floor' && selected.id === floor.id) {
                    fRow.classList.add('selected');
                }
                fRow.appendChild(el('span', 'tree-chevron', fExpanded ? 'v' : '>'));
                fRow.appendChild(el('span', 'tree-label', floor.name));
                fRow.appendChild(el('span', 'tree-count', entry.cameras.length));
                fRow.addEventListener('click', () => {
                    if (expandedFloors.has(floor.id)) expandedFloors.delete(floor.id);
                    else expandedFloors.add(floor.id);
                    onSelect({ type: 'floor', id: floor.id, zone, floor });
                });
                container.appendChild(fRow);

                if (!fExpanded) continue;

                for (const cam of entry.cameras) {
                    const cRow = el('div', 'tree-row tree-indent-2');
                    if (selected && selected.type === 'camera' && selected.id === cam.id) {
                        cRow.classList.add('selected');
                    }
                    const dot = el('span', `status-dot ${cam.status || 'offline'}`);
                    cRow.appendChild(dot);
                    cRow.appendChild(el('span', 'tree-label', cam.name));
                    cRow.addEventListener('click', () => {
                        onSelect({ type: 'camera', id: cam.id, zone, floor, camera: cam });
                    });
                    container.appendChild(cRow);
                }
            }
        }

        if (visibleZones === 0) {
            container.appendChild(el('div', 'empty-state', 'No matching cameras found.'));
        }
    }

    return { render, expandAll, collapseAll };
})();
