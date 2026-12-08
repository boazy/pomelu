import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/tokens.dart';

/// A switch row; label, explanation and state read as one control.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      type: MaterialType.transparency,
      child: SwitchListTile.adaptive(
        title: Text(title, style: textTheme.bodyLarge),
        subtitle: Text(
          subtitle,
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}
