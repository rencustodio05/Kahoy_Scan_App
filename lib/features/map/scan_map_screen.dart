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

class _ScanMapScreenState extends State<ScanMapScreen>
    with SingleTickerProviderStateMixin {
  static const _minSheetSize = .12;
  static const _collapsedSheetSize = .14;
  static const _expandedSheetSize = .85;
  static const _moveDuration = Duration(milliseconds: 380);

  final _map = MapController();
  final _sheet = DraggableScrollableController();
  final _locationService = CaptureLocationService();
  late final _tileProvider = widget.tileProvider ?? NetworkTileProvider();
  late final _cameraAnimation = AnimationController(
    vsync: this,
    duration: _moveDuration,
  );
  ScrollController? _sheetContent;
  VoidCallback? _cameraFrame;
  CaptureLocation? _currentLocation;
  String? _selectedScanId;
  String _speciesFilter = '';
  bool _locating = false;
  bool _readingLocation = false;

  @override
  void initState() {
    super.initState();
    _selectedScanId = widget.initialScanId;
    _cameraAnimation.addListener(() => _cameraFrame?.call());
  }

  @override
  void dispose() {
    if (_readingLocation) unawaited(_locationService.cancel());
    _cameraAnimation.dispose();
    _sheet.dispose();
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
    });
    if (location != null) {
      _resizeSheet(_collapsedSheetSize);
      _animateCamera(_point(location));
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

  void _resizeSheet(double size) {
    if (!_sheet.isAttached) return;
    final content = _sheetContent;
    if (size == _collapsedSheetSize &&
        content != null &&
        content.hasClients &&
        content.offset != 0) {
      content.jumpTo(0);
    }
    unawaited(
      _sheet.animateTo(
        size,
        duration: _moveDuration,
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  void _animateCamera(LatLng target) {
    final camera = _map.camera;
    final start = camera.center;
    final latitude = Tween<double>(begin: start.latitude, end: target.latitude);
    // Take the shorter route for scans on opposite sides of the date line.
    final longitudeDelta =
        (target.longitude - start.longitude + 540) % 360 - 180;
    final zoom = Tween<double>(begin: camera.zoom, end: 16);
    _cameraFrame = () {
      final t = Curves.easeInOutCubic.transform(_cameraAnimation.value);
      final longitude =
          (start.longitude + longitudeDelta * t + 540) % 360 - 180;
      _map.move(LatLng(latitude.transform(t), longitude), zoom.transform(t));
    };
    _cameraAnimation.forward(from: 0);
  }

  void _focusScan(ScanHistory scan) {
    setState(() => _selectedScanId = scan.id);
    _resizeSheet(_collapsedSheetSize);
    _animateCamera(_point(scan.location!));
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
    _cameraAnimation.stop();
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
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final scans = store.scans
              .where((scan) => scan.location != null)
              .toList();
          final savedFocus = store.collectionScanById(widget.initialScanId);
          if (savedFocus != null &&
              savedFocus.location != null &&
              !scans.any((scan) => scan.id == savedFocus.id)) {
            scans.add(savedFocus);
          }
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
          LatLng? initialFocus;
          for (final scan in visible) {
            final point = _point(scan.location!);
            (points[point] ??= []).add(scan);
            if (scan.id == widget.initialScanId) initialFocus = point;
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              _buildMap(points, initialFocus),
              DraggableScrollableSheet(
                controller: _sheet,
                initialChildSize: _collapsedSheetSize,
                minChildSize: _minSheetSize,
                maxChildSize: _expandedSheetSize,
                snap: true,
                snapSizes: const [_collapsedSheetSize],
                builder: (context, controller) =>
                    _buildSheet(controller, scans, visible, species, filter),
              ),
              SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: _buildHeader(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMap(
    Map<LatLng, List<ScanHistory>> points,
    LatLng? initialFocus,
  ) {
    final current = _currentLocation;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter:
            initialFocus ??
            (points.isEmpty ? const LatLng(12.5, 122.3) : points.keys.first),
        initialZoom: points.isEmpty ? 5 : 16,
        initialCameraFit: initialFocus == null && points.length > 1
            ? _bounds(points.keys.toSet())
            : null,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        backgroundColor: AppColors.mint,
        minZoom: 2,
        maxZoom: 19,
        onPositionChanged: (_, hasGesture) {
          if (hasGesture) _cameraAnimation.stop();
        },
      ),
      children: [
        TileLayer(
          urlTemplate: _tileUrl,
          tileProvider: _tileProvider,
          userAgentPackageName: 'com.example.kahoy_scan',
          panBuffer: 0,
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
                        color: scan.id == _selectedScanId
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
      ],
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        0,
      ),
      child: Row(
        children: [
          if (ModalRoute.of(context)?.impliesAppBarDismissal ?? false) ...[
            Material(
              color: AppColors.cream,
              shape: const CircleBorder(),
              child: const BackButton(color: AppColors.forest),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          const Flexible(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.all(Radius.circular(AppRadii.lg)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Text('Locations', style: AppTextStyles.sectionTitle),
              ),
            ),
          ),
          const Spacer(),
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
        ],
      ),
    );
  }

  Widget _buildSheet(
    ScrollController controller,
    List<ScanHistory> allScans,
    List<ScanHistory> visibleScans,
    Map<String, String> species,
    String filter,
  ) {
    _sheetContent = controller;
    return Material(
      color: AppColors.cream,
      elevation: 8,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                controller: controller,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: ListenableBuilder(
                      listenable: _sheet,
                      builder: (context, _) {
                        final expanded = _sheet.isAttached && _sheet.size > .5;
                        return InkWell(
                          onTap: () => _resizeSheet(
                            expanded ? _collapsedSheetSize : _expandedSheetSize,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.xl,
                              AppSpacing.sm,
                              AppSpacing.xl,
                              AppSpacing.md,
                            ),
                            child: Column(
                              children: [
                                Container(
                                  width: 36,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: AppColors.mutedForestSoft,
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.pill,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${visibleScans.length} saved locations',
                                        style: AppTextStyles.fileName,
                                      ),
                                    ),
                                    Tooltip(
                                      message: expanded
                                          ? 'Collapse saved locations'
                                          : 'Expand saved locations',
                                      child: Icon(
                                        expanded
                                            ? Icons.keyboard_arrow_down_rounded
                                            : Icons.keyboard_arrow_up_rounded,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (species.length > 1)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.xl,
                          0,
                          AppSpacing.xl,
                          AppSpacing.md,
                        ),
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: filter,
                          onChanged: (id) => _selectSpecies(id, allScans),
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
                    ),
                  if (visibleScans.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppSpacing.xl,
                          vertical: AppSpacing.lg,
                        ),
                        child: Text(
                          'No saved GPS locations yet.',
                          style: AppTextStyles.reviewBody,
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        0,
                        AppSpacing.lg,
                        AppSpacing.xxl,
                      ),
                      sliver: SliverList.separated(
                        itemCount: visibleScans.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final scan = visibleScans[index];
                          return _SavedLocationTile(
                            scan: scan,
                            selected: scan.id == _selectedScanId,
                            onTap: () => _focusScan(scan),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(
                right: AppSpacing.sm,
                bottom: AppSpacing.xs,
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: .4,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '© $_tileAttribution',
                      style: AppTextStyles.timestamp,
                    ),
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

class _SavedLocationTile extends StatelessWidget {
  const _SavedLocationTile({
    required this.scan,
    required this.selected,
    required this.onTap,
  });

  final ScanHistory scan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
      color: AppColors.mint,
      child: Center(child: Icon(Icons.place_outlined, color: AppColors.forest)),
    );
    return Card(
      margin: EdgeInsets.zero,
      color: selected ? AppColors.mint : AppColors.white,
      child: ListTile(
        key: ValueKey('saved-location-${scan.id}'),
        selected: selected,
        onTap: onTap,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.md),
          child: SizedBox.square(
            dimension: 48,
            child: scan.imagePath.isEmpty
                ? placeholder
                : Image(
                    image: imageFromPath(scan.imagePath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => placeholder,
                  ),
          ),
        ),
        title: Text(_speciesName(scan), style: AppTextStyles.fileName),
        subtitle: Text(
          '${(scan.confidenceScore * 100).round()}% confidence · ${formatScanTimestamp(scan.timestamp)}\n${_coordinates(scan.location!)}',
          style: AppTextStyles.timestamp,
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: AppColors.forest,
        ),
      ),
    );
  }
}

class _ScanLocationCard extends StatelessWidget {
  const _ScanLocationCard({required this.scan});

  final ScanHistory scan;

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
          ],
        ),
      ),
    );
  }
}
