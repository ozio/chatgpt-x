#!/usr/bin/env python3
"""End-to-end check of ChatGPT X on the device with offline fixtures (make e2e).

1. Builds an acceptance package (the app plus offline fixtures) and installs it
   over the current app with the usual deploy safeguards: the session, the draft
   and the data stay, and the data is backed up first.
2. Drives the app through the in-app acceptance actor (ios/chat/CGXChatAcceptance.m):
   each step observes the screen, acts on a named control or fixture, checks the
   resulting state and takes a screenshot. Every conversation step runs inside a
   fixture with a local backend: nothing is sent to the service.
3. Builds and installs the ordinary app again, which removes the actor's key.

The only account traffic is what any launch does with the existing session
(restoring it, listing history): two launches per run. A rate limit, security
challenge or sign-in prompt stops the run. Never sign in, sign out or send here.

Needs a signed-in app on a set-up device (make phone-setup). Output, screenshots
and report.json go to .artifacts/e2e/<time>/.

  make e2e                     every scenario
  make e2e ONLY=chat-models    some scenarios (names: --list)
"""
import argparse
import json
import shlex
import subprocess
import sys
import time
import traceback
import uuid
from pathlib import Path

R = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(R / 'scripts'))
import phone  # noqa: E402

STOP_ISSUES = {'rate_limited', 'service_challenge', 'access_denied', 'auth_failed', 'not_authenticated', 'login_required'}


class Failed(Exception):
    pass


class Actor:
    """Talks to CGXChatAcceptance through two files in the app's Documents."""

    def __init__(self, device, docs, key, out):
        self.d, self.docs, self.key, self.out = device, docs, key, out
        self.fixture = None     # the open fixture; conversation input is refused outside one
        self.shots = 0

    def send(self, action, timeout=15, **fields):
        command = {'key': self.key, 'id': uuid.uuid4().hex, 'action': action, **fields}
        data = json.dumps(command)
        if len(data) > 4000:
            raise Failed('command too large')
        target = self.docs + '/ChatUIAcceptanceCommand.json'
        script = 'cat > {t}.tmp && chown mobile:mobile {t}.tmp && chmod 600 {t}.tmp && mv -f {t}.tmp {t}'.format(t=shlex.quote(target))
        subprocess.run([*self.d.ssh, script], input=data, text=True, env=self.d.env, capture_output=True,
                       check=True, timeout=30)
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            time.sleep(0.35)
            p = subprocess.run([*self.d.ssh, 'cat ' + shlex.quote(self.docs + '/ChatUIAcceptanceResult.json')],
                               env=self.d.env, capture_output=True, text=True, timeout=30)
            try:
                result = json.loads(p.stdout)
            except ValueError:
                continue
            if result.get('id') == command['id']:
                result.pop('id')
                return result
        raise Failed('no answer to %s within %ds' % (action, timeout))

    def observe(self):
        result = self.send('observe')
        if not result.get('ok'):
            raise Failed('observe: %s' % result)
        return result['observation']

    def act(self, action, expect_ok=True, **fields):
        """Observe, then act with that observation (the actor refuses stale ones)."""
        if action in ('tap', 'input', 'focus', 'select', 'switch') and fields.get('target', '').startswith('chat.') \
                and not self.fixture and fields.get('target') not in SAFE_OUTSIDE_FIXTURE:
            raise Failed('refusing %s on %s outside a fixture' % (action, fields.get('target')))
        if self.fixture and fields.get('target') in ('chat.send', 'chat.composer'):
            # Make sure the composer belongs to the fixture, not to the real conversation.
            if not self.send(self.fixture + '_fixture_state', snapshot=self.observe()['snapshot'], page='state').get('ok'):
                raise Failed('the %s fixture is not open; refusing %s' % (self.fixture, fields['target']))
        observation = self.observe()
        if action in ('tap', 'input', 'focus', 'select', 'switch'):
            ids = [n['id'] for n in observation['nodes']]
            if fields['target'] not in ids:
                raise Failed('%s not on screen (have: %s)' % (fields['target'], ', '.join(sorted(set(ids)))[:600]))
        result = self.send(action, snapshot=observation['snapshot'], **fields)
        if expect_ok and not result.get('ok'):
            raise Failed('%s %s -> %s' % (action, fields, json.dumps(result)[:400]))
        return result

    def nodes(self):
        return {n['id']: n for n in self.observe()['nodes']}

    def shot(self, name):
        self.shots += 1
        return str(self.d.capture('%02d-%s.png' % (self.shots, name)).relative_to(self.out))

    def state(self):
        return self.d.app_state(self.d.own())

    def wait(self, check, what, timeout=20):
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            last = check()
            if last:
                return last
            time.sleep(0.5)
        raise Failed('timed out waiting for ' + what)


