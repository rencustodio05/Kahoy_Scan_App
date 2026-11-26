import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../data/store/kahoy_store.dart';

class ScanBookmarkButton extends StatefulWidget {
  const ScanBookmarkButton({super.key, required this.scanId});

  final String scanId;

  @override
  State<ScanBookmarkButton> createState() => _ScanBookmarkButtonState();
}

class _ScanBookmarkButtonState extends State<ScanBookmarkButton> {
  bool _busy = false;

  Future<void> _setSaved(bool saved) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final changed = await KahoyStore.instance.setCollectionSaved(
        widget.scanId,
        saved: saved,
      );
      if (changed && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 2),
              content: Text(
                saved ? 'Saved to Collection' : 'Removed from Collection',
              ),
            ),
          );
      }
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not update Collection. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = KahoyStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final saved = store.isInCollection(widget.scanId);
        return IconButton(
          color: AppColors.forest,
          tooltip: saved ? 'Remove from Collection' : 'Save to Collection',
          isSelected: saved,
          onPressed: _busy ? null : () => _setSaved(!saved),
          icon: const Icon(Icons.bookmark_border_rounded),
          selectedIcon: const Icon(Icons.bookmark_rounded),
        );
      },
    );
  }
}
