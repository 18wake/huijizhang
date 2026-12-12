import 'package:flutter/material.dart';
import '../home/home_palette.dart';

const settingsInsets = EdgeInsets.fromLTRB(16, 8, 16, 32);

class SettingsScreen extends StatelessWidget {
  const SettingsScreen(
      {super.key, required this.title, required this.body, this.actions});
  final String title;
  final Widget body;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: HomePalette.background(context),
        appBar: AppBar(
          backgroundColor: HomePalette.background(context),
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          titleSpacing: Navigator.canPop(context) ? 0 : 18,
          title: Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontSize: 21, fontWeight: FontWeight.w700)),
          actions: actions,
        ),
        body: SafeArea(
            top: false,
            child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: body))),
      );
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup(
      {super.key, this.title, required this.children, this.indent = 60});
  final String? title;
  final List<Widget> children;
  final double indent;
  @override
  Widget build(BuildContext context) {
    final border = HomePalette.border(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (title != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 9),
            child: Semantics(
                header: true,
                child: Text(title!,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)))),
      Material(
        clipBehavior: Clip.antiAlias,
        color: Color.alphaBlend(
            HomePalette.tint(context).withValues(alpha: .16),
            HomePalette.surface(context)),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: border.withValues(alpha: .68))),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: .7,
                  indent: indent,
                  endIndent: 16,
                  color: border),
            child,
          ],
        ]),
      ),
    ]);
  }
}

class SettingRow extends StatelessWidget {
  const SettingRow(
      {super.key,
      required this.icon,
      required this.title,
      this.subtitle,
      this.onTap,
      this.trailing,
      this.onLongPress,
      this.danger = false,
      this.disabled = false});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final bool danger, disabled;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = danger ? scheme.error : HomePalette.accent(context);
    return InkWell(
      onTap: disabled ? null : onTap,
      onLongPress: disabled ? null : onLongPress,
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          child: Row(children: [
            Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                    color: danger
                        ? color.withValues(alpha: .1)
                        : HomePalette.tint(context),
                    borderRadius: BorderRadius.circular(11)),
                child: Icon(icon,
                    size: 19,
                    color: disabled ? scheme.onSurfaceVariant : color)),
            const SizedBox(width: 11),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: danger
                              ? color
                              : disabled
                                  ? scheme.onSurfaceVariant
                                  : scheme.onSurface)),
                  if (subtitle != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(subtitle!,
                            style: TextStyle(
                                fontSize: 12.5,
                                height: 1.35,
                                color: scheme.onSurfaceVariant))),
                ])),
            const SizedBox(width: 8),
            trailing ??
                Icon(
                    disabled
                        ? Icons.lock_outline_rounded
                        : Icons.chevron_right_rounded,
                    size: 20,
                    color: scheme.onSurfaceVariant.withValues(alpha: .7)),
          ])),
    );
  }
}

class SettingSwitch extends StatelessWidget {
  const SettingSwitch(
      {super.key,
      required this.icon,
      required this.title,
      required this.value,
      required this.onChanged,
      this.subtitle,
      this.onLongPress});
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => MergeSemantics(
          child: SettingRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        disabled: onChanged == null,
        onLongPress: onLongPress,
        onTap: () => onChanged?.call(!value),
        trailing: Switch.adaptive(
            value: value,
            activeTrackColor: const Color(0xff2150dd),
            activeThumbColor: Colors.white,
            onChanged: onChanged),
      ));
}

class SettingsNotice extends StatelessWidget {
  const SettingsNotice(this.icon, this.text, {super.key, this.error = false});
  final IconData icon;
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = error ? scheme.error : HomePalette.accent(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color:
              error ? color.withValues(alpha: .1) : HomePalette.tint(context)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text,
                style: TextStyle(
                    color: error ? color : scheme.onSurface,
                    fontSize: 13,
                    height: 1.5))),
      ]),
    );
  }
}

class SettingsDialog extends StatelessWidget {
  const SettingsDialog(
      {super.key,
      required this.title,
      required this.content,
      required this.actions,
      this.icon = Icons.tune_rounded,
      this.danger = false});
  final Widget title, content;
  final List<Widget> actions;
  final IconData icon;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = danger ? scheme.error : HomePalette.accent(context);
    return Dialog(
      backgroundColor: HomePalette.surface(context),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: LayoutBuilder(builder: (context, box) {
          final fields = SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      CircleAvatar(
                          radius: 18,
                          backgroundColor: color.withValues(alpha: .12),
                          foregroundColor: color,
                          child: Icon(icon, size: 20)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: DefaultTextStyle.merge(
                              style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface),
                              child: title)),
                    ]),
                    const SizedBox(height: 18),
                    DefaultTextStyle.merge(
                        style: TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: scheme.onSurfaceVariant),
                        child: content),
                  ]));
          final buttons = Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 6,
                  runSpacing: 4,
                  children: actions));
          if (box.maxHeight < 300) {
            return SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [fields, buttons]));
          }
          return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [Flexible(child: fields), buttons]);
        }),
      ),
    );
  }
}
