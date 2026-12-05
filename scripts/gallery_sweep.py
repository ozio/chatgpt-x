#!/usr/bin/env python3
"""Screenshot every kit gallery page on the device for review (make gallery-sweep).

Needs a set-up device (make phone-setup), the gallery installed
(make gallery-install) and ImageMagick (brew install imagemagick). Offline: the
gallery has no network, account or session.

For each page in the gallery list it saves:
- the full scenario in light and dark appearance, scrolled screen by screen
  until the page ends;
- the core scenario in light;
- each open=1…5 state (sheet, drawer, variants) that differs from the page,
  in light and dark;
- for open=1 and open=2, a burst of frames from the moment the page opens, to
  check the animation frame by frame;
- a contact sheet per page (<Page>/sheet.png) and index.json.

Output: .artifacts/gallery-sweep/<time>/. Review the sheets, then the frames.

  make gallery-sweep                      every page
  make gallery-sweep PAGES="Form HUD"     some pages
"""
import argparse
import json
import re
import shlex
import subprocess
import sys
import time
from pathlib import Path

R = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(R / 'scripts'))
import phone  # noqa: E402

GALLERY = 'io.ozio.chatgptx.kit'
SAME = 0.01         # share of pixels that may differ (clock, caret, live progress bars) for two screens to count as equal
MAX_SCREENS = 12
BURST = (24, 50)    # frames, milliseconds between them
FONT = next((f for f in ['/System/Library/Fonts/Supplemental/Arial.ttf', '/System/Library/Fonts/Helvetica.ttc',
                         '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'] if Path(f).exists()), None)


def montage(images, tile, width, title, target):
    # ImageMagick has no default font on macOS; name one for the labels.
    subprocess.run(['montage', *(['-font', FONT] if FONT else []), '-label', '%t', *map(str, images),
                    '-tile', tile, '-geometry', '%dx+6+6' % width, '-title', title, str(target)],
                   check=True, capture_output=True)


def gallery_pages():
    """Pages in the gallery list first, then those reachable only by URL."""
    source = (R / 'ios/ui/gallery/CGXGalleryViewController.m').read_text()
    listed = list(dict.fromkeys(re.findall(r'@"CGXGallery(\w+)Page"', source)))
    implemented = set()
    for path in (R / 'ios/ui/gallery').glob('*.m'):
        implemented |= set(re.findall(r'@implementation CGXGallery(\w+)Page\b', path.read_text()))
    return listed + sorted(implemented - set(listed))


def same(a, b):
    p = subprocess.run(['magick', 'compare', '-metric', 'AE', '-fuzz', '3%', str(a), str(b), 'null:'],
                       capture_output=True, text=True)
    match = re.match(r'\s*([\d.e+]+)', p.stderr)
    width, height = phone.png_dimensions(a)
    return bool(match) and float(match.group(1)) <= SAME * width * height


class Crash(RuntimeError):
    pass


