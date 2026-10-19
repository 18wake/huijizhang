
from PIL import Image
import numpy as np
icon = Image.open(r"C:\Users\langwei\Documents\deepseek-harness\default-workspace\qianji_local\android\app\src\main\res\mipmap-xxxhdpi\ic_notification.png").convert("RGBA")
bg = Image.new("RGBA", icon.size, (60, 63, 68, 255))
bg.alpha_composite(icon)
bg.convert("RGB").save(r"C:\Users\langwei\Documents\deepseek-harness\default-workspace\qianji_local\tool\orig\check_notif_dark.png")
a = np.array(icon)[:, :, 3]
ys, xs = np.nonzero(a > 30)
print("content bbox:", xs.min(), ys.min(), xs.max(), ys.max(), "pad%:", round(xs.min() / 192 * 100, 1))
