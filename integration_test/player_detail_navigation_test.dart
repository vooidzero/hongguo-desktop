import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:hongguo_desktop/catalog_service.dart';
import 'package:hongguo_desktop/detail_page.dart';
import 'package:hongguo_desktop/library_section.dart';
import 'package:hongguo_desktop/library_store.dart';
import 'package:hongguo_desktop/player_page.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'library player replaces route; detail player returns to same detail',
    (tester) async {
      MediaKit.ensureInitialized();
      final service = CatalogService();
      final directory = await Directory.systemTemp.createTemp(
        'hongguo-navigation-',
      );
      final file = File('${directory.path}/library.json');
      final library = LibraryStore(file: file);
      addTearDown(() async {
        service.close();
        library.dispose();
        if (await file.exists()) await file.delete();
        await directory.delete();
      });
      await library.load();
      final client = await service.client;
      final search = await client.search('全球死考');
      final detail = await client.getSeries(search.items.first.id);
      await library.markPlayed(
        detail,
        detail.episodes.firstWhere((e) => !e.disabled),
      );
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: Scaffold(
            body: SingleChildScrollView(
              child: LibrarySection(library: library, favorites: false),
            ),
          ),
        ),
      );
      Future<void> until(bool Function() condition) async {
        final deadline = DateTime.now().add(const Duration(seconds: 40));
        while (!condition() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(condition(), isTrue);
        await tester.pump(const Duration(milliseconds: 500));
      }

      // A history card opens playback directly.
      await tester.tap(find.text(detail.summary.title));
      await until(() => find.byType(PlayerPage).evaluate().isNotEmpty);
      await tester.tap(find.widgetWithText(TextButton, '剧集详情'));
      await until(() => find.byType(DetailPage).evaluate().isNotEmpty);
      expect(find.byType(PlayerPage, skipOffstage: false), findsNothing);
      await tester.tap(find.byType(BackButton));
      await until(() => find.byType(LibrarySection).evaluate().isNotEmpty);
      expect(navigator.currentState!.canPop(), isFalse);

      // The detail entry pushes playback; returning must reuse the existing state.
      await tester.tap(find.text('查看详情'));
      await until(() => find.byType(DetailPage).evaluate().isNotEmpty);
      final original = tester.state(find.byType(DetailPage));
      await tester.tap(find.byType(FilledButton).first);
      await until(() => find.byType(PlayerPage).evaluate().isNotEmpty);
      await tester.tap(find.widgetWithText(TextButton, '剧集详情'));
      await until(() => find.byType(DetailPage).evaluate().isNotEmpty);
      expect(
        identical(tester.state(find.byType(DetailPage)), original),
        isTrue,
      );
      expect(find.byType(PlayerPage, skipOffstage: false), findsNothing);
      await tester.tap(find.byType(BackButton));
      await until(() => find.byType(LibrarySection).evaluate().isNotEmpty);
      expect(navigator.currentState!.canPop(), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    },
  );
}