# Controls that only navigate the real app's own screens (no account action).
SAFE_OUTSIDE_FIXTURE = {'chat.history.table'}


def service_stop(state):
    issues = [state.get('web', {}).get('issue'), state.get('sessionDiagnostics', {}).get('issue')]
    return next((i for i in issues if i in STOP_ISSUES), None)


# ---- scenarios ---------------------------------------------------------------

def scenario_launch(a, log):
    """The signed-in app: conversation screen, drawer, a UI-only sign-out rehearsal."""
    s = a.state()
    log['screen'] = s.get('ui', {}).get('screen')
    if not s.get('session', {}).get('authenticated'):
        raise Failed('the app is not signed in')
    log['shots'] = [a.shot('launch')]
    a.act('ui_reveal', value=True)
    time.sleep(0.6)
    log['shots'].append(a.shot('drawer-open'))
    a.act('ui_reveal', value=False)
    time.sleep(0.6)
    # UI only: the session stays; ui_restore_session puts the real summary back.
    r = a.act('ui_fake_signout')
    log['signedOutScreen'] = r.get('screen')
    time.sleep(0.8)
    log['shots'].append(a.shot('welcome'))
    r = a.act('ui_restore_session')
    log['restoredScreen'] = r.get('screen')
    time.sleep(0.8)
    log['shots'].append(a.shot('restored'))
    if not a.state().get('session', {}).get('authenticated'):
        raise Failed('session summary not restored')


def scenario_login_layout(a, log):
    """The real sign-in frame and waiting notice, with networking disabled."""
    a.act('login_layout_open')
    try:
        time.sleep(0.8)
        log['shots'] = [a.shot('login-layout')]
        a.act('login_layout_check')
    finally:
        a.act('login_layout_close')
        time.sleep(0.5)


def scenario_chat_models(a, log):
    """Composer, send, answer, pending and rejected generation, with a local backend."""
    r = a.act('chat_models_fixture_open')
    a.fixture = 'chat_models'
    try:
        time.sleep(1.0)
        log['shots'] = [a.shot('models-open')]
        log['modes'] = {}
        # The fixture refuses a mode change while a generation is active, so the
        # pending one goes last; closing the fixture cancels it.
        for mode, text in [('success', 'Plan a weekend in Kazan'),
                           ('generation-rejected', 'This one is refused'),
                           ('generation-pending', 'Think about it slowly')]:
            r = a.act('chat_models_fixture_mode', mode=mode)
            a.act('focus', target='chat.composer')
            a.act('input', target='chat.composer', text=text)
            a.act('tap', target='chat.send')
            time.sleep(2.5)
            state = a.act('chat_models_fixture_state', expect_ok=False)
            ui = state.get('ui', {}).get('conversation', state.get('ui', {}))
            log['modes'][mode] = {'plans': state.get('plans'), 'lastPlanOperation': state.get('lastPlanOperation'),
                                  'phase': ui.get('phase'), 'messages': ui.get('messageCount', ui.get('messages')),
                                  'sending': ui.get('sending')}
            log['shots'].append(a.shot('models-' + mode))
        if log['modes']['success']['plans'] in (None, 0):
            raise Failed('the send did not reach the fixture backend')
    finally:
        a.act('chat_models_fixture_close', expect_ok=False)
        a.fixture = None
        time.sleep(0.8)


