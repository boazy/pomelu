// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'remote_media_setting.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// "Automatically load web images", off by default: a picture or video
/// preview from another site in a reply loads only when tapped. Loading one
/// tells that site the phone's address and when the reply was read, and a
/// reply led on by text the agent read elsewhere can put conversation text
/// in the URL itself. Pictures from the gateway are not affected.

@ProviderFor(LoadRemoteMediaSetting)
final loadRemoteMediaSettingProvider = LoadRemoteMediaSettingProvider._();

/// "Automatically load web images", off by default: a picture or video
/// preview from another site in a reply loads only when tapped. Loading one
/// tells that site the phone's address and when the reply was read, and a
/// reply led on by text the agent read elsewhere can put conversation text
/// in the URL itself. Pictures from the gateway are not affected.
final class LoadRemoteMediaSettingProvider
    extends $NotifierProvider<LoadRemoteMediaSetting, bool> {
  /// "Automatically load web images", off by default: a picture or video
  /// preview from another site in a reply loads only when tapped. Loading one
  /// tells that site the phone's address and when the reply was read, and a
  /// reply led on by text the agent read elsewhere can put conversation text
  /// in the URL itself. Pictures from the gateway are not affected.
  LoadRemoteMediaSettingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'loadRemoteMediaSettingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$loadRemoteMediaSettingHash();

  @$internal
  @override
  LoadRemoteMediaSetting create() => LoadRemoteMediaSetting();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$loadRemoteMediaSettingHash() =>
    r'a1160cac7fcedab0671029752ea7a2428de9e62f';

/// "Automatically load web images", off by default: a picture or video
/// preview from another site in a reply loads only when tapped. Loading one
/// tells that site the phone's address and when the reply was read, and a
/// reply led on by text the agent read elsewhere can put conversation text
/// in the URL itself. Pictures from the gateway are not affected.

abstract class _$LoadRemoteMediaSetting extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
