import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'search_panel.dart';
import 'library_store.dart';
import 'library_section.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const HongguoApp());
}

class HongguoApp extends StatelessWidget {
  const HongguoApp({super.key, this.library});
  final LibraryStore? library;

  @override
  Widget build(BuildContext context) {
    final (fontFamily, fontFallback) = switch (defaultTargetPlatform) {
      TargetPlatform.windows => (
        'Segoe UI',
        const ['Microsoft YaHei UI', 'Microsoft YaHei'],
      ),
      TargetPlatform.macOS => ('PingFang SC', const ['Helvetica Neue']),
      _ => (null, const <String>[]),
    };
    return MaterialApp(
      title: '红果桌面',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      themeMode: ThemeMode.light,
      theme: ThemeData(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFallback,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF008B76),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F9F8),
        navigationRailTheme: const NavigationRailThemeData(
          backgroundColor: Colors.white,
        ),
        cardTheme: const CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        useMaterial3: true,
      ),
      home: DesktopShell(library: library),
    );
  }
}

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key, this.library});
  final LibraryStore? library;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  int _destination = 0;
  bool _comic = true;
  late final library = widget.library ?? LibraryStore();
  @override
  void initState() {
    super.initState();
    library.addListener(_refresh);
    if (!library.ready) library.load();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    library.removeListener(_refresh);
    if (widget.library == null) library.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              selectedIndex: _destination,
              onDestinationSelected: (value) =>
                  setState(() => _destination = value),
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Icon(Icons.play_circle_fill_rounded, size: 36),
              ),
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: Text('首页'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.bookmark_outline),
                  selectedIcon: Icon(Icons.bookmark),
                  label: Text('收藏'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.history),
                  label: Text('历史'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(32),
                children: [
                  Text(
                    ['红果桌面', '我的收藏', '观看历史'][_destination],
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '搜索短剧，选择一季开始观看',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 32),
                  if (library.error != null)
                    Row(
                      children: [
                        Expanded(child: Text(library.error!)),
                        TextButton(
                          onPressed: library.retrySave,
                          child: const Text('重试保存/读取'),
                        ),
                      ],
                    ),
                  if (_destination == 0) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: true, label: Text('漫剧')),
                          ButtonSegment(value: false, label: Text('真人剧')),
                        ],
                        selected: {_comic},
                        onSelectionChanged: (values) =>
                            setState(() => _comic = values.single),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SearchPanel(comic: _comic, library: library),
                    const SizedBox(height: 36),
                    LibrarySection(
                      library: library,
                      favorites: false,
                      limit: 6,
                    ),
                    const SizedBox(height: 24),
                    LibrarySection(library: library, favorites: true, limit: 6),
                  ] else
                    LibrarySection(
                      key: ValueKey(_destination),
                      library: library,
                      favorites: _destination == 1,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
