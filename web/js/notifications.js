// GT CAM - Copyright (c) 2026 GT

window.GtCamNotifications = (function () {
    const container = document.getElementById('toast-container');
    let lastKey = '';
    let lastShownAt = 0;

    function dismiss(node) {
        if (!node || !node.parentNode) return;
        node.parentNode.removeChild(node);
    }

    function show(message, kind, durationMs) {
        if (!container || !message) return;
        const type = kind || 'info';
        const text = String(message);
        const now = Date.now();
        const dedupeKey = `${type}:${text}`;

        // Prevent duplicate toast spam from rapid repeated responses
        if (dedupeKey === lastKey && (now - lastShownAt) < 1500) {
            return;
        }
        lastKey = dedupeKey;
        lastShownAt = now;

        const toast = document.createElement('div');
        toast.className = `toast toast-${type}`;

        const msgEl = document.createElement('span');
        msgEl.className = 'toast-message';
        msgEl.textContent = text;

        const closeBtn = document.createElement('button');
        closeBtn.type = 'button';
        closeBtn.className = 'toast-close';
        closeBtn.setAttribute('aria-label', 'Dismiss');
        closeBtn.textContent = 'x';
        closeBtn.addEventListener('click', () => dismiss(toast));

        toast.appendChild(msgEl);
        toast.appendChild(closeBtn);
        container.appendChild(toast);

        const maxToasts = 4;
        while (container.children.length > maxToasts) {
            dismiss(container.firstElementChild);
        }

        const timeout = durationMs || (type === 'error' ? 6000 : 4000);
        if (timeout > 0) {
            setTimeout(() => dismiss(toast), timeout);
        }
    }

    return {
        show,
        success: (msg, ms) => show(msg, 'success', ms),
        error: (msg, ms) => show(msg, 'error', ms),
        warning: (msg, ms) => show(msg, 'warning', ms),
        info: (msg, ms) => show(msg, 'info', ms),
    };
})();
