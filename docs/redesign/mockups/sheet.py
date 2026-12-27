import sys
from PIL import Image
out, names = sys.argv[1], sys.argv[2:]
ims = [Image.open(f'preview/{n}.png').convert('RGB') for n in names]
h = 1220
ims = [im.resize((int(im.width * h / im.height), h)) for im in ims]
W = sum(im.width for im in ims) + 14 * (len(ims) - 1)
s = Image.new('RGB', (W, h), '#777777'); x = 0
for im in ims:
    s.paste(im, (x, 0)); x += im.width + 14
s.save(out, quality=86)
