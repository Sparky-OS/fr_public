#!/usr/bin/python3 -I
# The stereo photographs of the proof: one per packing family, a red picture for the left eye and a blue one for
# the right (each 256 by 192, with a lighter band so that the pictures are not one flat colour).
#   make-photographs.py OUT_DIR
import os, struct, sys, zlib
from PIL import Image, ImageDraw

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
W, H = 256, 192

def eye(colour, band):
    im = Image.new("RGB", (W, H), colour)
    d = ImageDraw.Draw(im)
    d.rectangle([24, 80, W - 24, 112], fill=band)
    return im

left, right = eye((224, 32, 32), (240, 60, 60)), eye((32, 32, 224), (60, 60, 240))

def side_by_side(a, b):
    im = Image.new("RGB", (2 * W, H))
    im.paste(a, (0, 0)); im.paste(b, (W, 0))
    return im

def with_ster(path, im, mode):
    im.save(path + ".tmp.png")
    b = open(path + ".tmp.png", "rb").read()
    os.remove(path + ".tmp.png")
    chunk = b"sTER" + bytes([mode])
    b = b[:33] + struct.pack(">I", 1) + chunk + struct.pack(">I", zlib.crc32(chunk)) + b[33:]
    open(path, "wb").write(b)

def jpeg(im):
    import io
    b = io.BytesIO()
    im.save(b, format="JPEG", quality=95)
    return b.getvalue()

def segment(marker, payload):
    return bytes([255, marker]) + struct.pack(">H", len(payload) + 2) + payload

# MPO (CIPA DC-007, Multi-Picture Format): two whole JPEG pictures. The first carries the MP Index IFD (MPFVersion
# 0xB000, NumberOfImages 0xB001, MPEntry 0xB002) and its own MP Attribute IFD; each picture says which view it is
# (MPIndividualNum 0xB101: 1 the left eye, 2 the right) and which view the pair's distances are counted from
# (BaseViewpointNum 0xB204, the same in both), and both entries are of the type "multi-frame image, disparity"
# (0x020002), which is the format's stereo pair. `base` False leaves BaseViewpointNum out: a file the format's own
# rules call incomplete, for the proof that such a file is refused and left as it is.
def mpo(first, second, first_view, second_view, base=True):
    a, b = jpeg(first), jpeg(second)
    entry = lambda tag, typ, count, value: struct.pack("<HHII", tag, typ, count, value)
    header = b"II" + struct.pack("<HI", 42, 8)
    version = int.from_bytes(b"0100", "little")
    n = 3 if base else 2
    basenum = entry(0xB204, 4, 1, 1) if base else b""
    attr_at = 8 + 2 + 3 * 12 + 4
    entries_at = attr_at + 2 + n * 12 + 4
    index = struct.pack("<H", 3) + entry(0xB000, 7, 4, version) + entry(0xB001, 4, 1, 2) + entry(0xB002, 7, 32, entries_at) + struct.pack("<I", attr_at)
    attr = struct.pack("<H", n) + entry(0xB000, 7, 4, version) + entry(0xB101, 4, 1, first_view) + basenum + struct.pack("<I", 0)
    second_tiff = header + struct.pack("<H", n) + entry(0xB000, 7, 4, version) + entry(0xB101, 4, 1, second_view) + basenum + struct.pack("<I", 0)
    second_file = b[:2] + segment(0xE2, b"MPF\0" + second_tiff) + b[2:]
    first_size = len(a) + 4 + 4 + entries_at + 32
    # an entry: attributes and type, size, offset from the first picture's MP header, two dependent-picture numbers
    records = struct.pack("<IIIHH", 0x020002 | 0x20000000, first_size, 0, 0, 0) + struct.pack("<IIIHH", 0x020002, len(second_file), first_size - (2 + 4 + 4), 0, 0)
    first_file = a[:2] + segment(0xE2, b"MPF\0" + header + index + attr + records) + a[2:]
    assert len(first_file) == first_size
    return first_file + second_file

