# -*- coding: utf-8 -*-
"""幂等补丁：把设置页恢复到期望状态（可反复运行）。

背景：settings_page.dart 会被编辑器旧缓冲区反复回滚成快照。本脚本在每次
构建前由 tool/build_apk.py 自动调用，逐项自愈并回读校验。

期望状态：
  1. 外观组含图标包选择器；首行是关于页入口；旧的品牌头部卡/宣传语已删除
  2. 自动记账组含「静默记账」开关（受自动记账总开关联动）
  3. AI 增强组的「AI 智能匹配」「截图 AI 识别记账」都由主开关联动，
     主开关关闭时强制关闭且不可开启
  4. 所有新增 UI 都是独立文件里的组件，settings_page.dart 只留引用

用法：python tool/patch_icon_pack_picker.py [--check]
  --check 只校验不修改，不符合期望时退出码 1。
"""
import os
import re
import sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PAGE = os.path.join(BASE, 'lib', 'ui', 'settings', 'settings_page.dart')

IMPORT_ANCHOR = "import '../../core/constants/categories.dart';"
IMPORT_LINE = "import 'icon_pack_picker.dart';"
AI_IMPORT_LINE = "import 'ai_smart_match_preference.dart';"
SCREENSHOT_IMPORT_LINE = "import 'screenshot_ai_entry.dart';"
SILENT_IMPORT_LINE = "import 'silent_record_preference.dart';"
OLD_SCREENSHOT_PAGE_IMPORT = "import 'screenshot_ai_record_page.dart';"

GROUP_OLD = """              value: settings.isDarkModeOn,
              onChanged: settings.toggleDarkMode,
            ),
          ]),"""
GROUP_NEW = """              value: settings.isDarkModeOn,
              onChanged: settings.toggleDarkMode,
            ),
            _divider(),
            const IconPackPicker(),
          ]),"""

AUTO_ANCHOR = """              value: autoOf(context).enabled,
              onChanged: (value) => _toggleAutoRecord(context, autoOf(context), value),
            ),
            _divider(),"""
AUTO_NEW = """              value: autoOf(context).enabled,
              onChanged: (value) => _toggleAutoRecord(context, autoOf(context), value),
            ),
            _divider(),
            SilentRecordPreference(masterEnabled: autoOf(context).enabled),
            _divider(),"""

AI_GROUP_OLD = """            _Row(
              icon: Icons.smart_toy_outlined,
              tint: const Color(0xFFEC4899),
              title: 'AI 服务配置',
              subtitle: _aiConfigSummary,
              onTap: () => _showAiConfig(context),
            ),
          ]),"""
AI_GROUP_NEW = """            _Row(
              icon: Icons.smart_toy_outlined,
              tint: const Color(0xFFEC4899),
              title: 'AI 服务配置',
              subtitle: _aiConfigSummary,
              onTap: () => _showAiConfig(context),
            ),
            _divider(),
            const AiSmartMatchPreference(),
          ]),"""

# AI 组最终形态：两个子功能都吃主开关
AI_TAIL_NEW = """            _divider(),
            AiSmartMatchPreference(masterEnabled: _aiConfig.enabled),
            _divider(),
            ScreenshotAiEntry(masterEnabled: _aiConfig.enabled),
          ]),"""
AI_TAIL_RE = re.compile(
    r"            _divider\(\),\n            const AiSmartMatchPreference\(\),"
    r".*?\n          \]\),",
    re.S)

HEADER_CALL = "          _headerCard(context),\n"
ABOUT_ENTRY = """          _Row(
            iconWidget: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/icons/app_icon.png',
                width: 32,
                height: 32,
              ),
            ),
            tint: AppTheme.primary,
            title: '汇记账',
            subtitle: '版本 ${SettingsController.appVersion} · 开源与致谢',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AboutPage()),
            ),
          ),
"""

ABOUT_GROUP_RE = re.compile(
    r"          _gap\(\),\n          _group\(context, '关于', <Widget>\[.*?\n          \]\),\n",
    re.S)
HEADER_METHOD_RE = re.compile(
    r"  /// 品牌头部卡：.*?\n  }\n\n(?=  Widget _group)", re.S)


