import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../data/models/scan_history.dart';
import '../../data/services/photo_storage.dart';
import '../../data/store/kahoy_store.dart';
import '../../widgets/recent_scan_tile.dart' show formatScanTimestamp;
import '../scan/capture_screen.dart';
import 'scan_detail_screen.dart';

const Color _cardBorder = Color.fromRGBO(27, 67, 50, 0.08);
const Color _lowRed = Color(0xFFC2503D);
const Color _lowRedSoft = Color(0xFFFBE4E1);

class ScanHistoryScreen extends StatelessWidget {
  const ScanHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan History'),
        actions: [
          ListenableBuilder(
            listenable: KahoyStore.instance,
            builder: (context, _) => IconButton(
              tooltip: 'Clear history',
              onPressed: KahoyStore.instance.scans.isEmpty
                  ? null
                  : () => _confirmClearHistory(context),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: _PrivacyBanner(),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: KahoyStore.instance,
                builder: (context, _) {
                  final scans = KahoyStore.instance.scans;
                  if (scans.isEmpty) return const _EmptyHistory();
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: scans.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final scan = scans[i];
                      return _HistoryCard(
                        scan: scan,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ScanDetailScreen(scan: scan),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _confirmClearHistory(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Clear history?'),
      content: const Text(
        'This will delete all saved scan records and their local photo files from this device.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Clear'),
        ),
      ],
    ),
  );

  if (confirmed != true) return;
  await KahoyStore.instance.clearHistory();
}

class _PrivacyBanner extends StatelessWidget {
  const _PrivacyBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.lock, size: 18, color: AppColors.forest),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Scan history is stored only on this device.',
              style: AppTextStyles.timestamp.copyWith(
                fontSize: 13,
                color: AppColors.brown,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.scan, required this.onTap});

  final ScanHistory scan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final species = KahoyStore.instance.speciesById(scan.speciesId);
    final hasMatch = species != null;
    final percent = (scan.confidenceScore * 100).round();

    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _cardBorder),
          ),
          child: Row(
            children: [
              _Thumb(scan: scan, hasMatch: hasMatch),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            hasMatch ? species.commonName : 'No exact match',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.speciesName.copyWith(
                              fontSize: 18,
                              letterSpacing: 0,
                              fontStyle: hasMatch
                                  ? FontStyle.normal
                                  : FontStyle.italic,
                              color: hasMatch
                                  ? AppColors.forestDeep
                                  : AppColors.brown,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: hasMatch ? AppColors.mint : _lowRedSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$percent%',
                            style: AppTextStyles.confidenceHigh.copyWith(
                              color: hasMatch ? AppColors.forest : _lowRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time,
                          size: 14,
                          color: AppColors.brown,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            formatScanTimestamp(scan.timestamp),
                            style: AppTextStyles.timestamp.copyWith(
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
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

class _Thumb extends StatelessWidget {
  const _Thumb({required this.scan, required this.hasMatch});

  final ScanHistory scan;
  final bool hasMatch;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (!hasMatch) {
      child = const ColoredBox(
        color: AppColors.mint,
        child: Center(
          child: Icon(Icons.warning_amber_rounded, size: 28, color: _lowRed),
        ),
      );
    } else {
      child = Image(
        image: imageFromPath(scan.imagePath),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const ColoredBox(
          color: AppColors.mint,
          child: Center(
            child: Icon(Icons.park_outlined, size: 28, color: AppColors.forest),
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(width: 64, height: 64, child: child),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 30,
              backgroundColor: AppColors.mint,
              foregroundColor: AppColors.forest,
              child: Icon(Icons.history_rounded, size: 30),
            ),
            const SizedBox(height: 16),
            const Text('No scans yet', style: AppTextStyles.sectionTitle),
            const Text(
              'Your scans are saved here after analysis.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(context).push<void>(CaptureScreen.route()),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Scan Bark'),
            ),
          ],
        ),
      ),
    );
  }
}
