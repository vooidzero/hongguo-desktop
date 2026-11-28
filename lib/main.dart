import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const HongguoApp());

class HongguoApp extends StatelessWidget {
  const HongguoApp({super.key});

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
      home: const DesktopShell(),
    );
  }
}

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  int _destination = 0;
  bool _comic = true;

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
                    '桌面客户端开发预览 · 接口尚未接入',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 32),
                  if (_destination == 0) ...[
                    const TextField(
                      enabled: false,
                      decoration: InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: '搜索短剧（即将接入）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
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
                    const SizedBox(height: 36),
                    const _EmptySection(
                      title: '最近观看',
                      description: '观看后，可从这里打开该季最近播放的分集。',
                      icon: Icons.history,
                    ),
                    const SizedBox(height: 24),
                    const _EmptySection(
                      title: '我的收藏',
                      description: '收藏的短剧分季将在这里展示，并显示观看到第几集。',
                      icon: Icons.bookmark_outline,
                    ),
                  ] else
                    _EmptySection(
                      title: _destination == 1 ? '暂无收藏' : '暂无观看记录',
                      description: _destination == 1
                          ? '收藏的短剧分季将在这里展示，并显示观看到第几集。'
                          : '观看后，可从这里打开该季最近播放的分集。',
                      icon: _destination == 1
                          ? Icons.bookmark_outline
                          : Icons.history,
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

class _EmptySection extends StatelessWidget {
  const _EmptySection({
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 24),
            Icon(icon, size: 32),
            const SizedBox(height: 12),
            Text(description),
          ],
        ),
      ),
    );
  }
}