open(os.path.join(out, "pair.mpo"), "wb").write(mpo(left, right, 1, 2))
# JPS: one JPEG, side by side, in the usual order: the right eye's picture on the left
side_by_side(right, left).save(os.path.join(out, "pair.jps"), format="JPEG", quality=95)
# JPS with its own block (APP3 "_JPSJPS_", a descriptor: stereoscopic 1, side by side 2 << 8, the left eye's
# picture on the left 1 << 18): the file says its order itself
j = jpeg(side_by_side(left, right))
open(os.path.join(out, "pair-block.jps"), "wb").write(j[:2] + segment(0xE3, b"_JPSJPS_" + struct.pack(">HIH", 4, 1 | 2 << 8 | 1 << 18, 0)) + j[2:])
# PNG with sTER (PNG Extensions 1.4.0, 3.6): mode 1 the left eye's picture on the left, mode 0 the right eye's
with_ster(os.path.join(out, "pair.pns"), side_by_side(left, right), 1)
with_ster(os.path.join(out, "pair-cross.pns"), side_by_side(right, left), 0)
# plain pictures: nothing in the file says stereo
side_by_side(left, right).save(os.path.join(out, "plain-sbs.png"))
side_by_side(right, left).save(os.path.join(out, "plain-sbs-right-first.png"))
tab = Image.new("RGB", (W, 2 * H)); tab.paste(left, (0, 0)); tab.paste(right, (0, H))
tab.save(os.path.join(out, "plain-tab.png"))
# ---- milestone 7 -------------------------------------------------------------------------------------------------
# pictures for the Fit tool: a square one, one that is not square, one too small to read
import random
random.seed(7)
wall = Image.new("RGB", (256, 256), (150, 70, 50))
d = ImageDraw.Draw(wall)
for row in range(8):
    for col in range(-1, 5):
        x = col * 64 + (32 if row % 2 else 0)
        shade = random.randint(-20, 20)
        d.rectangle([x + 2, row * 32 + 2, x + 61, row * 32 + 29], fill=(170 + shade, 80 + shade // 2, 60 + shade // 2))
wall.save(os.path.join(out, "wall.png"))
wall.resize((300, 200)).save(os.path.join(out, "wide.png"))
wall.resize((32, 32)).save(os.path.join(out, "tiny.png"))
# a stereo photograph of a texture: the same wall for both eyes, the right eye's shifted by four pixels, as a
# stereo PNG (sTER mode 1) and as a plain cross-eyed JPEG (the right eye's picture on the left, nothing in the file)
shifted = Image.new("RGB", (256, 256))
shifted.paste(wall, (-4, 0)); shifted.paste(wall, (252, 0))
pair = Image.new("RGB", (512, 256)); pair.paste(wall, (0, 0)); pair.paste(shifted, (256, 0))
with_ster(os.path.join(out, "texture.pns"), pair, 1)
cross = Image.new("RGB", (512, 256)); cross.paste(shifted, (0, 0)); cross.paste(wall, (256, 0))
cross.save(os.path.join(out, "texture-cross.jpg"), format="JPEG", quality=95)
# a picture with its depth map, side by side and one over the other: a grey wall with stripes, and a depth map
# whose white square (near) stands on black (far)
picture = Image.new("RGB", (W, H), (120, 120, 120))
d = ImageDraw.Draw(picture)
for x in range(0, W, 16):
    d.rectangle([x, 0, x + 7, H], fill=(200, 180, 60))
depth = Image.new("RGB", (W, H), (0, 0, 0))
ImageDraw.Draw(depth).rectangle([64, 48, 191, 143], fill=(255, 255, 255))
both = Image.new("RGB", (2 * W, H)); both.paste(picture, (0, 0)); both.paste(depth, (W, 0))
both.save(os.path.join(out, "picture-depth-sbs.png"))
over = Image.new("RGB", (W, 2 * H)); over.paste(picture, (0, 0)); over.paste(depth, (0, H))
over.save(os.path.join(out, "picture-depth-tab.png"))
# files whose correction is saved into them: a JPS that says nothing with the left eye's picture on the left (read by
# the format's habit, its eyes come out the wrong way round), a JPS packed top and bottom, and an MPO whose two
# pictures carry each other's number
side_by_side(left, right).save(os.path.join(out, "save.jps"), format="JPEG", quality=95)
tab.save(os.path.join(out, "save-tab.jps"), format="JPEG", quality=95)
open(os.path.join(out, "save.mpo"), "wb").write(mpo(right, left, 1, 2))
open(os.path.join(out, "save-incomplete.mpo"), "wb").write(mpo(right, left, 1, 2, base=False))
print("made", sorted(os.listdir(out)))
