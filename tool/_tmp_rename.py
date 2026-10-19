
import shutil, os
base = "android/app/src/main/res"
for d in ["mdpi","hdpi","xhdpi","xxhdpi","xxxhdpi"]:
    src = os.path.join(base, "mipmap-" + d)
    # 应用图标换名（打破 MIUI SystemUI 图标缓存）
    shutil.copyfile(os.path.join(src, "ic_launcher.png"), os.path.join(src, "ic_launcher_v2.png"))
    # 通知小图标换名
    shutil.copyfile(os.path.join(src, "ic_notification.png"), os.path.join(src, "ic_stat_huijizhang.png"))
    os.remove(os.path.join(src, "ic_launcher.png"))
    os.remove(os.path.join(src, "ic_notification.png"))
    print(d, "ok")
