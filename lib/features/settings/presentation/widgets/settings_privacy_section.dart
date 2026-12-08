import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/ui.dart';
import '../../../../core/utils/l10n_ext.dart';
import '../remote_media_setting.dart';
import 'settings_switch_row.dart';

/// "Automatically load web images": whether pictures and video previews
/// from other sites load as a reply shows, or wait for a tap.
class SettingsPrivacySection extends ConsumerWidget {
  const SettingsPrivacySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return FormSection(
      header: l10n.settingsPrivacy,
      children: [
        SettingsSwitchRow(
          title: l10n.settingsLoadRemoteMedia,
          subtitle: l10n.settingsLoadRemoteMediaBody,
          value: ref.watch(loadRemoteMediaSettingProvider),
          onChanged: (value) => unawaited(
            ref.read(loadRemoteMediaSettingProvider.notifier).set(value),
          ),
        ),
      ],
    );
  }
}
