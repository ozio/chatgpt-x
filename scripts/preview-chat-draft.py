#!/usr/bin/env python3
"""Stage one English test draft for the next new chat. Does not send or open a chat."""
import argparse
import hashlib
from pathlib import Path
import time

import phone

PROMPTS = {
    'code': ('How does a ring buffer work on a tiny synth? Show a compact C example with a '
             'power-of-two mask, then a 3-row table tracing the wrap. Keep it under 120 words.'),
    'music': ('What made the original LADYBABY sound so strange? Compare Nippon Manju, '
              'Age-Age Money and Renge Chance in a short listening guide. Include Japanese '
              'titles, one musical detail per track and a band photo if available.'),
    'image': ('Generate a square illustration of a tiny Japanese record shop inside a transparent '
              'cassette tape. Isometric cutaway, glowing amber windows, teal night, rain, vinyl '
              'bins and a sleeping calico cat. Hand-painted details, no text.'),
    'diagram': ('How does a Game Boy draw one scanline? Give me a compact Mermaid flowchart '
                'with 4 nodes, then a small table of the timing in dots. Keep it concise.'),
    'plot': ('Use Python to plot a Lissajous curve with a 3:2 frequency ratio. Color the line '
             'by time on midnight blue. Show the plot, its equations in LaTeX and a link to '
             'download the PNG. Keep the explanation to two sentences.'),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--device', required=True)
    parser.add_argument('example', choices=PROMPTS)
    args = parser.parse_args()
    args.profile = args.udid = None
    args.profile = phone.resolve_profile(args)
    run = phone.R / '.artifacts' / 'preview-drafts' / str(time.time_ns())
    device = phone.Phone(args, run)
    text = PROMPTS[args.example]
    with device.connection():
        if device.helper('state')['frontmostBundle'] != phone.BUNDLE:
            parser.error('Open ChatGPT X first.')
        docs = Path(device.own()['Path']).parent / 'Documents'
        target = str(docs / 'ChatGPTXDeploymentDraft.json')
        device.remote(['test', '!', '-e', target])
        local = run / 'draft.json'
        phone.private_json(local, dict(schema=1, conversationId=None, text=text,
                                      textSHA256=hashlib.sha256(text.encode()).hexdigest()))
        staged = device.stage + '/draft'
        device.copy(local, device.profile['host'] + ':' + staged)
        device.remote(['chmod', '600', staged])
        device.remote(['chown', 'mobile:mobile', staged])
        # Linking is atomic and refuses to replace an existing deployment draft.
        device.remote(['ln', staged, target])
        device.remote(['rm', staged])
    print('Open New chat, then verify the draft. Nothing has been sent.')


if __name__ == '__main__':
    main()
