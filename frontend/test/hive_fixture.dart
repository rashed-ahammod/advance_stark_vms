import 'dart:io';

import 'package:hive_ce/hive.dart';

/// A real Hive box in a throwaway directory.
///
/// Real rather than faked: the stores depend on how a box actually behaves -
/// what `get` returns for a key that was never written, that `putAll` and
/// `delete` are futures - and a hand-written stand-in would be asserting my
/// idea of Hive rather than Hive.
class HiveFixture {
  HiveFixture._(this._directory);

  final Directory _directory;
  final List<Box<dynamic>> _boxes = <Box<dynamic>>[];

  static Future<HiveFixture> create() async {
    final directory = await Directory.systemTemp.createTemp('stark_vms_test');
    Hive.init(directory.path);
    return HiveFixture._(directory);
  }

  Future<Box<dynamic>> open(String name) async {
    final box = await Hive.openBox<dynamic>(name);
    _boxes.add(box);
    return box;
  }

  /// Closes and reopens a box, which is how "the app was restarted" is tested:
  /// the store must come back from disk, not from memory it never lost.
  Future<Box<dynamic>> reopen(String name) async {
    await Hive.box<dynamic>(name).close();
    return open(name);
  }

  Future<void> dispose() async {
    for (final box in _boxes) {
      if (box.isOpen) {
        await box.close();
      }
    }
    await Hive.close();
    if (_directory.existsSync()) {
      await _directory.delete(recursive: true);
    }
  }
}
