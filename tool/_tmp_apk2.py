
import zipfile
apk = r"C:/Users/langwei/Desktop/汇记账_v7.0.1020_手机版.apk"
z = zipfile.ZipFile(apk)
names = z.namelist()
print("total entries:", len(names))
for n in names:
    if n.startswith("res/") or n.endswith(".png") or n.endswith(".webp") or "mipmap" in n:
        print(n, z.getinfo(n).file_size)
