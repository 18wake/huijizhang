# -*- coding: utf-8 -*-
"""一键打包（约定：只做 arm64，不做 armeabi-v7a / x86_64）。

流程：
  1. 自愈 settings_page.dart 的图标包入口引用（防编辑器旧缓冲区回滚）
  2. flutter build apk --release --target-platform android-arm64
  3. 校验产物：仅含 arm64 原生库、31 枚 Material 图标、设置入口字符串
  4. 复制替换到桌面 `汇记账_v{版本}_手机版.apk`（同名覆盖）
  5. 同步覆盖工作区根目录的分享副本

用法：python tool/build_apk.py
"""
import os
import re
import shutil
import subprocess
import sys
import zipfile

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORKSPACE = os.path.dirname(BASE)
APK = os.path.join(
    BASE, 'build', 'app', 'outputs', 'flutter-apk', 'app-release.apk')


def display_version():
    """pubspec version -> 与 build.gradle.kts 一致的 v{主}.{次}.{迭代}.{MMDD}。"""
    text = open(os.path.join(BASE, 'pubspec.yaml'), encoding='utf-8').read()
    m = re.search(r'^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)', text, re.M)
    if not m:
        raise RuntimeError('pubspec.yaml 里没找到 version')
    major, minor, _, code = m.group(1), m.group(2), m.group(3), int(m.group(4))
    return 'v%s.%s.%d.%04d' % (major, minor, code % 100, (code // 100) % 10000)


def run(cmd):
    print('>', cmd, flush=True)
    return subprocess.run(cmd, cwd=BASE, shell=True).returncode


def verify_sources():
    """构建前校验关键改动都在位（settings_page.dart 会被编辑器旧缓冲区回滚）。"""
    def read(rel):
        return open(os.path.join(BASE, *rel.split('/')), encoding='utf-8').read()

    checks = {
        'lib/app.dart': ('LockGate', 'home: const LockGate()'),
        'lib/ui/settings/about_page.dart': ('const ChangelogPage()',),
        'lib/data/services/changelog_service.dart': ('18wake.github.io',),
        'lib/ui/settings/changelog_page.dart': ('ChangelogService.load()',),
        'pubspec.yaml': ('- CHANGELOG.md',),
    }
    for rel, needles in checks.items():
        src = read(rel)
        for needle in needles:
            assert needle in src, '%s 缺少 %s（可能被回滚）' % (rel, needle)
    assert '离线记账' not in read('lib/ui/settings/settings_page.dart'), \
        '设置页宣传语复活'
    assert 'github.com' not in read('lib/ui/settings/about_page.dart'), \
        '关于页项目地址复活'
    assert '离线记账' not in read('lib/ui/onboarding/onboarding_page.dart'), \
        '引导页宣传语仍在'
    print('SOURCES OK', flush=True)


def verify():
    with zipfile.ZipFile(APK) as z:
        names = z.namelist()
        # 主库（libapp.so / libflutter.so）必须只有 arm64。
        # 第三方 AAR 会附带其他架构的极小插件库（~0.1MB），无法剥离，不计入。
        main_libs = {
            n.split('/')[1] for n in names
            if n.endswith('/libapp.so') or n.endswith('/libflutter.so')
        }
        assert main_libs == {'arm64-v8a'}, '意外架构: %s' % main_libs
        mat = [n for n in names if '/icons/material/' in n]
        assert len(mat) >= 31, 'Material 图标数量异常: %d' % len(mat)
        so = z.read('lib/arm64-v8a/libapp.so')
        assert '图标包'.encode('utf-16-le') in so, '设置入口未编进产物'
    print('VERIFIED: 仅 arm64 / 31 枚 Material 图标 / 设置入口在包内', flush=True)


def main():
    if run('python tool/patch_icon_pack_picker.py') != 0:
        return 1
    if run('python tool/patch_icon_pack_picker.py --check') != 0:
        return 1
    verify_sources()
    if run('flutter build apk --release --target-platform android-arm64') != 0:
        return 1
    verify()

    ver = display_version()
    desktop = os.path.join(os.environ['USERPROFILE'], 'Desktop')
    targets = [
        os.path.join(desktop, '汇记账_%s_手机版.apk' % ver),
        os.path.join(desktop, 'app-arm64-v8a-release.apk'),
        os.path.join(WORKSPACE, '汇记账-手机版.apk'),
    ]
    for dst in targets:
        shutil.copyfile(APK, dst)
        print('COPIED %s (%.1f MB)' %
              (dst, os.stat(dst).st_size / 1048576), flush=True)
    print('DONE', ver)
    return 0


if __name__ == '__main__':
    sys.exit(main())
