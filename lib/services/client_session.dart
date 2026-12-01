// Session store (holds the API data and does the lookup)
import 'dart:async' show unawaited;
import 'package:flexyear/models/client_person.dart';
import 'package:flexyear/models/department.dart';
import 'package:flexyear/services/app_prefs.dart';

class ClientSession {
  ClientSession._();

  static Map<String, dynamic> clientDetail = {};
  static List<ClientPerson> _people = [];

  /// Raw person JSON by PIN code, for fields ClientPerson doesn't hold
  /// (e.g. "departments").
  static Map<String, Map<String, dynamic>> _rawByCode = {};

  /// True once /client/access data has been loaded in this run.
  static bool get isLoaded => clientDetail.isNotEmpty;

  /// Pass the `data` map from the /client/access response.
  static void load(Map data) {
    clientDetail = Map<String, dynamic>.from(data['clientDetail'] ?? {});

    // Persist client settings (photoMandatoryStatus, min_lunch_time)
    // so they're available on the next app start as well.
    unawaited(AppPrefs.saveClientSettings(clientDetail));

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

  /// Clears the in-memory session (use on "Reset Client",
  /// together with AppPrefs.clearClient()).
  static void clear() {
    clientDetail = {};
    _people = [];
    _rawByCode = {};
  }
}