// Session store (holds the API data and does the lookup)
import 'dart:async' show unawaited;
import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flexyear/models/client_person.dart';
import 'package:flexyear/models/department.dart';
import 'package:flexyear/services/app_prefs.dart';

class ClientSession {
  ClientSession._();

  static Map<String, dynamic> clientDetail = {};

  /// "clientDeviceDetail": devices already registered for this client.
  static List<Map<String, dynamic>> clientDevices = [];
  static List<ClientPerson> _people = [];

  /// Raw person JSON by PIN code, for fields ClientPerson doesn't hold
  /// (e.g. "departments").
  static Map<String, Map<String, dynamic>> _rawByCode = {};

  /// True once /client/access data has been loaded (fetched or restored).
  static bool get isLoaded => clientDetail.isNotEmpty;

  /// True when there is at least one person with a PIN code.
  static bool get hasPeople => _people.isNotEmpty;

  /// Pass the `data` map from the /client/access response.
  /// The data is also saved to prefs, replacing the previous copy, so new or
  /// removed employees are kept after an app restart.
  static void load(Map data, {bool persist = true}) {
    if (persist) {
      try {
        unawaited(AppPrefs.save(PrefKeys.clientAccessData, jsonEncode(data)));
      } catch (e) {
        debugPrint('client data save error: $e');
      }
    }

    clientDetail = Map<String, dynamic>.from(data['clientDetail'] ?? {});

    // Persist client settings (photoMandatoryStatus, min_lunch_time)
    // so they're available on the next app start as well.
    unawaited(AppPrefs.saveClientSettings(clientDetail));

    clientDevices = ((data['clientDeviceDetail'] as List?) ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final users = (data['clientUsersDetail'] as List?) ?? [];
    final employees = (data['clientEmployeesDetail'] as List?) ?? [];

    final raw = [...users, ...employees]
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    _people = raw
        .map(ClientPerson.fromJson)
        .where((p) => p.code.isNotEmpty) // many users have code: null
        .toList();

    _rawByCode = {
      for (final e in raw)
        if ('${e['code'] ?? ''}'.trim().isNotEmpty && '${e['code']}' != 'null')
          '${e['code']}'.trim(): e,
    };
  }

  /// Loads the last saved /client/access data from prefs (call at startup).
  /// Returns true when there was saved data.
  static bool restore() {
    final raw = AppPrefs.getString(PrefKeys.clientAccessData);
    if (raw.isEmpty) return false;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return false;
      load(data, persist: false); // already saved
      return true;
    } catch (e) {
      debugPrint('client data restore error: $e');
      return false;
    }
  }

  static ClientPerson? findByCode(String code) {
    final c = code.trim();
    if (c.isEmpty) return null;
    for (final p in _people) {
      if (p.code == c) return p;
    }
    return null;
  }

  /// The person's departments; empty when they have none ("departments": []).
  static List<Department> departmentsFor(String code) =>
      Department.listFrom(_rawByCode[code.trim()]?['departments']);

  /// Clears the session in memory and the saved copy
  /// (use on "Reset Client", together with AppPrefs.clearClient()).
  static void clear() {
    unawaited(AppPrefs.remove(PrefKeys.clientAccessData));
    clientDetail = {};
    clientDevices = [];
    _people = [];
    _rawByCode = {};
  }
}