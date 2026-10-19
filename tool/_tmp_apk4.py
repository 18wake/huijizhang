
import zipfile, io
from PIL import Image
apk = r"C:/Users/langwei/Desktop/汇记账_v7.0.1020_手机版.apk"
z = zipfile.ZipFile(apk)
ws = {}
for d in ["mdpi","hdpi","xhdpi","xxhdpi","xxxhdpi"]:
    for f in ["ic_notification.png","ic_launcher.png"]:
        p = "android/app/src/main/res/mipmap-%s/%s" % (d, f)
        ws[d + "/" + f] = Image.open(p).convert("RGBA")
cand = []
for n in z.namelist():
    if not n.startswith("res/") or not (n.endswith(".png") or n.endswith(".webp")):
        continue
    try:
        im = Image.open(io.BytesIO(z.read(n))).convert("RGBA")
        cand.append((n, im))
    except Exception:
        pass
print("candidates:", len(cand))
for label, ref in ws.items():
    hit = None
    for n, im in cand:
        if im.size != ref.size:
            continue
        pa, pb = im.tobytes(), ref.tobytes()
        diff = sum(1 for a, b in zip(pa, pb) if abs(a - b) > 8)
        if diff < len(pa) * 0.02:
            hit = (n, diff, len(pa))
            break
    print(label, ref.size, "->", hit if hit else "NO PIXEL MATCH")
