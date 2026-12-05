# App icon and brand marks

The Home Screen icon is an emerald lacquer tile in the iOS 6 style, with the
six-loop mark engraved into it: a dark carved channel, an inner shadow along its
upper wall, a light lip along its lower edge, fine grain, a vignette and the
classic curved gloss over the top half. The small sizes (29, 57, 58 and 80 px)
come from a higher-contrast master with a deeper carve and a brighter lip, so
the relief stays legible. It is a new drawing in the iOS 6 style of the OpenAI
logo. OpenAI's name and mark remain OpenAI's property, and this unofficial
project is not affiliated with OpenAI.

| File | Purpose |
|---|---|
| `ChatGPTX-icon.vectorcraft`, `ChatGPTX-icon.svg` | Regular master (114 px and up) |
| `ChatGPTX-icon-small.vectorcraft`, `ChatGPTX-icon-small.svg` | Higher-contrast master (29, 57, 58, 80 px) |
| `build.py`, `knot.d` | `build.py` writes both SVGs from `knot.d`, the mark's outline |
| `icon-{29,57,58,80,114,120,144,192,256,512,1024}.png` | Opaque square raster exports |
| `manifest.json` | Export sizes and hashes |
| `marks/` | Containerless marks used inside the app (see its README) |

To change the icon, edit `build.py`, run `python3 build.py`, open each SVG in
VectorCraft, save its `.vectorcraft` master and export its sizes at `scale =
size / 1024` (`manifest.json` says which master each size comes from). The same
PNGs go to `design/uxui/img/icon-*.png` and `docs/images/icon.png` (256 px).

The app's resource folder `ios/standalone/chat-app/Resources` contains the
selected icon as `Icon-Tumblr*.png`. `UIPrerenderedIcon=true` stops iOS from
adding a second gloss. The plain `Icon*.png` files are compatibility copies of
the same icon.
