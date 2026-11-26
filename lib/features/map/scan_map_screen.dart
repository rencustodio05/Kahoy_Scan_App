import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/capture_location.dart';
import '../../data/models/scan_history.dart';
import '../../data/services/capture_location_service.dart';
import '../../data/services/photo_storage.dart';
import '../../data/store/kahoy_store.dart';
import '../../widgets/recent_scan_tile.dart' show formatScanTimestamp;

const _tileUrl = String.fromEnvironment(
  'KAHOY_MAP_TILE_URL',
  defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
);
const _tileAttribution = String.fromEnvironment(
  'KAHOY_MAP_TILE_ATTRIBUTION',
  defaultValue: 'OpenStreetMap contributors',
);

LatLng _point(CaptureLocation fix) => LatLng(fix.latitude, fix.longitude);

String _coordinates(CaptureLocation fix) =>
    '${fix.latitude.toStringAsFixed(6)}, ${fix.longitude.toStringAsFixed(6)}';

String _speciesName(ScanHistory scan) =>
    KahoyStore.instance.speciesById(scan.speciesId)?.commonName ??
    'Unidentified species';

class ScanMapScreen extends StatefulWidget {
  const ScanMapScreen({super.key, this.initialScanId, this.tileProvider});

  final String? initialScanId;
  final TileProvider? tileProvider;

  @override
  State<ScanMapScreen> createState() => _ScanMapScreenState();
}

class _ScanMapScreenState extends State<ScanMapScreen> {
  final _map = MapController();
  final _locationService = CaptureLocationService();
  late final _tileProvider = widget.tileProvider ?? NetworkTileProvider();
  CaptureLocation? _currentLocation;
  String _speciesFilter = '';
  bool _showList = false;
  bool _tileError = false;
  bool _locating = false;
  bool _readingLocation = false;

