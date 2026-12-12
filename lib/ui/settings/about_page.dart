import 'package:flutter/material.dart';

import '../../state/settings_controller.dart';
import '../home/home_palette.dart';
import 'changelog_page.dart';
import 'open_source_page.dart';
import 'settings_kit.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsScreen(
        title: '关于汇记账',
        body: ListView(padding: settingsInsets, children: [
          Container(
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      HomePalette.summary(context),
                      Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xff263e7b)
                          : const Color(0xff4472f5)
                    ])),
            clipBehavior: Clip.antiAlias,
            child: Stack(alignment: Alignment.center, children: [
              for (final size in [150.0, 215.0, 290.0, 380.0])
                Positioned(
                    top: 66 - size / 2,
                    child: Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: Colors.white.withValues(alpha: .14))))),
              Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 30, horizontal: 16),
                  child: Column(children: [
                    ClipRRect(
                        borderRadius: BorderRadius.circular(21),
                        child: Image.asset('assets/icons/app_icon.png',
                            width: 72, height: 72)),
                    const SizedBox(height: 16),
                    const Text('汇记账',
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                    const SizedBox(height: 4),
                    Text('${SettingsController.appVersion}  ·  MIT 开源',
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13)),
                  ])),
            ]),
          ),
          SettingsGroup(title: '项目信息', children: [
            SettingRow(
                icon: Icons.update_rounded,
                title: '更新日志',
                subtitle: '查看版本改动',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const ChangelogPage()))),
            SettingRow(
                icon: Icons.favorite_border_rounded,
                title: '开源与致谢',
                subtitle: '查看开源项目和许可协议',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const OpenSourcePage()))),
          ]),
        ]));
  }
}
