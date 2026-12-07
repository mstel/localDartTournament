import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../shared/persistence/storage_access.dart';
import '../../tournaments/domain/second_screen_widget_placement.dart';

class SecondScreenLayoutDefaults {
  const SecondScreenLayoutDefaults({
    this.layouts = const {},
    this.defaultLayouts = const {},
  });

  static const schemaVersion = 1;
  final Map<String, List<SecondScreenWidgetPlacement>> layouts;
  final Map<String, String> defaultLayouts;

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'layouts': {
      for (final entry in layouts.entries)
        entry.key: entry.value.map((placement) => placement.toJson()).toList(),
    },
    'defaultLayouts': defaultLayouts,
  };

  factory SecondScreenLayoutDefaults.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != schemaVersion ||
        json['layouts'] is! Map ||
        json['defaultLayouts'] is! Map) {
      throw const FormatException('Ungültige Zweitmonitor-Layouts.');
    }
    final layouts = <String, List<SecondScreenWidgetPlacement>>{};
    for (final entry in (json['layouts'] as Map).entries) {
      if (entry.key is! String ||
          (entry.key as String).trim().isEmpty ||
          entry.value is! List) {
        throw const FormatException('Ungültiges Zweitmonitor-Layout.');
      }
      layouts[entry.key as String] = [
        for (final placement in entry.value as List)
          if (placement is Map)
            SecondScreenWidgetPlacement.fromJson(
              Map<String, dynamic>.from(placement),
            )
          else
            throw const FormatException('Ungültige Layout-Anordnung.'),
      ];
    }
    final defaults = <String, String>{};
    for (final entry in (json['defaultLayouts'] as Map).entries) {
      if (entry.key is! String ||
          ![
            'groups',
            'swiss',
            'knockout',
            'kratzer',
            'league',
          ].contains(entry.key) ||
          entry.value is! String ||
          !layouts.containsKey(entry.value)) {
        throw const FormatException('Ungültige Standardlayout-Zuordnung.');
      }
      defaults[entry.key as String] = entry.value as String;
    }
    return SecondScreenLayoutDefaults(
      layouts: layouts,
      defaultLayouts: defaults,
    );
  }
}

class SecondScreenLayoutDefaultsStorage {
  const SecondScreenLayoutDefaultsStorage();

  static const _key = 'second_screen_layout_defaults';

  Future<SecondScreenLayoutDefaults> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    if (raw == null) return const SecondScreenLayoutDefaults();
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Ungültige Zweitmonitor-Layouts.');
    }
    return SecondScreenLayoutDefaults.fromJson(decoded);
  }

  Future<void> save(SecondScreenLayoutDefaults defaults) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_key, jsonEncode(defaults.toJson()));
    StorageAccess.markLocalDataChanged();
  }
}
