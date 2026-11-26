import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../mock/mock_data.dart';
import '../models/capture_location.dart';
import '../models/scan_history.dart';
import '../models/species.dart';

/// Iisang pinagkukunan ng Species at ScanHistory sa buong app.
/// Naka-save sa SQLite sa device (offline, permanente).
/// Ang mga pangalan ng table at column ay ayon sa Tables 15 at 16 ng paper.
class KahoyStore extends ChangeNotifier {
  KahoyStore._();
  static final KahoyStore instance = KahoyStore._();

  static const String _dbName = 'kahoy_scan.db';
  static const int _dbVersion = 4;

  /// Bundled catalog: ang 5 species na na-train. Walang sample scan.
  static const Set<String> _bundledIds = {
    'narra',
    'mahogany',
    'acacia',
    'gmelina',
    'binunga',
  };

  Database? _db;
  List<Species> _species = [];
  List<ScanHistory> _scans = [];
  Map<String, ScanHistory> _collection = {};
  Future<void>? _scanWrites;

  bool get isInitialized => _db != null;

  /// Tawagin nang isang beses sa main() bago ang runApp().
  Future<void> init() async {
    if (_db != null) return;
    final path = p.join(await getDatabasesPath(), _dbName);
    _db = await openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    await _reload();
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE Species ADD COLUMN Gallery TEXT');
      for (final s in MockData.species.where(
        (s) => _bundledIds.contains(s.id),
      )) {
        await db.update(
          'Species',
          {'ImagePath': s.imagePath, 'Gallery': jsonEncode(s.gallery)},
          where: 'SpeciesID = ?',
          whereArgs: [s.id],
        );
      }
    }
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE ScanHistory ADD COLUMN Latitude REAL');
      await db.execute('ALTER TABLE ScanHistory ADD COLUMN Longitude REAL');
      await db.execute(
        'ALTER TABLE ScanHistory ADD COLUMN LocationAccuracy REAL',
      );
    }
    if (oldVersion < 4) await _createCollection(db);
  }

  // A saved scan owns a snapshot independently of its history row.
  Future<void> _createCollection(Database db) => db.execute('''
    CREATE TABLE ScanCollection (
      ScanID TEXT PRIMARY KEY,
      SpeciesID TEXT,
      ImagePath TEXT NOT NULL,
      ConfidenceScore REAL NOT NULL,
      Timestamp TEXT NOT NULL,
      Latitude REAL,
      Longitude REAL,
      LocationAccuracy REAL
    )
  ''');

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE Species (
        SpeciesID TEXT PRIMARY KEY,
        CommonName TEXT NOT NULL,
        ScientificName TEXT NOT NULL,
        Description TEXT,
        Habitat TEXT,
        Uses TEXT,
        ImagePath TEXT,
        Gallery TEXT,
        Highlight TEXT,
        Status TEXT NOT NULL DEFAULT 'Active',
        InModel INTEGER NOT NULL DEFAULT 0,
        UpdatedAt TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE ScanHistory (
        ScanID TEXT PRIMARY KEY,
        SpeciesID TEXT,
        ImagePath TEXT NOT NULL,
        ConfidenceScore REAL NOT NULL,
        Timestamp TEXT NOT NULL,
        Latitude REAL,
        Longitude REAL,
        LocationAccuracy REAL,
        FOREIGN KEY (SpeciesID) REFERENCES Species (SpeciesID)
      )
    ''');

    await _createCollection(db);

    final batch = db.batch();
    for (final s in MockData.species.where((s) => _bundledIds.contains(s.id))) {
      batch.insert('Species', _speciesToRow(s));
    }
    await batch.commit(noResult: true);
  }

  Future<void> _reload() async {
    final db = _db!;
    final speciesRows = await db.query(
      'Species',
      orderBy: 'CommonName COLLATE NOCASE',
    );
    final scanRows = await db.query('ScanHistory');
    final savedRows = await db.query('ScanCollection');
    _species = speciesRows.map(_speciesFromRow).toList();
    _scans = scanRows.map(_scanFromRow).toList();
    _collection = {
      for (final scan in savedRows.map(_scanFromRow)) scan.id: scan,
    };
    notifyListeners();
  }

  // ---------------------------------------------------------------- Species

  /// Lumalabas sa Catalog ang lahat ng Active na species, kahit wala pang model.
  List<Species> get activeSpecies =>
      _species.where((s) => s.isActive).toList(growable: false);

  Species? speciesById(String? id) {
    if (id == null) return null;
    for (final s in _species) {
      if (s.id == id) return s;
    }
    return null;
  }

  Species? speciesByCommonName(String name) {
    final q = name.trim().toLowerCase().replaceAll('_', ' ');
    for (final s in _species) {
      if (s.commonName.trim().toLowerCase() == q) return s;
    }
    return null;
  }

  /// Para sa Catalog Update Manager sa hinaharap.
  Future<void> upsertSpecies(Species species) async {
    await _db?.insert(
      'Species',
      _speciesToRow(species),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _reload();
  }

  // ------------------------------------------------------------------ Scans

  /// Pinakabago sa itaas.
  List<ScanHistory> get scans {
    final list = List<ScanHistory>.of(_scans);
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  Future<T> _writeScan<T>(Future<T> Function() write) {
    final previous = _scanWrites;
    final pending = previous == null
        ? Future<T>.microtask(write)
        : previous.then((_) => write());
    late final Future<void> tail;
    void release() {
      if (identical(_scanWrites, tail)) _scanWrites = null;
    }

    tail = pending.then<void>(
      (_) => release(),
      onError: (Object _, StackTrace _) => release(),
    );
    _scanWrites = tail;
    return pending;
  }

  Future<void> addScan(ScanHistory scan) => _writeScan(() async {
    _scans.removeWhere((existing) => existing.id == scan.id);
    _scans.add(scan);
    notifyListeners();
    try {
      await _db?.insert(
        'ScanHistory',
        _scanToRow(scan),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('[Kahoy] hindi na-save ang scan: $e');
    }
  });

  Future<void> clearHistory() => _writeScan(() async {
    final photos = _scans.map((scan) => scan.imagePath).toSet();
    await _db?.delete('ScanHistory');
    _scans = [];
    notifyListeners();
    await _deleteUnreferencedPhotos(photos);
  });

  List<ScanHistory> get collectionScans => List.of(_collection.values);

  ScanHistory? collectionScanById(String? scanId) => _collection[scanId];

  bool isInCollection(String scanId) => _collection.containsKey(scanId);

  Future<bool> setCollectionSaved(String scanId, {required bool saved}) =>
      _writeScan(() async {
        final existing = _collection[scanId];
        if (saved == (existing != null)) return false;
        if (saved) {
          final scan = _scans.where((scan) => scan.id == scanId).firstOrNull;
          if (scan == null) throw StateError('Scan is no longer available.');
          await _db?.insert(
            'ScanCollection',
            _scanToRow(scan),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          _collection[scanId] = scan;
          notifyListeners();
        } else if (existing != null) {
          await _db?.delete(
            'ScanCollection',
            where: 'ScanID = ?',
            whereArgs: [scanId],
          );
          _collection.remove(scanId);
          notifyListeners();
          await _deleteUnreferencedPhotos({existing.imagePath});
        }
        return true;
      });

  Future<void> _deleteUnreferencedPhotos(Set<String> candidates) async {
    final retained = {
      for (final scan in _scans) p.normalize(scan.imagePath),
      for (final scan in _collection.values) p.normalize(scan.imagePath),
    };
    final unused = candidates.where(
      (path) => p.isAbsolute(path) && !retained.contains(p.normalize(path)),
    );
    if (unused.isEmpty) return;

    try {
      final appDir = await getApplicationDocumentsDirectory();
      final scansDir = p.normalize(p.join(appDir.path, 'scans'));
      for (final path in unused) {
        if (p.dirname(p.normalize(path)) != scansDir) continue;
        final file = File(path);
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException catch (error) {
          debugPrint('[Kahoy] hindi na-delete ang saved photo: $error');
        }
      }
    } catch (e) {
      debugPrint('[Kahoy] hindi na-delete ang saved files: $e');
    }
  }

  // ---------------------------------------------------------------- Mapping

  Map<String, Object?> _speciesToRow(Species s) => {
    'SpeciesID': s.id,
    'CommonName': s.commonName,
    'ScientificName': s.scientificName,
    'Description': s.description,
    'Habitat': s.habitat,
    'Uses': s.uses,
    'ImagePath': s.imagePath,
    'Gallery': jsonEncode(s.gallery),
    'Highlight': s.highlight,
    'Status': s.status,
    'InModel': s.inModel ? 1 : 0,
    'UpdatedAt': s.updatedAt.toIso8601String(),
  };

  Species _speciesFromRow(Map<String, Object?> r) => Species(
    id: r['SpeciesID'] as String,
    commonName: r['CommonName'] as String,
    scientificName: r['ScientificName'] as String,
    description: (r['Description'] as String?) ?? '',
    habitat: (r['Habitat'] as String?) ?? '',
    uses: (r['Uses'] as String?) ?? '',
    imagePath: (r['ImagePath'] as String?) ?? '',
    gallery: _galleryFromRow(r['Gallery'] as String?),
    highlight: r['Highlight'] as String?,
    status: (r['Status'] as String?) ?? 'Active',
    inModel: (r['InModel'] as int? ?? 0) == 1,
    updatedAt: DateTime.parse(r['UpdatedAt'] as String),
  );

  List<String> _galleryFromRow(String? value) {
    if (value == null || value.isEmpty) return const [];
    return (jsonDecode(value) as List<dynamic>).cast<String>();
  }

  Map<String, Object?> _scanToRow(ScanHistory scan) => {
    'ScanID': scan.id,
    'SpeciesID': scan.speciesId,
    'ImagePath': scan.imagePath,
    'ConfidenceScore': scan.confidenceScore,
    'Timestamp': scan.timestamp.toIso8601String(),
    'Latitude': scan.location?.latitude,
    'Longitude': scan.location?.longitude,
    'LocationAccuracy': scan.location?.accuracyMeters,
  };

  ScanHistory _scanFromRow(Map<String, Object?> r) => ScanHistory(
    id: r['ScanID'] as String,
    speciesId: r['SpeciesID'] as String?,
    imagePath: r['ImagePath'] as String,
    confidenceScore: (r['ConfidenceScore'] as num).toDouble(),
    timestamp: DateTime.parse(r['Timestamp'] as String),
    location: CaptureLocation.fromValues(
      r['Latitude'],
      r['Longitude'],
      r['LocationAccuracy'],
    ),
  );
}
