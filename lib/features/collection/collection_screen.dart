import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/scan_history.dart';
import '../../data/models/species.dart';
import '../../data/services/photo_storage.dart';
import '../../data/store/kahoy_store.dart';
import '../../widgets/recent_scan_tile.dart' show formatScanTimestamp;
import '../../widgets/scan_bookmark_button.dart';
import '../history/scan_detail_screen.dart';

enum _CollectionSort {
  newest('Newest'),
  oldest('Oldest'),
  species('Species name');

  const _CollectionSort(this.label);
  final String label;
}

class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key});

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  final _search = TextEditingController();
  _CollectionSort _sort = _CollectionSort.newest;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = KahoyStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Collection')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([store, _search]),
          builder: (context, _) {
            final saved = store.collectionScans;
            final query = _search.text.trim().toLowerCase();
            final items =
                [
                      for (final scan in saved)
                        (
                          scan: scan,
                          species: store.speciesById(scan.speciesId),
                        ),
                    ]
                    .where(
                      (item) =>
                          (item.species?.commonName ?? 'No exact match')
                              .toLowerCase()
                              .contains(query) ||
                          (item.species?.scientificName ?? '')
                              .toLowerCase()
                              .contains(query),
                    )
                    .toList();
            items.sort((a, b) {
              final newestFirst = b.scan.timestamp.compareTo(a.scan.timestamp);
              if (_sort == _CollectionSort.oldest) return -newestFirst;
              if (_sort == _CollectionSort.species) {
                final byName = (a.species?.commonName ?? 'No exact match')
                    .toLowerCase()
                    .compareTo(
                      (b.species?.commonName ?? 'No exact match').toLowerCase(),
                    );
                if (byName != 0) return byName;
              }
              return newestFirst;
            });

            return CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.sm,
                      AppSpacing.xl,
                      AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Your saved tree scans.',
                          style: AppTextStyles.reviewBody,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        TextField(
                          controller: _search,
                          textInputAction: TextInputAction.search,
                          onTapOutside: (_) => FocusScope.of(context).unfocus(),
                          decoration: InputDecoration(
                            hintText: 'Search saved scans',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: _search.clear,
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                            filled: true,
                            fillColor: AppColors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AppRadii.lg),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AppRadii.lg),
                              borderSide: const BorderSide(
                                color: AppColors.forestOverlay,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                query.isEmpty
                                    ? '${saved.length} saved ${saved.length == 1 ? 'scan' : 'scans'}'
                                    : '${items.length} of ${saved.length} saved scans',
                                style: AppTextStyles.fileName,
                              ),
                            ),
                            PopupMenuButton<_CollectionSort>(
                              tooltip: 'Sort saved scans',
                              initialValue: _sort,
                              onSelected: (sort) =>
                                  setState(() => _sort = sort),
                              itemBuilder: (_) => [
                                for (final sort in _CollectionSort.values)
                                  PopupMenuItem(
                                    value: sort,
                                    child: Text(sort.label),
                                  ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: AppSpacing.sm,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.sort_rounded,
                                      size: 18,
                                      color: AppColors.forest,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Text(
                                      _sort.label,
                                      style: AppTextStyles.viewAll,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: saved.isEmpty
                        ? const _EmptyCollection()
                        : const Center(
                            child: Text('No saved scans match your search.'),
                          ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.xxl,
                    ),
                    sliver: SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.md),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return _CollectionCard(
                          key: ValueKey(item.scan.id),
                          scan: item.scan,
                          species: item.species,
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CollectionCard extends StatelessWidget {
  const _CollectionCard({super.key, required this.scan, this.species});

  final ScanHistory scan;
  final Species? species;

  @override
  Widget build(BuildContext context) {
    final location = scan.location;
    const photoPlaceholder = ColoredBox(
      color: AppColors.mint,
      child: Center(child: Icon(Icons.park_outlined, color: AppColors.forest)),
    );
    final scientificName = species?.scientificName ?? '';

    return Card(
      child: InkWell(
        onTap: () {
          FocusScope.of(context).unfocus();
          Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => ScanDetailScreen(scan: scan),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.md),
                child: SizedBox.square(
                  dimension: 64,
                  child: scan.imagePath.isEmpty
                      ? photoPlaceholder
                      : Image(
                          image: ResizeImage(
                            imageFromPath(scan.imagePath),
                            width: 240,
                          ),
                          fit: BoxFit.cover,
                          semanticLabel: 'Captured bark',
                          errorBuilder: (_, _, _) => photoPlaceholder,
                        ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      species?.commonName ?? 'No exact match',
                      style: AppTextStyles.speciesName,
                    ),
                    if (scientificName.isNotEmpty)
                      Text(
                        scientificName,
                        style: AppTextStyles.timestamp.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      '${(scan.confidenceScore * 100).round()}% confidence',
                      style: AppTextStyles.confidenceHigh,
                    ),
                    Text(
                      formatScanTimestamp(scan.timestamp),
                      style: AppTextStyles.timestamp,
                    ),
                    if (location != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'GPS ${location.latitude.toStringAsFixed(6)}, ${location.longitude.toStringAsFixed(6)}',
                        style: AppTextStyles.timestamp,
                      ),
                    ],
                  ],
                ),
              ),
              ScanBookmarkButton(scanId: scan.id),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyCollection extends StatelessWidget {
  const _EmptyCollection();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 32,
              backgroundColor: AppColors.mint,
              foregroundColor: AppColors.forest,
              child: Icon(Icons.bookmark_border_rounded, size: 30),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Text(
              'No saved scans yet',
              style: AppTextStyles.sectionTitle,
              textAlign: TextAlign.center,
            ),
            const Text(
              'Save your favorite tree scans to build your personal collection.',
              style: AppTextStyles.reviewBody,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.history_rounded),
              label: const Text('Browse Scan History'),
            ),
          ],
        ),
      ),
    );
  }
}
