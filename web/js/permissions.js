// GT CAM - Copyright (c) 2026 GT

window.GtCamPermissions = (function () {
    function el(tag, className, text) {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined && text !== null) node.textContent = String(text);
        return node;
    }

    async function renderPanel(container, zone, onChanged, notify) {
        const card = el('div', 'panel-card');
        card.appendChild(el('h3', '', 'Zone Access Rules (Inherited by all floors and cameras)'));

        const rules = zone.accessRules || [];
        if (rules.length === 0) {
            card.appendChild(el('div', 'rule-sub', 'No access rules configured. Viewing is denied by default.'));
        } else {
            for (const rule of rules) {
                const row = el('div', 'rule-item');
                const info = el('div', 'rule-meta');
                const title = el('div', '', `${rule.jobId} - ${rule.ruleType.toUpperCase()}`);
                if (!rule.enabled) {
                    const b = el('span', 'badge', 'DISABLED');
                    b.style.marginLeft = '6px';
                    title.appendChild(b);
                }
                if (rule.unresolved) {
                    const b = el('span', 'badge badge-error', 'UNRESOLVED');
                    b.style.marginLeft = '6px';
                    title.appendChild(b);
                }
                info.appendChild(title);

                let detail = 'All members of job';
                if (rule.ruleType === 'grade') detail = `Grades: ${(rule.grades || []).join(', ')}`;
                if (rule.ruleType === 'role') detail = `Roles: ${(rule.roles || []).join(', ')}`;
                if (rule.ruleType === 'permission') detail = `Permissions (${(rule.matchMode || 'any').toUpperCase()}): ${(rule.permissions || []).join(', ')}`;
                info.appendChild(el('div', 'rule-sub', detail));

                if (rule.unresolved && rule.unresolvedReasons && rule.unresolvedReasons.length > 0) {
                    info.appendChild(el('div', 'rule-sub', rule.unresolvedReasons.join(' ')));
                }

                const btns = el('div', 'actions-row');
                btns.style.marginTop = '0';
                const toggleBtn = el('button', 'btn btn-sm', rule.enabled ? 'Disable' : 'Enable');
                toggleBtn.type = 'button';
                toggleBtn.addEventListener('click', async () => {
                    toggleBtn.disabled = true;
                    try {
                        const res = await window.GtCamApi.rpc('updateAccessRule', {
                            id: rule.id,
                            jobId: rule.jobId,
                            ruleType: rule.ruleType,
                            providerId: rule.providerId,
                            matchMode: rule.matchMode,
                            enabled: !rule.enabled,
                            grades: rule.grades,
                            roles: rule.roles,
                            permissions: rule.permissions,
                        });
                        if (res.ok) {
                            notify('Access policy updated successfully.', 'success');
                            onChanged();
                        } else {
                            notify(res.message || 'Unable to update access rule.', 'error');
                        }
                    } finally {
                        toggleBtn.disabled = false;
                    }
                });

                const delBtn = el('button', 'btn btn-sm btn-danger', 'Remove');
                delBtn.type = 'button';
                delBtn.addEventListener('click', async () => {
                    const confirmed = await window.GtCamDialogs.danger({
                        title: 'Remove Access Rule',
                        message: `Remove the ${rule.ruleType.toUpperCase()} access rule for job "${rule.jobId}"?`,
                        note: 'Players matching only this rule will lose viewing access immediately.',
                        confirmText: 'Remove Rule',
                    });
                    if (!confirmed) return;

                    delBtn.disabled = true;
                    try {
                        const res = await window.GtCamApi.rpc('deleteAccessRule', { id: rule.id });
                        if (res.ok) {
                            notify('Access rule removed successfully.', 'success');
                            onChanged();
                        } else {
                            notify(res.message || 'Unable to remove access rule.', 'error');
                        }
                    } finally {
                        delBtn.disabled = false;
                    }
                });

                btns.appendChild(toggleBtn);
                btns.appendChild(delBtn);
                row.appendChild(info);
                row.appendChild(btns);
                card.appendChild(row);
            }
        }

        // Add rule form
        const dirRes = await window.GtCamApi.rpc('getDirectory', {});
        if (!dirRes.ok) {
            card.appendChild(el('div', 'rule-sub', 'Dynamic job directory unavailable.'));
            container.appendChild(card);
            return;
        }

        const form = el('div', '');
        form.style.marginTop = '12px';
        form.style.paddingTop = '12px';
        form.style.borderTop = '1px solid var(--border)';

        const grid = el('div', 'form-grid');
        const jobField = el('div', 'field');
        jobField.appendChild(el('label', '', 'Job'));
        const jobSelect = el('select');
        for (const job of dirRes.data.jobs || []) {
            const opt = el('option', '', `${job.label} (${job.id})`);
            opt.value = job.id;
            jobSelect.appendChild(opt);
        }
        jobField.appendChild(jobSelect);

        const typeField = el('div', 'field');
        typeField.appendChild(el('label', '', 'Rule Type'));
        const typeSelect = el('select');
        [['job', 'Whole Job'], ['grade', 'Specific Grades'], ['role', 'Custom Roles'], ['permission', 'Granular Permissions']].forEach(([v, l]) => {
            const opt = el('option', '', l);
            opt.value = v;
            typeSelect.appendChild(opt);
        });
        typeField.appendChild(typeSelect);

        grid.appendChild(jobField);
        grid.appendChild(typeField);

        const matchField = el('div', 'field full hidden');
        matchField.appendChild(el('label', '', 'Permission Match Mode'));
        const matchSelect = el('select');
        [['any', 'Match ANY selected permission'], ['all', 'Match ALL selected permissions']].forEach(([v, l]) => {
            const opt = el('option', '', l);
            opt.value = v;
            matchSelect.appendChild(opt);
        });
        matchField.appendChild(matchSelect);
        grid.appendChild(matchField);

        const selectorField = el('div', 'field full hidden');
        const selectorLabel = el('label', '', 'Selection');
        const filterInput = el('input');
        filterInput.type = 'text';
        filterInput.placeholder = 'Filter items...';
        const listBox = el('div', 'multi-select-box');
        selectorField.appendChild(selectorLabel);
        selectorField.appendChild(filterInput);
        selectorField.appendChild(listBox);
        grid.appendChild(selectorField);

        form.appendChild(grid);

        let currentItems = [];
        let selectedValues = new Set();
        let selectedProviderId = null;

        function renderMultiList() {
            listBox.innerHTML = '';
            const term = filterInput.value.trim().toLowerCase();
            const filtered = currentItems.filter((item) =>
                !term || String(item.label).toLowerCase().includes(term) || String(item.id).toLowerCase().includes(term)
            );
            if (filtered.length === 0) {
                listBox.appendChild(el('div', 'rule-sub', 'No items available from current framework/providers.'));
                return;
            }
            for (const item of filtered) {
                const row = el('label', 'checkbox-row');
                const cb = document.createElement('input');
                cb.type = 'checkbox';
                cb.checked = selectedValues.has(item.id);
                cb.addEventListener('change', () => {
                    if (cb.checked) selectedValues.add(item.id);
                    else selectedValues.delete(item.id);
                });
                row.appendChild(cb);
                row.appendChild(el('span', '', `${item.label} (${item.id})`));
                listBox.appendChild(row);
            }
        }

        async function refreshChoices() {
            selectedValues.clear();
            selectedProviderId = null;
            const ruleType = typeSelect.value;
            matchField.classList.toggle('hidden', ruleType !== 'permission');
            selectorField.classList.toggle('hidden', ruleType === 'job');
            if (ruleType === 'job' || !jobSelect.value) return;

            const details = await window.GtCamApi.rpc('getJobDetails', { jobId: jobSelect.value });
            if (!details.ok) {
                currentItems = [];
                renderMultiList();
                return;
            }

            if (ruleType === 'grade') {
                selectorLabel.textContent = 'Select Grades (OR)';
                currentItems = details.data.grades || [];
            } else if (ruleType === 'role') {
                selectorLabel.textContent = 'Select Roles (OR)';
                currentItems = details.data.roles || [];
                selectedProviderId = currentItems[0] ? currentItems[0].providerId : null;
            } else if (ruleType === 'permission') {
                selectorLabel.textContent = 'Select Permissions';
                currentItems = details.data.permissions || [];
                selectedProviderId = currentItems[0] ? currentItems[0].providerId : null;
            }
            renderMultiList();
        }

        jobSelect.addEventListener('change', refreshChoices);
        typeSelect.addEventListener('change', refreshChoices);
        filterInput.addEventListener('input', renderMultiList);

        const actions = el('div', 'actions-row');
        const addBtn = el('button', 'btn btn-primary btn-sm', 'Add Access Rule');
        addBtn.type = 'button';
        addBtn.addEventListener('click', async () => {
            addBtn.disabled = true;
            try {
                const ruleType = typeSelect.value;
                const payload = {
                    zoneId: zone.id,
                    jobId: jobSelect.value,
                    ruleType,
                    providerId: selectedProviderId,
                    matchMode: matchSelect.value,
                    enabled: true,
                    grades: ruleType === 'grade' ? Array.from(selectedValues) : [],
                    roles: ruleType === 'role' ? Array.from(selectedValues) : [],
                    permissions: ruleType === 'permission' ? Array.from(selectedValues) : [],
                };
                const res = await window.GtCamApi.rpc('createAccessRule', payload);
                if (res.ok) {
                    notify('Access policy updated successfully.', 'success');
                    onChanged();
                } else {
                    notify(res.message || 'Unable to add access rule.', 'error');
                }
            } finally {
                addBtn.disabled = false;
            }
        });
        actions.appendChild(addBtn);
        form.appendChild(actions);
        card.appendChild(form);
        container.appendChild(card);
    }

    return { renderPanel };
})();
