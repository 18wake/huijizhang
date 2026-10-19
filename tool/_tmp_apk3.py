
import zipfile, hashlib, os
apk = r"C:/Users/langwei/Desktop/汇记账_v7.0.1020_手机版.apk"
z = zipfile.ZipFile(apk)
want = {}
for d in ["mdpi","hdpi","xhdpi","xxhdpi","xxxhdpi"]:
    for f in ["ic_notification.png","ic_launcher.png"]:
        p = "android/app/src/main/res/mipmap-%s/%s" % (d, f)
        b = open(p,"rb").read()
        want[hashlib.sha256(b).hexdigest()] = (d + "/" + f, len(b))
found = {}
for n in z.namelist():
    b = z.read(n)
    h = hashlib.sha256(b).hexdigest()
    if h in want:
        found[h] = n
for h,(label,size) in want.items():
    print(label, size, "->", found.get(h, "NOT IN APK"))
