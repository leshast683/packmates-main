#!/usr/bin/env python3
"""Cut the subject out of a level-up card, leaving a transparent frame.

Luminance alone can't do it: the glow behind the subject is as bright as
parts of the artwork and it runs off the edge of the canvas, so any
threshold leaves a hard rectangle where the glow meets the frame.

What actually separates them is structure, not brightness. The artwork is
crisp — hard outlines, high local contrast. The glow is a smooth gradient
with almost no local variation. So: find edges, close them into solid
regions, fill the flat interiors they enclose, and drop whatever is left
over that is too small to be part of the drawing.

Usage: dekey2.py <src.png> <dst.png>
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
rgb = np.asarray(im).astype(np.float32)
lum = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)

# Local contrast: std of luminance in a small window. Crisp art scores
# high everywhere near an outline; a smooth glow scores near zero.
mean = ndimage.uniform_filter(lum, size=5)
sq = ndimage.uniform_filter(lum * lum, size=5)
contrast = np.sqrt(np.maximum(sq - mean * mean, 0))

mask = contrast > 6.0

# Edges alone miss the cloud bank. It is white on white: the only thing
# dividing the front cloud from the ones behind it is a soft shadow, which
# scores about 1.6 on local contrast — indistinguishable from the smooth
# backdrop. So its outline comes out broken, fill_holes has gaps to leak
# through, and the cloud renders as a hollow outline with the screen
# showing through it. That was the reported "cut off" bottom.
#
# Colour catches what contrast can't. The clouds are cool — (158, 181,
# 231) in shadow, blue well clear of red. The glow behind them is green
# and blue-starved, (179, 255, 44), and the backdrop is almost black. So
# "cool and not dark" is the cloud bank, near enough, and it needs no
# outline to be found.
cool = rgb[:, :, 2] > rgb[:, :, 0] + 10
mask |= cool & (lum > 90)

mask = ndimage.binary_closing(mask, structure=np.ones((9, 9)), iterations=2)
mask = ndimage.binary_fill_holes(mask)

# Drop specks: anything smaller than a sparkle is glow noise.
labels, n = ndimage.label(mask, structure=np.ones((3, 3), dtype=int))
sizes = ndimage.sum(mask, labels, range(1, n + 1))
keep = np.isin(labels, 1 + np.flatnonzero(sizes >= 400))

# Pull the edge in by a pixel so no glow fringe rides along, then feather
# it so the cut-out doesn't look stamped.
keep = ndimage.binary_erosion(keep, structure=np.ones((3, 3)))
alpha = ndimage.gaussian_filter(keep.astype(np.float32), sigma=1.2)
alpha = np.clip((alpha - 0.35) / 0.4, 0, 1) * 255.0

out = np.dstack([rgb, alpha]).astype(np.uint8)
Image.fromarray(out).save(dst, optimize=True)
print(f"{dst.split('/')[-1]}: {100 * (alpha < 8).mean():.1f}% clear, "
      f"{100 * (alpha > 247).mean():.1f}% solid")
