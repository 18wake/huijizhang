from PIL import Image
import os

SRC = r"C:\Users\langwei\.dsh\attachments\v1\objects\f9\f9ecc75a340d0e4928204aed021aec5c5c9fbaa9dd99cbb6bb140d0e43d1345e"
ROOT = r"C:\Users\langwei\Documents\deepseek-harness\default-workspace\qianji_local"
LANCZOS = getattr(Image, "Resampling", Image).LANCZOS

src = Image.open(SRC).convert("RGB")
print("source:", src.size, src.mode)

targets = {
    "android\\app\\src\\main\\res\\mipmap-mdpi\\ic_launcher.png": 48,
    "android\\app\\src\\main\\res\\mipmap-hdpi\\ic_launcher.png": 72,
    "android\\app\\src\\main\\res\\mipmap-xhdpi\\ic_launcher.png": 96,
    "android\\app\\src\\main\\res\\mipmap-xxhdpi\\ic_launcher.png": 144,
    "android\\app\\src\\main\\res\\mipmap-xxxhdpi\\ic_launcher.png": 192,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-20x20@1x.png": 20,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-20x20@2x.png": 40,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-20x20@3x.png": 60,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-29x29@1x.png": 29,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-29x29@2x.png": 58,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-29x29@3x.png": 87,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-40x40@1x.png": 40,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-40x40@2x.png": 80,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-40x40@3x.png": 120,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-60x60@2x.png": 120,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-60x60@3x.png": 180,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-76x76@1x.png": 76,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-76x76@2x.png": 152,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-83.5x83.5@2x.png": 167,
    "ios\\Runner\\Assets.xcassets\\AppIcon.appiconset\\Icon-App-1024x1024@1x.png": 1024,
}

for rel, size in targets.items():
    dst = os.path.join(ROOT, rel)
    if size == 1024:
        img = src
    else:
        img = src.resize((size, size), LANCZOS)
    img.save(dst, "PNG")
    print("wrote", rel, img.size)
print("done:", len(targets), "icons")
