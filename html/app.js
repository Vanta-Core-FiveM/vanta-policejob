// vanta-policejob page: list menus, the one-value input, the fingerprint scanner and the camera overlays.
(() => {
    const $ = (s) => document.querySelector(s);
    const esc = (t) => String(t ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
    const IN_GAME = typeof window.GetParentResourceName === 'function';
    const post = (event, data) =>
        IN_GAME
            ? fetch(`https://${GetParentResourceName()}/${event}`, { method: 'POST', body: JSON.stringify(data || {}) }).catch(() => {})
            : console.log('[preview]', event, data);
    const head = (title, iconName) => `
        <header class="pol-head"><h3>${icon(iconName || 'shield')}${esc(title)}</h3>
        <button type="button" class="pol-close" data-close title="Close">${icon('x')}</button></header>`;

    // ── list menu ──
    function menu(d) {
        const el = $('#menu');
        el.classList.toggle('is-hidden', !d.show);
        if (!d.show) return;
        const items = d.items || [];
        el.innerHTML = `
            <div class="v-panel pol-card">
                ${head(d.title)}
                <div class="pol-list">
                    ${items.map((item, i) => `
                        <button type="button" class="pol-item" data-index="${i + 1}">
                            <strong>${esc(item.label)}</strong>${item.sub ? `<small>${esc(item.sub)}</small>` : ''}
                        </button>`).join('') || '<p class="pol-empty">Nothing here</p>'}
                </div>
            </div>`;
    }

    $('#menu').addEventListener('click', (e) => {
        if (e.target.closest('[data-close]')) return post('close');
        const item = e.target.closest('[data-index]');
        if (item) post('menuSelect', { index: Number(item.dataset.index) });
    });

    // ── input dialog ──
    function input(d) {
        const el = $('#input');
        el.classList.toggle('is-hidden', !d.show);
        if (!d.show) return;
        const isNumber = d.type !== 'text';
        const range = isNumber && d.max ? `<p class="pol-hint">${esc(d.min ?? 1)} – ${esc(d.max)}</p>` : '';
        el.innerHTML = `
            <div class="v-panel pol-card">
                ${head(d.title)}
                <form>
                    <label>${esc(d.label)}
                        <input name="value" type="${isNumber ? 'number' : 'text'}" ${isNumber ? `min="${Number(d.min) || 1}" ${d.max ? `max="${Number(d.max)}"` : ''} step="1"` : 'maxlength="60"'} required autocomplete="off">
                    </label>
                    ${range}
                    <button type="submit" class="pol-submit">${esc(d.submit || 'Submit')}</button>
                </form>
            </div>`;
        el.querySelector('input').focus();
    }

    $('#input').addEventListener('submit', (e) => {
        e.preventDefault();
        const field = e.target.querySelector('input');
        if (!field.checkValidity()) return field.reportValidity();
        post('inputSubmit', { value: field.type === 'number' ? Number(field.value) : field.value });
    });
    $('#input').addEventListener('click', (e) => {
        if (e.target.closest('[data-close]')) post('close');
    });

    // ── fingerprint scanner ──
    function fingerprint(d) {
        const el = $('#fingerprint');
        el.classList.toggle('is-hidden', !d.show);
        if (!d.show) return;
        el.innerHTML = `
            <div class="v-panel pol-card">
                ${head('Fingerprint scanner', 'fingerprint')}
                <button type="button" class="pol-pad ${d.id ? 'is-scanned' : ''}" data-scan title="Place finger">${icon('fingerprint')}</button>
                <div class="pol-result"><span>Fingerprint ID</span><strong>${d.id ? esc(d.id) : 'No result'}</strong></div>
            </div>`;
    }

    $('#fingerprint').addEventListener('click', (e) => {
        if (e.target.closest('[data-close]')) return post('closeFingerprint');
        if (e.target.closest('[data-scan]')) post('doFingerScan');
    });

    // ── security camera ──
    function camera(d) {
        const el = $('#cam');
        el.classList.toggle('is-hidden', !d.show);
        if (!d.show) return;
        const now = new Date();
        const date = `${now.getDate()}/${now.getMonth() + 1}/${now.getFullYear()}`;
        el.classList.toggle('is-offline', !d.connected);
        el.innerHTML = d.connected
            ? `<div class="cam-label">${esc(d.label)}</div><div class="cam-date">${esc(date)}</div><div class="cam-time">${esc(d.time)}</div>
               <div class="cam-ip">145.101.0.${esc(d.id)}</div><div class="cam-state">Connected</div><div class="cam-rec">Rec</div>`
            : `<div class="cam-label">Error #400: bad request</div><div class="cam-ip">145.101.0.${esc(d.id)}</div><div class="cam-state">Connection failed</div>`;
    }

    // ── helicopter camera ──
    function heli(d) {
        const el = $('#heli');
        if (d.open !== undefined) {
            el.classList.toggle('is-hidden', !d.open);
            if (!d.open) el.classList.remove('has-info');
            if (d.open && !el.innerHTML) {
                el.innerHTML = `<div class="heli-box"></div><div class="heli-scan"><span style="height:0%"></span></div>
                    <div class="heli-info"><div class="heli-model"></div><div class="heli-plate"></div><div class="heli-street"></div><div class="heli-speed"></div></div>`;
            }
        }
        const bar = el.querySelector('.heli-scan span');
        if (d.scan !== undefined && bar) bar.style.height = `${Math.max(0, Math.min(100, Number(d.scan) || 0))}%`;
        if (d.info === false) el.classList.remove('has-info');
        if (d.info) {
            el.classList.add('has-info');
            if (bar) bar.style.height = '100%';
            el.querySelector('.heli-model').textContent = `Model: ${d.info.model ?? ''}`;
            el.querySelector('.heli-plate').textContent = `Plate: ${d.info.plate ?? ''}`;
            el.querySelector('.heli-street').textContent = d.info.street ?? '';
            el.querySelector('.heli-speed').textContent = `${Number(d.info.speed) || 0} km/h`;
        }
    }

    window.addEventListener('keydown', (e) => {
        if (e.key !== 'Escape') return;
        if (!$('#fingerprint').classList.contains('is-hidden')) post('closeFingerprint');
        else if (!$('#menu').classList.contains('is-hidden') || !$('#input').classList.contains('is-hidden')) post('close');
    });

    const handlers = { menu, input, fingerprint, camera, heli };
    // The camera scripts still send qb-policejob's message types
    const legacy = {
        enablecam: (d) => camera({ show: true, label: d.label, id: d.id, connected: d.connected, time: d.time }),
        disablecam: () => camera({ show: false }),
        heliopen: () => heli({ open: true, scan: 0 }),
        heliclose: () => heli({ open: false, scan: 0 }),
        heliscan: (d) => heli({ scan: d.scanvalue }),
        heliupdateinfo: (d) => heli({ info: d }),
        disablescan: () => heli({ info: false }),
    };
    window.addEventListener('message', (e) => {
        const d = e.data || {};
        if (handlers[d.action]) handlers[d.action](d.data || {});
        else if (legacy[d.type]) legacy[d.type](d);
    });

    // Outside the game: sample screens to check the layout (?menu, ?input, ?fingerprint, ?cam, ?heli)
    if (!IN_GAME) {
        document.body.style.background = 'linear-gradient(180deg, #4b5563, #1f2937)';
        const q = location.search.slice(1) || 'menu';
        if (q === 'menu') menu({ show: true, title: 'Police Vehicles', items: [{ label: 'Police Car 1', sub: 'police' }, { label: 'Police Car 2', sub: 'police2' }, { label: '<b>escaped</b>', sub: 'sheriff' }] });
        if (q === 'input') input({ show: true, title: 'Jail time', label: 'Time in months', type: 'number', min: 1, max: 120, submit: 'Submit' });
        if (q === 'fingerprint') fingerprint({ show: true, id: 'AB123456' });
        if (q === 'cam') camera({ show: true, label: 'Pacific Bank CAM#1', id: 1, connected: true, time: '14:32' });
        if (q === 'heli') { heli({ open: true, scan: 60 }); heli({ info: { model: 'Sultan', plate: '01AGB123', street: 'Spanish Ave | Lagunas Pl', speed: 88 } }); }
    }

    // Accent colour from vanta-core
    if (IN_GAME) {
        fetch(`https://${GetParentResourceName()}/vantaAccent`, { method: 'POST', body: '{}' })
            .then((r) => r.json())
            .then((d) => {
                if (d && typeof d.accent === 'string' && /^#[0-9a-f]{3,8}$/i.test(d.accent)) {
                    document.documentElement.style.setProperty('--v-accent', d.accent);
                }
            })
            .catch(() => {});
    }
})();
