
import zipfile, hashlib, os
apk = r"C:/Users/langwei/Desktop/汇记账_v7.0.1020_手机版.apk"
z = zipfile.ZipFile(apk)
names = [n for n in z.namelist() if "ic_notification" in n or "ic_launcher" in n]
for n in sorted(names):
    h = hashlib.sha256(z.read(n)).hexdigest()[:12]
    print(n, h, len(z.read(n)))
print("--- workspace ---")
for d in ["mdpi","hdpi","xhdpi","xxhdpi","xxxhdpi"]:
    for f in ["ic_notification.png","ic_launcher.png"]:
        p = "android/app/src/main/res/mipmap-%s/%s" % (d, f)
        if os.path.exists(p):
            h = hashlib.sha256(open(p,"rb").read()).hexdigest()[:12]
            print(p, h, os.path.getsize(p))
