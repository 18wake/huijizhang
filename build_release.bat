@echo off
chcp 65001 >nul
setlocal
REM ============================================================
REM  HuiJiZhang one-click release:
REM    1) build arm64 APK (release)
REM    2) copy arm64 APK to Desktop (replace old one)
REM    3) git commit/push + GitHub Release with arm64 APK only
REM  NOTE: keep this file pure ASCII - cmd.exe mis-parses UTF-8
REM        batch files containing non-ASCII bytes.
REM ============================================================
set "FLUTTER_ROOT=D:\flutter"
set "JAVA_HOME=D:\jdk17"
set "ANDROID_HOME=D:\android-sdk"
set "ANDROID_SDK_ROOT=D:\android-sdk"
set "PUB_HOSTED_URL=https://pub.flutter-io.cn"
set "FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn"
set "PROGRAMFILES=C:\Program Files"
set "PROGRAMFILES(X86)=C:\Program Files (x86)"
set "PROGRAMW6432=C:\Program Files"
set "COMMONPROGRAMFILES=C:\Program Files\Common Files"
set "COMMONPROGRAMFILES(X86)=C:\Program Files (x86)\Common Files"
set "PATH=D:\android-sdk\cmdline-tools\latest\bin;D:\android-sdk\platform-tools;D:\jdk17\bin;D:\flutter\bin;D:\flutter\bin\cache\dart-sdk\bin;%PATH%"
cd /d "%~dp0"

echo [0/3] Auto bump version (v8 scheme: same-day NN+1)...
node scripts\version_bump.js
if errorlevel 1 (
  echo Version bump FAILED.
  exit /b 1
)

echo [1/3] Building arm64 APK...
call "D:\flutter\bin\flutter.bat" build apk --release --target-platform android-arm64 --split-per-abi
if errorlevel 1 (
  echo.
  echo Build FAILED - release steps skipped.
  exit /b 1
)

echo.
echo [2/3] Releasing: Desktop APK + git push + GitHub Release...
node scripts\release.js
if errorlevel 1 (
  echo.
  echo Release steps not finished - APKs are in build\app\outputs\flutter-apk.
  exit /b 1
)

echo.
echo [3/3] All done.
endlocal