def scenario_conversation_media(a, log):
    """The production conversation UI with media, code and sheets on a local backend."""
    a.act('conversation_media_fixture_open')
    a.fixture = 'conversation_media'
    try:
        time.sleep(1.5)
        def media():
            return a.act('conversation_media_fixture_state')

        def saved_audio():
            asset = media()['assets']['audio']
            return asset if asset.get('vaultPresent') else None

        log['state'] = media()
        log['shots'] = [a.shot('media-top')]
        for part in ['code', 'image', 'file', 'playback', 'top']:
            if part == 'playback':
                # Only saved WAV files have a player. Keep the tap scoped to
                # the fixture and check the bytes before starting device audio.
                if media().get('fixture') != 'conversation-media':
                    raise Failed('media fixture closed before the WAV download')
                a.act('tap', target='chat.file.download')
                audio = a.wait(saved_audio, 'local WAV download')
                if not audio['fileSHA256'] == audio['vaultSHA256'] == audio['expectedSHA256']:
                    raise Failed('downloaded WAV does not match the vault')
            r = a.act('conversation_media_fixture_scroll', expect_ok=False, part=part)
            log.setdefault('scroll', {})[part] = r.get('ok')
            if not r.get('ok'):
                raise Failed('missing media part: ' + part)
            time.sleep(0.6)
            if part == 'playback':
                hierarchy = media()['playerHierarchy']
                if not hierarchy['ok'] or hierarchy['shownInTable'] != 1:
                    raise Failed('WAV player missing from the conversation')
                a.act('tap', target='chat.media-fixture.playback.play')
                try:
                    first = media()['platform']['player']
                    time.sleep(0.7)
                    second = media()['platform']['player']
                    log['wav'] = [first['position'], second['position']]
                    if second['state'] != 'playing' or second['position'] <= first['position']:
                        raise Failed('WAV playback did not advance')
                    log['shots'].append(a.shot('media-playing'))
                finally:
                    a.act('tap', target='chat.media-fixture.playback.stop')
                if media()['platform']['player']['state'] != 'stopped':
                    raise Failed('WAV playback did not stop')
            log['shots'].append(a.shot('media-' + part))
    finally:
        a.act('conversation_media_fixture_close')
        a.fixture = None
        time.sleep(0.8)


def scenario_operation_controls(a, log):
    """Send with a finished, refused and still thinking generation; inline code rendering."""
    a.act('operation_controls_fixture_open')
    a.fixture = 'operation_controls'
    try:
        time.sleep(1.0)
        log['modes'] = {}
        log['shots'] = []
        # "thinking" stays active, so it goes last.
        for mode in ['success', 'rejected', 'render', 'thinking']:
            r = a.act('operation_controls_fixture_mode', mode=mode)
            sends = r.get('sendCalls', 0)
            a.act('input', target='chat.composer', text='Offline check: ' + mode)
            a.act('tap', target='chat.send')
            time.sleep(1.5)
            r = a.act('operation_controls_fixture_state', expect_ok=False)
            log['modes'][mode] = {k: r.get(k) for k in ('mode', 'sendCalls', 'active', 'inlineCodeRuns', 'rawInlineBackticks')}
            if r.get('sendCalls', 0) <= sends:
                raise Failed('send in mode %s did not reach the fixture' % mode)
            log['shots'].append(a.shot('controls-' + mode))
            if mode == 'render' and (not r.get('inlineCodeRuns') or r.get('rawInlineBackticks')):
                raise Failed('inline code was not rendered')
    finally:
        a.act('operation_controls_fixture_close', expect_ok=False)
        a.fixture = None
        time.sleep(0.8)


