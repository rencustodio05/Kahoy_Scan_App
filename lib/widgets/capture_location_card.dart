import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_text_styles.dart';
import '../core/theme/app_theme.dart';
import '../data/models/capture_location.dart';
import '../features/map/scan_map_screen.dart';

class CaptureLocationCard extends StatelessWidget {
  const CaptureLocationCard({super.key, required this.location, this.scanId});

  final CaptureLocation? location;
  final String? scanId;

  @override
  Widget build(BuildContext context) {
    final fix = location;
    return Card(
      margin: EdgeInsets.zero,
      color: AppColors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.mint,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: const Padding(
                padding: EdgeInsets.all(AppSpacing.sm),
                child: Icon(
                  Icons.location_on_outlined,
                  color: AppColors.forest,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Phone location', style: AppTextStyles.fileName),
                  const SizedBox(height: 4),
                  if (fix == null)
                    const Text('No phone location was recorded for this scan.')
                  else ...[
                    SelectableText(
                      'Latitude ${fix.latitude.toStringAsFixed(6)}\n'
                      'Longitude ${fix.longitude.toStringAsFixed(6)}',
                    ),
                    Text('Estimated accuracy ±${fix.accuracyMeters.ceil()} m'),
                    if (scanId != null)
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ScanMapScreen(initialScanId: scanId),
                          ),
                        ),
                        icon: const Icon(Icons.map_outlined),
                        label: const Text('View on Map'),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
