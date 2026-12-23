// GT CAM - Copyright (c) 2026 GT

window.GtCamDialogs = (function () {
    const root = document.getElementById('modal-root');
    const titleEl = document.getElementById('modal-title');
    const bodyEl = document.getElementById('modal-body');
    const footerEl = document.getElementById('modal-footer');
    const closeBtn = document.getElementById('modal-close');

    let activeResolve = null;
    let isSubmitting = false;

    function isOpen() {
        return root && !root.classList.contains('hidden');
    }

    function finish(value) {
        if (!activeResolve) return;
        const resolve = activeResolve;
        activeResolve = null;
        isSubmitting = false;
        root.classList.add('hidden');
        bodyEl.innerHTML = '';
        footerEl.innerHTML = '';
        resolve(value);
    }

    function cancel() {
        if (!isOpen() || isSubmitting) return;
        finish(null);
    }

    function el(tag, className, text) {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined && text !== null) node.textContent = String(text);
        return node;
    }

    function open(options) {
        if (activeResolve) {
            finish(null);
        }

        const opts = options || {};
        titleEl.textContent = opts.title || 'Confirm';
        bodyEl.innerHTML = '';
        footerEl.innerHTML = '';
        isSubmitting = false;

        if (opts.message) {
            bodyEl.appendChild(el('p', 'modal-text', opts.message));
        }

        if (Array.isArray(opts.details) && opts.details.length > 0) {
            const list = el('div', 'modal-details');
            for (const item of opts.details) {
                list.appendChild(el('div', 'modal-detail-item', item));
            }
            bodyEl.appendChild(list);
        }

        if (opts.note) {
            bodyEl.appendChild(el('p', 'modal-note', opts.note));
        }

        let inputEl = null;
        if (opts.input) {
            const wrap = el('div', 'field');
            wrap.style.marginTop = '10px';
            if (opts.input.label) {
                wrap.appendChild(el('label', '', opts.input.label));
            }
            inputEl = document.createElement('input');
            inputEl.type = opts.input.type || 'text';
            inputEl.value = opts.input.value || '';
            inputEl.placeholder = opts.input.placeholder || '';
            wrap.appendChild(inputEl);
            bodyEl.appendChild(wrap);
        }

        return new Promise((resolve) => {
            activeResolve = resolve;

            if (opts.showCancel !== false) {
                const cancelBtn = el('button', 'btn', opts.cancelText || 'Cancel');
                cancelBtn.type = 'button';
                cancelBtn.addEventListener('click', () => cancel());
                footerEl.appendChild(cancelBtn);
            }

            const confirmClass = opts.destructive ? 'btn btn-danger-solid' : 'btn btn-primary';
            const confirmBtn = el('button', confirmClass, opts.confirmText || 'Confirm');
            confirmBtn.type = 'button';
            confirmBtn.addEventListener('click', () => {
                if (isSubmitting) return;
                if (opts.input) {
                    const value = inputEl.value.trim();
                    if (opts.input.required && !value) {
                        inputEl.focus();
                        return;
                    }
                    isSubmitting = true;
                    confirmBtn.disabled = true;
                    finish(value);
                    return;
                }
                isSubmitting = true;
                confirmBtn.disabled = true;
                finish(true);
            });
            footerEl.appendChild(confirmBtn);

            root.classList.remove('hidden');

            // Focus cancel button on destructive actions to avoid accidental confirmation
            if (inputEl) {
                inputEl.focus();
                inputEl.select();
            } else if (opts.destructive && footerEl.firstElementChild) {
                footerEl.firstElementChild.focus();
            } else {
                confirmBtn.focus();
            }
        });
    }

    if (closeBtn) {
        closeBtn.addEventListener('click', () => cancel());
    }

    if (root) {
        root.addEventListener('click', (e) => {
            if (e.target === root) cancel();
        });
    }

    async function confirm(opts) {
        const res = await open({
            title: opts.title || 'Confirm Action',
            message: opts.message,
            details: opts.details,
            note: opts.note,
            confirmText: opts.confirmText || 'Confirm',
            cancelText: opts.cancelText || 'Cancel',
            destructive: Boolean(opts.destructive),
            showCancel: true,
        });
        return res === true;
    }

    function danger(opts) {
        return confirm(Object.assign({}, opts, { destructive: true }));
    }

    function alert(opts) {
        return open({
            title: opts.title || 'Information',
            message: opts.message,
            details: opts.details,
            note: opts.note,
            confirmText: opts.confirmText || 'OK',
            showCancel: false,
        });
    }

    function prompt(opts) {
        return open({
            title: opts.title || 'Input Required',
            message: opts.message,
            confirmText: opts.confirmText || 'Submit',
            cancelText: opts.cancelText || 'Cancel',
            showCancel: true,
            input: {
                label: opts.label,
                value: opts.value,
                placeholder: opts.placeholder,
                required: opts.required !== false,
            },
        });
    }

    return { isOpen, cancel, open, confirm, danger, alert, prompt };
})();