  @override
  void dispose() {
    if (_readingLocation) unawaited(_locationService.cancel());
    _map.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final allowed = await _locationService.requestPermission();
    if (!mounted) return;
    CaptureLocation? location;
    if (allowed) {
      _readingLocation = true;
      try {
        location = await _locationService.read();
      } finally {
        _readingLocation = false;
      }
    }
    if (!mounted) return;

    setState(() {
      _locating = false;
      _currentLocation = location;
      if (location != null) _showList = false;
    });
    if (location != null) {
      _map.move(_point(location), 16);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            allowed
                ? 'No phone location available. Try again outdoors with Location on.'
                : 'Allow precise location to see your phone on the map.',
          ),
        ),
      );
    }
  }

  void _showTileError() {
    if (_tileError) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_tileError) setState(() => _tileError = true);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _showScans(List<ScanHistory> scans) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.cream,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .68,
        ),
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
          itemCount: scans.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (context, index) =>
              _ScanLocationCard(scan: scans[index]),
        ),
      ),
    );
  }

  void _selectSpecies(String? speciesId, List<ScanHistory> scans) {
    if (speciesId == null) return;
    setState(() => _speciesFilter = speciesId);
    final points = scans
        .where((scan) => speciesId.isEmpty || scan.speciesId == speciesId)
        .map((scan) => _point(scan.location!))
        .toSet();
    if (points.length == 1) {
      _map.move(points.first, 16);
    } else if (points.isNotEmpty) {
      _map.fitCamera(_bounds(points));
    }
  }

  CameraFit _bounds(Set<LatLng> points) => CameraFit.bounds(
    bounds: LatLngBounds.fromPoints(points.toList()),
    padding: const EdgeInsets.all(48),
    maxZoom: 16,
  );

  @override
  Widget build(BuildContext context) {
    final store = KahoyStore.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Locations'),
        actions: [
          IconButton.filledTonal(
            onPressed: _locating ? null : _locate,
            tooltip: 'Current phone location',
            icon: _locating
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location),
          ),
          const SizedBox(width: AppSpacing.lg),
        ],
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final scans = store.scans
                .where((scan) => scan.location != null)
                .toList();
            final species = <String, String>{
              for (final scan in scans) ?scan.speciesId: _speciesName(scan),
            };
            final filter = species.containsKey(_speciesFilter)
                ? _speciesFilter
                : '';
            final visible = scans
                .where((scan) => filter.isEmpty || scan.speciesId == filter)
                .toList();
            final points = <LatLng, List<ScanHistory>>{};
            ScanHistory? focused;
            for (final scan in visible) {
              (points[_point(scan.location!)] ??= []).add(scan);
              if (scan.id == widget.initialScanId) focused = scan;
            }
            final focusPoint = focused == null
                ? null
                : _point(focused.location!);
            final current = _currentLocation;

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    0,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.map_outlined),
                          label: Text('Map'),
                        ),
                        ButtonSegment(
                          value: true,
                          icon: Icon(Icons.format_list_bulleted),
                          label: Text('Saved locations'),
                        ),
                      ],
                      selected: {_showList},
                      onSelectionChanged: (selected) =>
                          setState(() => _showList = selected.single),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${visible.length} saved locations',
                          style: AppTextStyles.fileName,
                        ),
                      ),
                      if (species.length > 1)
                        Flexible(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: filter,
                            onChanged: (id) => _selectSpecies(id, scans),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('All species'),
                              ),
                              for (final entry in species.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(
                                    entry.value,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (_tileError && !_showList)
                  Material(
                    color: AppColors.mint,
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.cloud_off_outlined),
                      title: const Text('Some map tiles are unavailable.'),
                      trailing: TextButton(
                        onPressed: () => setState(() => _showList = true),
                        child: const Text('Open list'),
                      ),
                    ),
                  ),
                Expanded(
                  child: IndexedStack(
                    index: _showList ? 1 : 0,
                    sizing: StackFit.expand,
                    children: [
                      FlutterMap(
                        mapController: _map,
                        options: MapOptions(
                          initialCenter:
                              focusPoint ??
                              (points.isEmpty
                                  ? const LatLng(12.5, 122.3)
                                  : points.keys.first),
                          initialZoom: points.isEmpty ? 5 : 16,
                          initialCameraFit:
                              focusPoint == null && points.length > 1
                              ? _bounds(points.keys.toSet())
                              : null,
                          interactionOptions: const InteractionOptions(
                            flags:
                                InteractiveFlag.all & ~InteractiveFlag.rotate,
                          ),
                          backgroundColor: AppColors.mint,
                          minZoom: 2,
                          maxZoom: 19,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: _tileUrl,
                            tileProvider: _tileProvider,
                            userAgentPackageName: 'com.example.kahoy_scan',
                            panBuffer: 0,
                            errorTileCallback: (_, _, _) => _showTileError(),
                          ),
                          MarkerLayer(
                            markers: [
                              for (final entry in points.entries)
                                for (final scan in entry.value)
                                  Marker(
                                    key: ValueKey(scan.id),
                                    point: entry.key,
                                    width: 48,
                                    height: 48,
                                    alignment: Alignment.topCenter,
                                    child: IconButton(
                                      onPressed: () => _showScans(entry.value),
                                      tooltip: entry.value.length == 1
                                          ? _speciesName(scan)
                                          : '${entry.value.length} scans here',
                                      icon: Badge.count(
                                        count: entry.value.length,
                                        isLabelVisible: entry.value.length > 1,
                                        child: Icon(
                                          Icons.location_on,
                                          size: 36,
                                          color: scan.id == widget.initialScanId
                                              ? AppColors.brown
                                              : AppColors.forest,
                                        ),
                                      ),
                                    ),
                                  ),
                              if (current != null)
                                Marker(
                                  point: _point(current),
                                  width: 38,
                                  height: 38,
                                  child: Tooltip(
                                    message:
                                        '${current.isEstimate ? 'Estimated' : 'Current'} phone location · ±${current.accuracyMeters.ceil()} m',
                                    child: const Icon(
                                      Icons.my_location,
                                      color: Colors.blue,
                                      size: 26,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SimpleAttributionWidget(
                            source: Text(_tileAttribution),
                          ),
                        ],
                      ),
                      if (visible.isEmpty)
                        const Center(child: Text('No saved GPS locations yet.'))
                      else
                        ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          itemCount: visible.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.md),
                          itemBuilder: (context, index) => _ScanLocationCard(
                            scan: visible[index],
                            onViewOnMap: () {
                              setState(() => _showList = false);
                              _map.move(_point(visible[index].location!), 16);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                if (focused != null && !_showList)
                  ListTile(
                    tileColor: AppColors.white,
                    leading: const Icon(
                      Icons.place_outlined,
                      color: AppColors.forest,
                    ),
                    title: Text(
                      _speciesName(focused),
                      style: AppTextStyles.fileName,
                    ),
                    subtitle: Text(_coordinates(focused.location!)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showScans([focused!]),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ScanLocationCard extends StatelessWidget {
  const _ScanLocationCard({required this.scan, this.onViewOnMap});

  final ScanHistory scan;
  final VoidCallback? onViewOnMap;

  @override
  Widget build(BuildContext context) {
    final fix = scan.location!;
    return Card(
      margin: EdgeInsets.zero,
      color: AppColors.white,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (scan.imagePath.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.md),
                child: Image(
                  image: imageFromPath(scan.imagePath),
                  width: double.infinity,
                  height: 128,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(_speciesName(scan), style: AppTextStyles.speciesName),
            Text('${(scan.confidenceScore * 100).round()}% confidence'),
            Text(formatScanTimestamp(scan.timestamp)),
            const SizedBox(height: AppSpacing.sm),
            SelectableText(_coordinates(fix)),
            Text('Estimated accuracy ±${fix.accuracyMeters.ceil()} m'),
            if (onViewOnMap != null)
              TextButton.icon(
                onPressed: onViewOnMap,
                icon: const Icon(Icons.map_outlined),
                label: const Text('View on Map'),
              ),
          ],
        ),
      ),
    );
  }
}
