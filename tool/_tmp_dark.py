
from PIL import Image
im = Image.open(r"android/app/src/main/res/mipmap-xxhdpi/ic_notification.png").convert("RGBA")
bg = Image.new("RGBA", im.size, (40, 44, 52, 255))
bg.alpha_composite(im)
bg.convert("RGB").save(r"tool/icon_check_dark.png")
print("saved", im.size)