def scenario_codex(a, log):
    """Codex screens on the fixture backend: tasks, a task, approvals, files."""
    a.act('codex_fixture_open')
    a.fixture = 'codex'
    try:
        time.sleep(1.5)
        log['pages'] = {}
        log['shots'] = [a.shot('codex-open')]
        for page in ['task', 'act:plan', 'act:approval', 'files', 'goals', 'policy', 'subagents', 'agent-history', 'pair']:
            r = a.act('codex_fixture_state', expect_ok=False, page=page)
            if not r.get('ok'):
                raise Failed('codex page %s: %s' % (page, json.dumps(r)[:300]))
            log['pages'][page] = {k: r.get(k) for k in list(r)[:12]}
            time.sleep(1.0)
            log['shots'].append(a.shot('codex-' + page.replace(':', '-')))
    finally:
        a.act('codex_fixture_close', expect_ok=False)
        a.fixture = None
        time.sleep(0.8)


def scenario_voice(a, log):
    """The voice screen on a synthetic realtime runtime: start, mute, interrupt, end."""
    a.act('voice_fixture_open')
    a.fixture = 'voice'
    try:
        time.sleep(1.5)
        log['steps'] = {}
        log['shots'] = [a.shot('voice-open')]
        steps = [('voice_fixture_state', None), ('voice_fixture_phase', 'speaking'), ('voice_fixture_tap', 'chat.voice.orb'),
                 ('voice_fixture_tap', 'chat.voice.microphone'), ('voice_fixture_tap', 'chat.voice.microphone'),
                 ('voice_fixture_phase', 'paused'), ('voice_fixture_tap', 'chat.voice.sound'),
                 ('voice_fixture_tap', 'chat.voice.end')]
        for action, value in steps:
            r = a.act(action, value=value)
            name = (value or action).replace('chat.voice.', '').replace('voice_fixture_', '')
            log['steps'][name] = {k: r.get(k) for k in ('starts', 'mutes', 'resumes', 'interruptions', 'endings', 'endDelegateCalled', 'accessibilityLabels')}
            time.sleep(0.8)
            log['shots'].append(a.shot('voice-' + name))
        if not log['steps']['end'].get('endDelegateCalled'):
            raise Failed('ending the voice conversation did not reach its delegate')
    finally:
        a.act('voice_fixture_close', expect_ok=False)
        a.fixture = None
        time.sleep(0.8)


def scenario_long_chat(a, log):
    """A synthetic local conversation of 400 messages opens and renders.

    It stays in front; the run puts the user's conversation back at the end."""
    r = a.act('ui_perf_open', value=400)
    log['messages'] = r.get('messages')
    if log['messages'] != 400:
        raise Failed('the synthetic conversation has %s messages, not 400' % log['messages'])
    time.sleep(2.0)
    log['shots'] = [a.shot('long-chat')]


SCENARIOS = {
    'launch': scenario_launch,
    'login-layout': scenario_login_layout,
    'chat-models': scenario_chat_models,
    'conversation-media': scenario_conversation_media,
    'operation-controls': scenario_operation_controls,
    'codex': scenario_codex,
    'voice': scenario_voice,
    'long-chat': scenario_long_chat,
}


