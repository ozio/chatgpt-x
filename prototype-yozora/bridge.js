(function () {
    'use strict';

    const expectedURL = 'https://localhost:19443/fixture';
    if (window !== window.top || location.href !== expectedURL ||
        !window.isSecureContext || document.contentType !== 'text/html' ||
        document.documentElement.dataset.probeReady !== 'true') {
        return 'fixture_document_invalid';
    }

    const encoder = new TextEncoder();
    if (encoder.encode('Yozora').length !== 6 || !(new Map()).set('ok', 6).has('ok') ||
        typeof Promise !== 'function' || typeof crypto.getRandomValues !== 'function') {
        return 'fixture_javascript_invalid';
    }

    let attempt = null;
    window.probeBridge = {
        begin(nonce) {
            const active = { nonce, phase: 'starting' };
            attempt = active;
            fetch('/fixture-key', { cache: 'no-store', credentials: 'omit', redirect: 'error' })
                .then(response => {
                    if (!response.ok) throw new Error('fixture response');
                    return response.json();
                })
                .then(value => {
                    if (attempt !== active) return;
                    if (value.marker !== 'local') throw new Error('fixture marker');
                    active.key = 'fixture-key-' + nonce;
                    active.phase = 'requirements';
                })
                .catch(() => { if (attempt === active) active.phase = 'failed'; });
            return 'started';
        },
        take(nonce) {
            if (!attempt || nonce !== attempt.nonce) return '';
            const result = JSON.stringify({
                nonce, phase: attempt.phase, p: attempt.key, headers: attempt.headers
            });
            if (attempt.phase === 'requirements') {
                attempt.phase = 'awaiting_requirements';
                delete attempt.key;
            } else if (attempt.phase === 'ready') {
                attempt.phase = 'finished';
                delete attempt.headers;
            }
            return result;
        },
        supply(nonce, requirements) {
            if (!attempt || nonce !== attempt.nonce || attempt.phase !== 'awaiting_requirements' ||
                requirements.token !== 'fixture-response-' + nonce) return 'rejected';
            attempt.headers = {
                'OpenAI-Sentinel-Chat-Requirements-Token': 'fixture-header-' + nonce
            };
            attempt.phase = 'ready';
            return 'accepted';
        },
        cancel(nonce) {
            if (attempt && nonce === attempt.nonce) attempt = null;
            return 'cancelled';
        }
    };
    return 'installed';
})();