class Sweep:
    def __init__(self, device, out):
        self.d, self.out = device, out
        self.helper = device.stage + '/check'

    def url(self, page, **q):
        query = {'size': 2, 'dark': 0, 'scenario': 'full', **q}
        return 'chatgptxkit://page/%s?%s' % (page, '&'.join('%s=%s' % kv for kv in query.items()))

    def open(self, url, wait=2.0):
        self.d.remote(['su', 'mobile', '-c', shlex.join(['/usr/bin/uiopen', url])])
        time.sleep(wait)

    def shot(self, path):
        remote = self.d.stage + '/screen.png'
        if not self.d.helper('screenshot', remote).get('saved'):
            raise RuntimeError('screenshot failed')
        path.parent.mkdir(parents=True, exist_ok=True)
        self.d.copy(self.d.profile['host'] + ':' + remote, path)
        # The next uiopen would relaunch a crashed gallery and hide the crash, so check after every state.
        if self.front() != GALLERY:
            raise Crash('the gallery is not in front after %s (crash?)' % path.stem)
        return path

    def front(self):
        return self.d.helper('state')['frontmostBundle']

    def scan(self, page, folder, name, step, **q):
        """Screens of one state from the top down until the page stops scrolling."""
        shots, y = [], 0
        while len(shots) < MAX_SCREENS:
            self.open(self.url(page, y=y, **q), wait=2.2)
            path = self.shot(folder / ('%s-y%04d.png' % (name, y)))
            if shots and same(shots[-1], path):
                path.unlink()
                break
            shots.append(path)
            y += step
        # Content that grows after the scroll (streams, images) can stop the scan
        # early; the bottom of the page is always taken last.
        if len(shots) < MAX_SCREENS:
            self.open(self.url(page, y=99999, **q), wait=2.4)
            path = self.shot(folder / ('%s-yend.png' % name))
            if any(same(s, path) for s in shots[-2:]):
                path.unlink()
            else:
                shots.append(path)
        return shots

    def burst(self, page, folder, name, **q):
        remote = '%s/burst-%s' % (self.d.stage, name)
        frames, interval = BURST
        command = '%s && %s && %s' % (
            shlex.join(['mkdir', '-p', remote]),
            shlex.join(['su', 'mobile', '-c', shlex.join(['/usr/bin/uiopen', self.url(page, **q)])]),
            shlex.join([self.helper, 'burst', remote, str(frames), str(interval), '400']))
        p = subprocess.run([*self.d.ssh, command], env=self.d.env, stdin=subprocess.DEVNULL,
                           capture_output=True, text=True, timeout=90)
        if p.returncode:
            return None
        if self.front() != GALLERY:
            raise Crash('the gallery is not in front after the %s burst (crash?)' % name)
        target = folder / ('%s-frames' % name)
        target.mkdir(parents=True, exist_ok=True)
        self.d.copy(self.d.profile['host'] + ':' + remote + '/', target, recursive=True)
        pngs = sorted(target.rglob('frame-*.png'))
        times = [f['t'] for f in json.loads(p.stdout)['frames']]
        strip = folder / ('%s-frames.png' % name)
        montage(pngs, '8x', 256, '%s open=%s, %d ms apart' % (page, q.get('open'), interval), strip)
        return {'strip': strip.name, 'frames': len(pngs), 'seconds': times}

    def page(self, page, step):
        folder = self.out / page
        result = {'page': page, 'states': {}}
        full = self.scan(page, folder, 'full-light', step)
        result['states']['full-light'] = [p.name for p in full]
        result['states']['full-dark'] = [p.name for p in self.scan(page, folder, 'full-dark', step, dark=1)]
        core = self.shot_state(page, folder, 'core-light', scenario='core')
        result['states']['core-light'] = [core.name]
        seen = [full[0]]
        for n in range(1, 6):
            light = self.shot_state(page, folder, 'open%d-light' % n, open=n, wait=3.0)
            # Pages without that state show the page itself, or fall back to open=1.
            if any(same(s, light) for s in seen):
                light.unlink()
                continue
            seen.append(light)
            dark = self.shot_state(page, folder, 'open%d-dark' % n, open=n, dark=1, wait=3.0)
            result['states']['open%d' % n] = [light.name, dark.name]
            if n <= 2:
                result['states']['open%d' % n].append(self.burst(page, folder, 'open%d' % n, open=n))
        pngs = sorted(p for p in folder.glob('*.png') if not p.name.endswith('-frames.png'))
        montage(pngs, '6x', 300, page, folder / 'sheet.png')
        result['sheet'] = page + '/sheet.png'
        return result

    def shot_state(self, page, folder, name, wait=2.0, **q):
        self.open(self.url(page, **q), wait=wait)
        return self.shot(folder / (name + '.png'))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('pages', nargs='*', help='page names (default: every page in the gallery list)')
    p.add_argument('--device', help='device profile name from make phone-setup')
    p.add_argument('--profile', type=Path)
    p.add_argument('--output', type=Path)
    a = p.parse_args()
    pages = gallery_pages()
    unknown = [x for x in a.pages if x not in pages]
    if unknown:
        sys.exit('Unknown pages: %s (known: %s)' % (' '.join(unknown), ' '.join(pages)))
    pages = a.pages or pages
    out = (a.output or R / '.artifacts/gallery-sweep' / time.strftime('%Y%m%d-%H%M%S')).resolve()
    out.mkdir(parents=True)
    args = argparse.Namespace(profile=a.profile, device=a.device, udid=None, foreground_bundle=GALLERY)
    args.profile = phone.resolve_profile(args)
    device = phone.Phone(args, out / 'device')
    report = {'pages': []}
    with device.connection():
        with phone.Proxy(device.udid) as proxy:
            if GALLERY not in proxy.apps():
                sys.exit('The gallery is not installed: make gallery-install')
        sweep = Sweep(device, out)
        first = sweep.shot_state(pages[0], out, 'probe')
        width, height = phone.png_dimensions(first)
        first.unlink()
        scale = 2 if min(width, height) in (640, 1536) else 1
        step = height // scale - 160   # overlap keeps rows cut by the edge visible twice
        report.update(device=device.identity, screen=[width, height], scale=scale)
        for i, page in enumerate(pages, 1):
            started = time.monotonic()
            try:
                entry = sweep.page(page, step)
            except Exception as e:  # keep going: one broken page must not hide the rest
                entry = {'page': page, 'error': (type(e).__name__ + ': ' + str(e))[:300]}
            entry['seconds'] = round(time.monotonic() - started)
            report['pages'].append(entry)
            print('%2d/%d %-16s %s' % (i, len(pages), page, entry.get('error') or
                  ' '.join('%s:%d' % (k, len(v)) for k, v in entry['states'].items())), flush=True)
            (out / 'index.json').write_text(json.dumps(report, indent=1, default=str) + '\n')
    print(out)
    return 1 if any('error' in e for e in report['pages']) else 0


if __name__ == '__main__':
    sys.exit(main())
