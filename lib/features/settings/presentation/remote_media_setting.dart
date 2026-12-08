import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/storage/stored_preference.dart';
import '../domain/preference_keys.dart';

part 'remote_media_setting.g.dart';

/// "Automatically load web images", off by default: a picture or video
/// preview from another site in a reply loads only when tapped. Loading one
/// tells that site the phone's address and when the reply was read, and a
/// reply led on by text the agent read elsewhere can put conversation text
/// in the URL itself. Pictures from the gateway are not affected.
@Riverpod(keepAlive: true)
class LoadRemoteMediaSetting extends _$LoadRemoteMediaSetting with StoredFlag {
  @override
  String get key => PreferenceKeys.loadRemoteMedia;

  @override
  bool get fallback => false;

  @override
  bool build() => load();
}
