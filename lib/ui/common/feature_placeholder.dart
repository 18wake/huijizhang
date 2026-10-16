import 'package:flutter/material.dart';

/// 二期模块占位页：说明该模块的规划与已就绪的数据层能力。
class FeaturePlaceholderPage extends StatelessWidget {
  const FeaturePlaceholderPage({
    super.key,
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                Icons.construction_outlined,
                size: 56,
                color: isDark ? Colors.white24 : const Color(0xFFD3D9E2),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                description,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.8,
                  color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                '该模块的数据模型与本地存储已就绪（见 docs/ARCHITECTURE.md），\n'
                '界面为二期规划。所有数据始终只保存在本机。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.7,
                  color: isDark ? Colors.white38 : const Color(0xFFB6BEC9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
