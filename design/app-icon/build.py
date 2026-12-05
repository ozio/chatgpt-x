#!/usr/bin/env python3
"""Writes ChatGPTX-icon.svg: the ChatGPT X Home Screen icon in the iOS 6 style.

The mark is engraved into an emerald lacquer tile: a dark carved channel with an
inner shadow along its upper wall, a light lip along its lower edge, fine grain,
a vignette and the classic curved gloss over the top half. The mark's outline
is read from knot.d.
"""
import pathlib

here = pathlib.Path(__file__).resolve().parent
knot = (here / "knot.d").read_text().strip()

# Every band is widened by WIDEN px (half on each side) with a stroke of its own paint.
WIDEN = 8

# Two masters from one drawing: the regular one for 114 px and up, and a
# higher-contrast one (deeper carve, brighter lip, darker inner shadow) for the
# small sizes (29, 57, 58, 80), where the regular relief turns soft.
VARIANTS = {
    "ChatGPTX-icon.svg": dict(lip_color="#bff5dd", lip_opacity=0.55, lip_dy=4, carve0="#0c4f37", carve1="#127a55",
                              shadow_blur=7, shadow_dy=9, shadow_color="#00140c", shadow_opacity=0.85),
    "ChatGPTX-icon-small.svg": dict(lip_color="#d9fff0", lip_opacity=0.85, lip_dy=5, carve0="#083a28", carve1="#0f6748",
                                    shadow_blur=6, shadow_dy=10, shadow_color="#000a06", shadow_opacity=0.95),
}


def mark(id, fill, extra=""):
    return (f'<path id="{id}" d="{knot}" fill="{fill}" fill-rule="evenodd" stroke="{fill}" '
            f'stroke-width="{WIDEN}" stroke-linejoin="round" {extra}/>')


def render(lip_color, lip_opacity, lip_dy, carve0, carve1, shadow_blur, shadow_dy, shadow_color, shadow_opacity):
    return f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>
  <radialGradient id="g-emerald" cx="512" cy="330" r="820" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#6fe0b0"/><stop offset="0.38" stop-color="#1fa173"/>
    <stop offset="0.78" stop-color="#0b5a3f"/><stop offset="1" stop-color="#042a1b"/>
  </radialGradient>
  <filter id="f-grain" x="0" y="0" width="1024" height="1024" filterUnits="userSpaceOnUse">
    <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="7" result="n"/>
    <feColorMatrix in="n" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0.08 0"/>
  </filter>
  <radialGradient id="g-vignette" cx="512" cy="470" r="720" gradientUnits="userSpaceOnUse">
    <stop offset="0.62" stop-color="#000000" stop-opacity="0"/><stop offset="1" stop-color="#001a10" stop-opacity="0.45"/>
  </radialGradient>
  <linearGradient id="g-carve" x1="0" y1="160" x2="0" y2="850" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="{carve0}"/><stop offset="1" stop-color="{carve1}"/>
  </linearGradient>
  <filter id="f-inner-shadow" x="0" y="0" width="1024" height="1024" filterUnits="userSpaceOnUse">
    <feComponentTransfer in="SourceAlpha" result="inv"><feFuncA type="table" tableValues="1 0"/></feComponentTransfer>
    <feGaussianBlur in="inv" stdDeviation="{shadow_blur}" result="ib"/><feOffset in="ib" dy="{shadow_dy}" result="io"/>
    <feFlood flood-color="{shadow_color}" flood-opacity="{shadow_opacity}"/><feComposite in2="io" operator="in"/>
    <feComposite in2="SourceAlpha" operator="in" result="sh"/>
    <feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="sh"/></feMerge>
  </filter>
  <linearGradient id="g-gloss" x1="0" y1="0" x2="0" y2="470" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#ffffff" stop-opacity="0.58"/><stop offset="1" stop-color="#ffffff" stop-opacity="0.12"/>
  </linearGradient>
</defs>
<title>ChatGPT X iOS 6 icon</title>
<rect id="tile" width="1024" height="1024" fill="url(#g-emerald)"/>
<rect id="grain-layer" width="1024" height="1024" fill="#000000" filter="url(#f-grain)"/>
<rect id="vignette-layer" width="1024" height="1024" fill="url(#g-vignette)"/>
{mark("lip", lip_color, f'opacity="{lip_opacity}" transform="translate(0 {lip_dy})"')}
{mark("carve", "url(#g-carve)", 'filter="url(#f-inner-shadow)"')}
<path id="gloss-arc" d="M0 0 H1024 V360 C760 500 264 500 0 360 Z" fill="url(#g-gloss)"/>
<path id="top-rim" d="M0 1.5 H1024" stroke="#ffffff" stroke-opacity="0.55" stroke-width="3"/>
</svg>
'''


for name, params in VARIANTS.items():
    out = here / name
    out.write_text(render(**params))
    print(out)
