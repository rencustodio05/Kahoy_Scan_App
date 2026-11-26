import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_theme.dart';
import '../../data/store/kahoy_store.dart';
import '../../widgets/app_header.dart';
import '../../widgets/recent_scan_tile.dart';
import '../catalog/species_catalog_screen.dart';
import '../collection/collection_screen.dart';
import '../history/scan_detail_screen.dart';
import '../history/scan_history_screen.dart';
import '../map/scan_map_screen.dart';
import '../scan/capture_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selected = 0;
  final Set<int> _visited = {0};

  void _select(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selected = index;
      _visited.add(index);
    });
  }

  void _scan() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push<void>(CaptureScreen.route());
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _FieldHome(onSelect: _select, onScan: _scan),
      const SpeciesCatalogScreen(),
      const ScanMapScreen(),
      const ScanHistoryScreen(),
    ];
    final showNavigation = MediaQuery.viewInsetsOf(context).bottom == 0;

    return PopScope(
      canPop: _selected == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selected != 0) _select(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _selected,
          sizing: StackFit.expand,
          children: [
            for (var i = 0; i < pages.length; i++)
              _visited.contains(i)
                  ? TickerMode(enabled: i == _selected, child: pages[i])
                  : const SizedBox.shrink(),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: showNavigation
            ? FloatingActionButton(
                tooltip: 'Open bark scanner',
                onPressed: _scan,
                shape: const CircleBorder(),
                backgroundColor: AppColors.shutterRing,
                foregroundColor: AppColors.cream,
                child: const Icon(Icons.photo_camera_rounded, size: 27),
              )
            : null,
        bottomNavigationBar: showNavigation
            ? _FieldNavigation(selectedIndex: _selected, onSelect: _select)
            : null,
      ),
    );
  }
}

class _FieldNavigation extends StatelessWidget {
  const _FieldNavigation({required this.selectedIndex, required this.onSelect});

  static const _destinations = [
    ('Home', Icons.home_outlined, Icons.home_rounded),
    ('Catalog', Icons.menu_book_outlined, Icons.menu_book_rounded),
    ('Locations', Icons.location_on_outlined, Icons.location_on_rounded),
    ('History', Icons.history_rounded, Icons.history_rounded),
  ];

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return BottomAppBar(
      color: AppColors.forestDeep,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const CircularNotchedRectangle(),
      notchMargin: 6,
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _destinations.length; i++) ...[
            if (i == 2) const SizedBox(width: 68),
            Expanded(child: _destination(i)),
          ],
        ],
      ),
    );
  }

  Widget _destination(int index) {
    final (label, icon, selectedIcon) = _destinations[index];
    final selected = index == selectedIndex;
    final color = selected
        ? AppColors.mint
        : AppColors.cream.withValues(alpha: .72);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: () => onSelect(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? selectedIcon : icon, color: color, size: 22),
            const SizedBox(height: AppSpacing.xs),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldHome extends StatelessWidget {
  const _FieldHome({required this.onSelect, required this.onScan});

  final ValueChanged<int> onSelect;
  final VoidCallback onScan;

  Future<void> _openCollection(BuildContext context) async {
    final browseHistory = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const CollectionScreen()),
    );
    if (context.mounted && browseHistory == true) onSelect(3);
  }

  @override
  Widget build(BuildContext context) {
    final store = KahoyStore.instance;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final scans = store.scans.take(3).toList();
          return CustomScrollView(
            key: const PageStorageKey('field-home'),
            slivers: [
              const SliverToBoxAdapter(child: AppHeader()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.xxl,
                ),
                sliver: SliverList.list(
                  children: [
                    _ScanHero(onScan: onScan),
                    const SizedBox(height: AppSpacing.lg),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _ExploreCard(
                              icon: Icons.menu_book_outlined,
                              label: 'Species Catalog',
                              onTap: () => onSelect(1),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: _ExploreCard(
                              icon: Icons.location_on_outlined,
                              label: 'Locations',
                              onTap: () => onSelect(2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Card(
                      child: ListTile(
                        onTap: () => _openCollection(context),
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.mint,
                          foregroundColor: AppColors.forest,
                          child: Icon(Icons.bookmark_border_rounded),
                        ),
                        title: const Text(
                          'Collection',
                          style: AppTextStyles.shortcutTitle,
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Recent Scans',
                            style: AppTextStyles.sectionTitle,
                          ),
                        ),
                        TextButton(
                          onPressed: () => onSelect(3),
                          child: const Text('Scan History'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (scans.isEmpty)
                      const _EmptyRecentState()
                    else
                      for (final scan in scans)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: RecentScanTile(
                            scan: scan,
                            speciesName:
                                store.speciesById(scan.speciesId)?.commonName ??
                                'No exact match',
                            onTap: () => Navigator.of(context).push<void>(
                              MaterialPageRoute<void>(
                                builder: (_) => ScanDetailScreen(scan: scan),
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ScanHero extends StatelessWidget {
  const _ScanHero({required this.onScan});

  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.xl),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/images/capture_viewfinder.png',
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
              excludeFromSemantics: true,
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.forestDeep,
                    Color(0xEB122E22),
                    Color(0x40122E22),
                  ],
                  stops: [0, .44, 1],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Identify trees\nby their bark',
                  style: AppTextStyles.heroHeading.copyWith(
                    fontSize: 34,
                    height: 1.12,
                    color: AppColors.cream,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                FilledButton.icon(
                  onPressed: onScan,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.cream,
                    foregroundColor: AppColors.forestDeep,
                  ),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Scan Bark'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExploreCard extends StatelessWidget {
  const _ExploreCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.mint,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Icon(icon, color: AppColors.forest),
                    ),
                  ),
                  const Icon(
                    Icons.north_east,
                    size: 17,
                    color: AppColors.brown,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(label, style: AppTextStyles.shortcutTitle),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyRecentState extends StatelessWidget {
  const _EmptyRecentState();

  @override
  Widget build(BuildContext context) {
    return const Card(
      color: AppColors.mint,
      child: ListTile(
        contentPadding: EdgeInsets.all(AppSpacing.lg),
        leading: Icon(Icons.history_outlined, color: AppColors.forest),
        title: Text('No scans yet', style: AppTextStyles.fileName),
        subtitle: Text('Your bark scans will appear here.'),
      ),
    );
  }
}
