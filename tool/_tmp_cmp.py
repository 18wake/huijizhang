
from PIL import Image
for name in ["old_ic_notification", "icon_check_dark"]:
    pass
im = Image.open(r"tool/old_ic_notification.png").convert("RGBA")
bg = Image.new("RGBA", im.size, (40, 44, 52, 255))
bg.alpha_composite(im)
bg.convert("RGB").save(r"tool/old_icon_dark.png")
# side-by-side: old | new
new = Image.open(r"tool/icon_check_dark.png").convert("RGB")
comp = Image.new("RGB", (im.size[0]*2 + 12, im.size[1]), (255, 255, 255))
comp.paste(bg.convert("RGB"), (0, 0))
comp.paste(new, (im.size[0] + 12, 0))
comp.save(r"tool/icon_old_vs_new.png")
print("ok")
