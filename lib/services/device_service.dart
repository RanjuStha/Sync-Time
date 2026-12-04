import 'dart:io' show Platform;
import 'dart:math';
import 'package:android_id/android_id.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flexyear/services/api.dart';
import 'package:flexyear/services/api_urls.dart';
import 'package:flexyear/services/app_prefs.dart';
import 'package:flexyear/services/client_session.dart';

/// Registers this device with the client (client/device/create) and
/// provides the device name / id used across the app.
///
/// device_id format:
///   "<device hardware id>_<company name up to the first space>"
///   e.g. "6141e6977b2d709f_Corporate" for "Corporate Advocate LTD"
class DeviceService {
  DeviceService._();

  static final DeviceInfoPlugin _info = DeviceInfoPlugin();

  // ============================================================
  // DEVICE NAME, e.g. "INCAR C5", "SAMSUNG SM-T225"
  // ============================================================
  static Future<String> deviceName() async {
    try {
      if (kIsWeb) {
        final w = await _info.webBrowserInfo;
        return '${w.browserName.name} on ${w.platform ?? 'Web'}';
      }
      if (Platform.isAndroid) {
        final a = await _info.androidInfo;
        return '${a.manufacturer.toUpperCase()} ${a.model}';
      }
      if (Platform.isIOS) {
        final i = await _info.iosInfo;
        return i.name;
      }
      if (Platform.isMacOS) {
        final m = await _info.macOsInfo;
        return m.computerName;
      }
      if (Platform.isWindows) {
        final w = await _info.windowsInfo;
        return w.computerName;
      }
    } catch (e) {
      debugPrint('device name error: $e');
    }
    return 'Unknown';
  }

  // ============================================================
  // DEVICE ID
  // ============================================================

  /// Hardware id of this device:
  /// - Android: ANDROID_ID (16 hex chars, same as the old app used)
  /// - iOS: identifierForVendor
  /// - macOS: system GUID
  /// - Windows: device id
  /// - Web / anything missing: a random id generated once and saved
  static Future<String> _hardwareId() async {
    String? id;
    try {
      if (!kIsWeb) {
        if (Platform.isAndroid) {
          id = await const AndroidId().getId();
        } else if (Platform.isIOS) {
          id = (await _info.iosInfo).identifierForVendor;
        } else if (Platform.isMacOS) {
          id = (await _info.macOsInfo).systemGUID;
        } else if (Platform.isWindows) {
          id = (await _info.windowsInfo).deviceId;
        }
      }
    } catch (e) {
      debugPrint('device id error: $e');
    }

    // Keep only letters/digits, lowercase (removes "-", "{", "}")
    final clean = (id ?? '').replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toLowerCase();
    if (clean.isNotEmpty) return clean;

    return _generatedId();
  }

  /// A random 16-hex id, created once and kept in prefs.
  static Future<String> _generatedId() async {
    final saved = AppPrefs.generatedDeviceId;
    if (saved != null && saved.isNotEmpty) return saved;

    final rnd = Random.secure();
    final id = List.generate(8, (_) => rnd.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    await AppPrefs.setGeneratedDeviceId(id);
    return id;
  }

  /// Company name up to the first space:
  ///   "Corporate Advocate LTD" -> "Corporate"
  ///   "Corporate"              -> "Corporate"
  static String _companySuffix() {
    final name = AppPrefs.companyName.trim();
    final space = name.indexOf(' ');
    return space == -1 ? name : name.substring(0, space);
  }

  /// "6141e6977b2d709f_Corporate"
  static Future<String> deviceId() async {
    final hw = await _hardwareId();
    final suffix = _companySuffix();
    return suffix.isEmpty ? hw : '${hw}_$suffix';
  }

  // ============================================================
  // REGISTER: client/device/create
  // ============================================================

  /// Call after the client code is verified (ClientSession is loaded).
  /// - An entry in clientDeviceDetail has the same device_id AND device_name:
  ///   nothing is called, its id is reused.
  /// - clientDeviceDetail is empty/null, or nothing matches:
  ///   POST client/device/create.
  /// Saves the device's id as AppPrefs.clientDeviceId (sent with attendance).
  /// Returns null on success, or an error message.
  static Future<String?> register() async {
    try {
      final clientId = int.tryParse('${ClientSession.clientDetail['id'] ?? ''}');
      if (clientId == null) return 'Client not loaded.';

      final id = await deviceId();
      final name = await deviceName();

      // Already registered? Only when BOTH device_id and device_name match
      // an entry in clientDeviceDetail. Then nothing is called.
      // Empty / null list, or no match -> register below.
      for (final d in ClientSession.clientDevices) {
        final sameId = '${d['device_id'] ?? ''}'.trim() == id;
        final sameName = '${d['device_name'] ?? ''}'.trim() == name.trim();
        if (sameId && sameName) {
          final existingId = int.tryParse('${d['id'] ?? ''}');
          if (existingId != null) await AppPrefs.setClientDeviceId(existingId);
          return null;
        }
      }

      final res = await Api.post(
        ApiUrls.clientDeviceCreate,
        body: {
          'device_name': name,
          'device_id': id,
          'client_id': clientId,
        },
      );
      debugPrint('client/device/create response: ${res.map}');

      if (!res.success) return res.message;

      // The created device's id, wherever the API puts it
      final newId = _findDeviceId(res.map['data'], id);
      if (newId != null) await AppPrefs.setClientDeviceId(newId);
      return null;
    } catch (e) {
      debugPrint('client/device/create error: $e');
      return 'Could not register this device.';
    }
  }

  /// Finds the created device's "id" in the create response:
  /// the object holding our device_id, or else the first object
  /// that has both "id" and "device_id".
  static int? _findDeviceId(dynamic source, String deviceId) {
    final candidates = <Map>[];

    void collect(dynamic node) {
      if (node is Map) {
        if (node.containsKey('device_id') && node['id'] != null) {
          candidates.add(node);
        }
        node.values.forEach(collect);
      } else if (node is List) {
        node.forEach(collect);
      }
    }

    collect(source);
    if (candidates.isEmpty) return null;

    final match = candidates.firstWhere(
          (m) => '${m['device_id']}' == deviceId,
      orElse: () => candidates.first,
    );
    return int.tryParse('${match['id']}');
  }
}