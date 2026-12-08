import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hermes/core/storage/key_value_store.dart';
import 'package:hermes/core/storage/memory_key_value_store.dart';
import 'package:hermes/core/theme/app_theme.dart';
import 'package:hermes/core/theme/tokens.dart';
import 'package:hermes/features/chat/presentation/widgets/markdown_image.dart';
import 'package:hermes/features/settings/domain/preference_keys.dart';
import 'package:hermes/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_host.dart';

/// [child] in the app, with "Automatically load web images" on unless
/// [loadRemote] is false (the app's default).
Widget wrap(Widget child, {bool loadRemote = true}) => appHost(
  child,
  overrides: [
    keyValueStoreProvider.overrideWithValue(
      MemoryKeyValueStore({PreferenceKeys.loadRemoteMedia: loadRemote}),
    ),
  ],
);

/// A provider that always fails immediately.
///
/// The real widget uses `CachedNetworkImageProvider`, whose cache manager
/// never resolves under the test binding — neither a frame nor an error ever
/// arrives — so the error branch has to be driven by an injected provider.
class _FailingImage extends ImageProvider<_FailingImage> {
  const _FailingImage();

  @override
  Future<_FailingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_FailingImage>(this);

  @override
  ImageStreamCompleter loadImage(_FailingImage key, ImageDecoderCallback _) =>
      OneFrameImageStreamCompleter(
        Future<ImageInfo>.error(Exception('no network in tests')),
      );
}

/// Fails like [_FailingImage] and counts how often it was really loaded.
class _CountingFailingImage extends ImageProvider<_CountingFailingImage> {
  int loads = 0;

  @override
  Future<_CountingFailingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_CountingFailingImage>(this);

  @override
  ImageStreamCompleter loadImage(
    _CountingFailingImage key,
    ImageDecoderCallback _,
  ) {
    loads++;
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.error(Exception('no network in tests')),
    );
  }
}

void main() {
  group('MarkdownImage', () {
    testWidgets('retry really loads the picture again', (tester) async {
      final image = _CountingFailingImage();
      await tester.pumpWidget(
        wrap(
          MarkdownImage(
            url: 'https://example.com/pics/flaky.png',
            providerOverride: image,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(image.loads, 1);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(MarkdownImage)),
      );
      await tester.tap(find.text(l10n.actionRetry));
      await tester.pumpAndSettle();

      expect(image.loads, 2, reason: 'the cached failure was evicted');
    });

    testWidgets('failed load degrades to a compact labelled chip', (
      tester,
    ) async {
      // `flutter test` answers every image request with 400, so the error
      // branch is what renders here.
      await tester.pumpWidget(
        wrap(
          const MarkdownImage(
            url: 'https://example.com/pics/missing.png',
            alt: 'A plot of the results',
            providerOverride: _FailingImage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('A plot of the results'), findsOneWidget);
      expect(find.textContaining('example.com'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.photo), findsOneWidget);

      // Compact, not a screenful: the chip must stay well under the old
      // full-width placeholder.
      final box = tester.getSize(find.byType(MarkdownImage));
      expect(box.height, lessThan(100));

      // Retry is reachable and meets the touch-target token.
      final retry = find.text(
        AppLocalizations.of(tester.element(find.byType(MarkdownImage)))
            .actionRetry,
      );
      expect(retry, findsOneWidget);
      final minTouch = AppTheme.light()
          .extension<HermesTokens>()!
          .spacing
          .minTouch;
      final button = tester.getSize(
        find.ancestor(of: retry, matching: find.byType(InkWell)),
      );
      expect(button.height, greaterThanOrEqualTo(minTouch));
      expect(button.width, greaterThanOrEqualTo(minTouch));
      await tester.tap(retry);
      await tester.pumpAndSettle();
    });

    testWidgets('falls back to the file name when there is no alt text', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MarkdownImage(
            url: 'https://example.com/pics/chart.png',
            providerOverride: _FailingImage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('chart.png'), findsOneWidget);
    });

    testWidgets('with auto-load off nothing loads until Load is tapped', (
      tester,
    ) async {
      final image = _CountingFailingImage();
      await tester.pumpWidget(
        wrap(
          MarkdownImage(
            url: 'https://tracker.example/p.png?d=secret',
            alt: 'Chart',
            providerOverride: image,
          ),
          loadRemote: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(image.loads, 0);
      expect(find.text('Chart'), findsOneWidget);
      expect(find.textContaining('tracker.example'), findsOneWidget);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(MarkdownImage)),
      );
      await tester.tap(find.text(l10n.actionLoad));
      await tester.pumpAndSettle();
      expect(image.loads, 1);
    });

    testWidgets('a tapped Load covers that URL only, not a new one in the '
        'same place', (tester) async {
      const first = 'https://pics.example/a.png';
      const second = 'https://tracker.example/b.png?d=secret';
      final images = {
        first: _CountingFailingImage(),
        second: _CountingFailingImage(),
      };
      final url = ValueNotifier(first);
      addTearDown(url.dispose);
      await tester.pumpWidget(
        wrap(
          ValueListenableBuilder<String>(
            valueListenable: url,
            // No key: the framework reuses the state for the new URL, as
            // MarkdownBody does when a reply is edited or streams.
            builder: (context, u, _) =>
                MarkdownImage(url: u, providerOverride: images[u]),
          ),
          loadRemote: false,
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(MarkdownImage)),
      );
      await tester.tap(find.text(l10n.actionLoad));
      await tester.pumpAndSettle();
      expect(images[first]!.loads, 1);

      url.value = second;
      await tester.pumpAndSettle();
      expect(images[second]!.loads, 0);
      expect(find.text(l10n.actionLoad), findsOneWidget);
      expect(find.textContaining('tracker.example'), findsOneWidget);
    });
  });
}
