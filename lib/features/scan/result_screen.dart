import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../data/models/scan_history.dart';
import '../../data/services/classification_result.dart';
import '../../data/store/kahoy_store.dart';
import '../../widgets/capture_location_card.dart';
import '../../widgets/scan_bookmark_button.dart';
import '../catalog/species_details_screen.dart';
import 'capture_screen.dart';

const Color _cardFill = Color.fromRGBO(255, 255, 255, 0.7);

class ResultScreen extends StatelessWidget {
  const ResultScreen({
    super.key,
    required this.image,
    required this.result,
    required this.scan,
  });

  final ImageProvider image;
  final ClassificationResult result;
  final ScanHistory scan;

  void _scanAgain(BuildContext context) {
    final navigator = Navigator.of(context);
    var foundCapture = false;
    navigator.popUntil((route) {
      foundCapture = route.settings.name == CaptureScreen.routeName;
      return foundCapture || route.isFirst;
    });
    if (!foundCapture) navigator.push<void>(CaptureScreen.route());
  }

  @override
  Widget build(BuildContext context) {
    final percent = (result.confidence * 100).round();
    final species =
        KahoyStore.instance.speciesById(scan.speciesId) ??
        KahoyStore.instance.speciesByCommonName(result.commonName);

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const Text('Scan Result'),
        actions: [
          ScanBookmarkButton(scanId: scan.id),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HeroImage(image: image),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        result.commonName,
                        style: AppTextStyles.heroHeading.copyWith(
                          fontSize: 30,
                          height: 1.15,
                        ),
                      ),
                      if (result.scientificName.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          result.scientificName,
                          style: AppTextStyles.reviewBody.copyWith(
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        '$percent% confidence',
                        style: AppTextStyles.fileName,
                      ),
                      const SizedBox(height: 8),
                      _Bar(
                        value: result.confidence,
                        color: AppColors.forest,
                        height: 8,
                      ),
                      if (species != null) ...[
                        const SizedBox(height: 16),
                        FilledButton.tonalIcon(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  SpeciesDetailsScreen(species: species),
                            ),
                          ),
                          icon: const Icon(Icons.menu_book_outlined),
                          label: const Text('View Species Details'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              CaptureLocationCard(location: scan.location, scanId: scan.id),
              const SizedBox(height: 24),
              Text(
                'Other possible species',
                style: AppTextStyles.speciesName.copyWith(letterSpacing: 0),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _cardFill,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < result.others.length; i++) ...[
                      _OtherRow(candidate: result.others[i]),
                      if (i != result.others.length - 1)
                        const SizedBox(height: 16),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (result.note.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.amberSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: AppColors.amber,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.park,
                          size: 18,
                          color: AppColors.cream,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          result.note,
                          style: AppTextStyles.reviewBody.copyWith(
                            color: AppColors.forestDeep,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _scanAgain(context),
                  icon: const Icon(Icons.photo_camera_outlined, size: 20),
                  label: const Text('Scan Again'),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 14,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Saved to Scan History',
                      style: AppTextStyles.fileMeta,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroImage extends StatelessWidget {
  const _HeroImage({required this.image});

  final ImageProvider image;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: AspectRatio(
        aspectRatio: 16 / 10,
        child: Image(
          image: image,
          fit: BoxFit.cover,
          semanticLabel: 'Scanned bark photo',
        ),
      ),
    );
  }
}

class _OtherRow extends StatelessWidget {
  const _OtherRow({required this.candidate});

  final Candidate candidate;

  @override
  Widget build(BuildContext context) {
    final percent = (candidate.confidence * 100).round();

    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.mint,
            image: candidate.thumbnail == null
                ? null
                : DecorationImage(
                    image: candidate.thumbnail!,
                    fit: BoxFit.cover,
                  ),
          ),
          child: candidate.thumbnail == null
              ? const Icon(
                  Icons.park_outlined,
                  size: 20,
                  color: AppColors.forest,
                )
              : null,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      candidate.name,
                      style: AppTextStyles.fileName.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    '$percent%',
                    style: AppTextStyles.confidenceHigh.copyWith(
                      color: AppColors.mutedForest,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _Bar(
                value: candidate.confidence,
                color: AppColors.brown,
                height: 6,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.color, required this.height});

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(999);
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: radius,
            ),
          ),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, borderRadius: radius),
            ),
          ),
        ],
      ),
    );
  }
}