def expected(src):
    """返回缺少的项列表；空列表表示已是期望状态。"""
    missing = []
    if IMPORT_LINE not in src:
        missing.append('import')
    if 'const IconPackPicker()' not in src:
        missing.append('icon_pack_picker')
    if '_headerCard(context)' in src or "title: '汇记账'" not in src:
        missing.append('about_entry_first_row')
    if "_group(context, '关于'" in src:
        missing.append('duplicate_about_group')
    if 'Widget _headerCard(BuildContext context)' in src or '离线记账' in src:
        missing.append('slogan_header_card')
    if AI_IMPORT_LINE not in src:
        missing.append('ai_import')
    if SCREENSHOT_IMPORT_LINE not in src:
        missing.append('screenshot_entry_import')
    if SILENT_IMPORT_LINE not in src:
        missing.append('silent_import')
    if OLD_SCREENSHOT_PAGE_IMPORT in src:
        missing.append('stale_screenshot_page_import')
    if 'AiSmartMatchPreference(masterEnabled:' not in src:
        missing.append('ai_smart_match_master')
    if 'ScreenshotAiEntry(masterEnabled:' not in src:
        missing.append('screenshot_entry_master')
    if 'SilentRecordPreference(masterEnabled:' not in src:
        missing.append('silent_record_row')
    return missing


def patch(src):
    if IMPORT_LINE not in src:
        assert src.count(IMPORT_ANCHOR) == 1, 'import 锚点不唯一'
        src = src.replace(IMPORT_ANCHOR, IMPORT_LINE + '\n' + IMPORT_ANCHOR, 1)
    if 'const IconPackPicker()' not in src:
        assert src.count(GROUP_OLD) == 1, '外观组锚点不唯一'
        src = src.replace(GROUP_OLD, GROUP_NEW, 1)
    if '_headerCard(context)' in src:
        assert src.count(HEADER_CALL) == 1, '头部卡调用不唯一'
        src = src.replace(HEADER_CALL, ABOUT_ENTRY, 1)
    if "_group(context, '关于'" in src:
        src, n = ABOUT_GROUP_RE.subn('', src, count=1)
        assert n == 1, '末尾关于组未匹配'
    if 'Widget _headerCard(BuildContext context)' in src:
        src, n = HEADER_METHOD_RE.subn('', src, count=1)
        assert n == 1, '品牌头部卡方法未匹配'
    if AI_IMPORT_LINE not in src:
        assert src.count(IMPORT_LINE) == 1, 'AI 组件 import 锚点不唯一'
        src = src.replace(IMPORT_LINE, IMPORT_LINE + '\n' + AI_IMPORT_LINE, 1)
    # 旧版直接 import 页面；现在统一走入口组件
    src = src.replace(OLD_SCREENSHOT_PAGE_IMPORT + '\n', '')
    for line in (SCREENSHOT_IMPORT_LINE, SILENT_IMPORT_LINE):
        if line not in src:
            assert src.count(AI_IMPORT_LINE) == 1, '组件 import 锚点不唯一'
            src = src.replace(AI_IMPORT_LINE, AI_IMPORT_LINE + '\n' + line, 1)
    if 'AiSmartMatchPreference' not in src:
        assert src.count(AI_GROUP_OLD) == 1, 'AI 增强组锚点不唯一'
        src = src.replace(AI_GROUP_OLD, AI_GROUP_NEW, 1)
    if 'AiSmartMatchPreference(masterEnabled:' not in src:
        src, n = AI_TAIL_RE.subn(AI_TAIL_NEW, src, count=1)
        assert n == 1, 'AI 组尾部未匹配'
    if 'SilentRecordPreference(masterEnabled:' not in src:
        assert src.count(AUTO_ANCHOR) == 1, '自动记账组锚点不唯一'
        src = src.replace(AUTO_ANCHOR, AUTO_NEW, 1)
    return src


def main():
    src = open(PAGE, encoding='utf-8').read()
    missing = expected(src)
    if '--check' in sys.argv:
        print('OK' if not missing else 'MISSING ' + ', '.join(missing))
        return 0 if not missing else 1

    if missing:
        src = patch(src)
        open(PAGE, 'w', encoding='utf-8', newline='').write(src)
    still = expected(open(PAGE, encoding='utf-8').read())
    print('PATCHED %s -> %s' %
          (', '.join(missing) or 'nothing', ', '.join(still) or 'OK'))
    return 0 if not still else 1


if __name__ == '__main__':
    sys.exit(main())