def build(acceptance):
    """A fresh package; the acceptance one gets the next build number, the ordinary one after it."""
    number = phone.next_build()
    kind = 'acceptance' if acceptance else 'ordinary'
    out = R / '.artifacts/phone-theos-20261110' / ('%s%d' % (kind, number))
    while out.exists():
        number += 1
        out = R / '.artifacts/phone-theos-20261110' / ('%s%d' % (kind, number))
    subprocess.run([sys.executable, str(R / 'scripts/build-chat.py'), '--output', str(out), '--build-number', str(number),
                    *(['--acceptance'] if acceptance else [])], cwd=R, check=True, stdout=subprocess.DEVNULL)
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--only', action='append', help='scenario name (repeatable)')
    p.add_argument('--list', action='store_true')
    p.add_argument('--device')
    p.add_argument('--profile', type=Path)
    p.add_argument('--keep-acceptance', action='store_true',
                   help='leave the acceptance build installed (reinstall the ordinary one with make phone)')
    a = p.parse_args()
    if a.list:
        print('\n'.join(SCENARIOS))
        return 0
    chosen = [n for n in SCENARIOS if not a.only or n in a.only]
    if not chosen:
        sys.exit('No scenario matches; see --list')
    out = R / '.artifacts/e2e' / time.strftime('%Y%m%d-%H%M%S')
    out.mkdir(parents=True)
    print('Building the acceptance package…', flush=True)
    acceptance = build(True)
    meta = phone.require_current(acceptance, allow_acceptance=True)
    args = argparse.Namespace(profile=a.profile, device=a.device, udid=None, acceptance=True,
                              recover_rejected=None, conversation_id=None, foreground_bundle=None)
    args.profile = phone.resolve_profile(args)
    report = {'acceptanceBuild': meta['bundleVersion'], 'scenarios': {}}
    device = phone.Phone(args, out)
    failed = False
    with device.connection():
        before = device.app_state(device.own())
        if not before.get('session', {}).get('authenticated'):
            sys.exit('The app on the device is not signed in; sign in by hand first (e2e never signs in).')
        conversation = before.get('ui', {}).get('conversation', {})
        original = conversation.get('conversationId') if conversation.get('hasConversation') else None
        print('Installing build %s (acceptance)…' % meta['bundleVersion'], flush=True)
        report['install'] = device.deploy(acceptance, meta)
        key = (out / 'private-acceptance-key').read_text().strip()
        docs = device.own()['Path'].removesuffix('/ChatGPTX.app') + '/Documents'
        actor = Actor(device, docs, key, out)
        try:
            for name in chosen:
                log = {}
                started = time.monotonic()
                try:
                    SCENARIOS[name](actor, log)
                    log['ok'] = True
                except Exception as e:
                    failed = True
                    log.update(ok=False, error='%s: %s' % (type(e).__name__, e), trace=traceback.format_exc()[-1500:])
                    if actor.fixture:
                        try:
                            actor.act(actor.fixture + '_fixture_close', expect_ok=False)
                        except Exception:
                            pass
                        actor.fixture = None
                log['seconds'] = round(time.monotonic() - started, 1)
                report['scenarios'][name] = log
                print('%s %-20s %5.1fs %s' % ('ok  ' if log['ok'] else 'FAIL', name, log['seconds'], log.get('error', '')), flush=True)
                (out / 'report.json').write_text(json.dumps(report, indent=1, default=str) + '\n')
                stop = service_stop(actor.state())
                if stop:
                    report['stopped'] = stop
                    print('Service stop: %s. Ending the run.' % stop, flush=True)
                    break
        finally:
            # Scenarios leave a fixture or synthetic conversation in front; the reinstall
            # reopens whatever is in front, so put the user's conversation back first.
            try:
                actor.act('ui_pop')
                actor.act('ui_open_conversation', value=original)
                actor.wait(lambda: actor.state().get('ui', {}).get('conversation', {}).get('conversationId') == original
                           if original else not actor.state().get('ui', {}).get('conversation', {}).get('hasConversation'),
                           'the original conversation in front')
                report['conversationRestored'] = True
            except Exception as e:
                report['conversationRestored'] = '%s: %s' % (type(e).__name__, e)
                failed = True
            if not a.keep_acceptance:
                print('Reinstalling the ordinary app…', flush=True)
                ordinary = build(False)
                ometa = phone.require_current(ordinary)
                device.args.acceptance = False
                restore = phone.Phone(device.args, out / 'restore')
                restore.stage, restore.ssh, restore.scp = device.stage, device.ssh, device.scp
                report['restored'] = restore.deploy(ordinary, ometa)
            (out / 'report.json').write_text(json.dumps(report, indent=1, default=str) + '\n')
    print(out)
    return 1 if failed or report.get('stopped') else 0


if __name__ == '__main__':
    sys.exit(main())
