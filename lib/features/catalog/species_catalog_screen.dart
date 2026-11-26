import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/species.dart';
import '../../data/services/photo_storage.dart';
import '../../data/store/kahoy_store.dart';
import 'species_details_screen.dart';

class SpeciesCatalogScreen extends StatefulWidget {
  const SpeciesCatalogScreen({super.key});

  @override
  State<SpeciesCatalogScreen> createState() => _SpeciesCatalogScreenState();
}

class _SpeciesCatalogScreenState extends State<SpeciesCatalogScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(Species species) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SpeciesDetailsScreen(species: species),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = KahoyStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Species Catalog')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([store, _search]),
          builder: (context, _) {
            final all = store.activeSpecies;
            final query = _search.text.trim().toLowerCase();
            final items = all
                .where(
                  (species) =>
                      species.commonName.toLowerCase().contains(query) ||
                      species.scientificName.toLowerCase().contains(query),
                )
                .toList();
            final count = items.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.sm,
                    AppSpacing.xl,
                    AppSpacing.md,
                  ),
                  child: TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onTapOutside: (_) => FocusScope.of(context).unfocus(),
                    decoration: InputDecoration(
                      hintText: 'Search common or scientific name',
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
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.md,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    children: [
                      Text(
                        query.isEmpty
                            ? '$count species'
                            : '$count of ${all.length} species',
                        style: AppTextStyles.fileName,
                      ),
                      const Text(
                        'Available offline',
                        style: AppTextStyles.timestamp,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? _EmptyCatalog(
                          searching: query.isNotEmpty,
                          onClear: _search.clear,
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final scale =
                                MediaQuery.textScalerOf(context).scale(16) / 16;
                            final columns =
                                constraints.maxWidth < 360 || scale > 1.3
                                ? 1
                                : (constraints.maxWidth / 175).floor().clamp(
                                    2,
                                    5,
                                  );
                            return GridView.builder(
                              key: const PageStorageKey('species-grid'),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.xl,
                                0,
                                AppSpacing.xl,
                                AppSpacing.xxl,
                              ),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    crossAxisSpacing: AppSpacing.md,
                                    mainAxisSpacing: AppSpacing.md,
                                    mainAxisExtent: 126 + 88 * scale,
                                  ),
                              itemCount: count,
                              itemBuilder: (context, index) {
                                final species = items[index];
                                return _SpeciesCard(
                                  species: species,
                                  onTap: () => _open(species),
                                );
                              },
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

class _SpeciesCard extends StatelessWidget {
  const _SpeciesCard({required this.species, required this.onTap});

  final Species species;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Image(
                image: ResizeImage(
                  imageFromPath(species.imagePath),
                  width: 420,
                ),
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const ColoredBox(
                  color: AppColors.mint,
                  child: Center(
                    child: Icon(
                      Icons.park_outlined,
                      size: 36,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    species.commonName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.speciesName,
                  ),
                  Text(
                    species.scientificName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.timestamp.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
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

class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog({required this.searching, required this.onClear});

  final bool searching;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              searching ? Icons.search_off_rounded : Icons.park_outlined,
              size: 36,
              color: AppColors.forest,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              searching ? 'No matching species' : 'No species available',
              style: AppTextStyles.sectionTitle,
              textAlign: TextAlign.center,
            ),
            if (searching) ...[
              const Text(
                'Try a different common or scientific name.',
                textAlign: TextAlign.center,
              ),
              TextButton(onPressed: onClear, child: const Text('Clear search')),
            ],
          ],
        ),
      ),
    );
  }
}
