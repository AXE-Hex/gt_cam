// GT CAM - Copyright (c) 2026 GT

window.GtCamHelp = (function () {
    let activePopover = null;

    function close() {
        if (activePopover && activePopover.parentNode) {
            activePopover.parentNode.removeChild(activePopover);
        }
        activePopover = null;
    }

    function open(anchor, title, description) {
        close();

        const pop = document.createElement('div');
        pop.className = 'help-popover';
        pop.setAttribute('role', 'tooltip');

        const titleEl = document.createElement('div');
        titleEl.className = 'help-popover-title';
        titleEl.textContent = title;
        const bodyEl = document.createElement('div');
        bodyEl.className = 'help-popover-body';
        bodyEl.textContent = description;

        pop.appendChild(titleEl);
        pop.appendChild(bodyEl);
        document.body.appendChild(pop);

        const rect = anchor.getBoundingClientRect();
        const popRect = pop.getBoundingClientRect();
        let left = rect.left + (rect.width / 2) - (popRect.width / 2);
        let top = rect.bottom + 6;

        if (left < 8) left = 8;
        if (left + popRect.width > window.innerWidth - 8) {
            left = window.innerWidth - popRect.width - 8;
        }
        if (top + popRect.height > window.innerHeight - 8) {
            top = Math.max(8, rect.top - popRect.height - 6);
        }

        pop.style.left = `${left}px`;
        pop.style.top = `${top}px`;
        activePopover = pop;
    }

    function createIcon(title, description) {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'help-icon-btn';
        btn.setAttribute('aria-label', `Help: ${title}`);
        btn.textContent = '?';
        btn.addEventListener('click', (e) => {
            e.stopPropagation();
            if (activePopover && activePopover.dataset && activePopover.dataset.title === title) {
                close();
                return;
            }
            open(btn, title, description);
            if (activePopover) activePopover.dataset.title = title;
        });
        return btn;
    }

    function isOpen() {
        return activePopover !== null;
    }

    document.addEventListener('click', (e) => {
        if (activePopover && !activePopover.contains(e.target)) {
            close();
        }
    });

    return { createIcon, close, isOpen };
})();
