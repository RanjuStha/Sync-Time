import 'package:shared_preferences/shared_preferences.dart';

/// All preference keys in one place (avoids typos).
class PrefKeys {
  PrefKeys._();

  // ---------- Organization ----------
  static const String companyName = 'company_name';
  static const String companyAddress = 'company_address';
  static const String companyTimezone = 'company_timezone';
  static const String companyImage = 'company_image';
  static const String companyId = 'company_id';

  // ---------- Client ----------
  static const String clientToken = 'client_token';
  static const String clientCode = 'client_code';
  static const String photoMandatoryStatus = 'photo_mandatory_status';
  static const String minLunchTime = 'min_lunch_time';

  /// Latest /client/access `data` (employees, users, devices) as JSON.
  static const String clientAccessData = 'client_access_data';

  // ---------- Device ----------
  static const String clientDeviceId = 'client_device_id';
  static const String generatedDeviceId = 'generated_device_id';
}

/// Global preferences helper: AppPrefs.save(...), AppPrefs.get(...)
class AppPrefs {
  AppPrefs._();

  static late SharedPreferences _prefs;

  /// Call once in main() before runApp.
  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // ---------------- Generic save / get ----------------

  /// Saves String, int, double, bool or List<String>.
  /// Passing null removes the key.
  static Future<bool> save(String key, Object? value) async {
    if (value == null) return _prefs.remove(key);
    if (value is String) return _prefs.setString(key, value);
    if (value is int) return _prefs.setInt(key, value);
    if (value is double) return _prefs.setDouble(key, value);
    if (value is bool) return _prefs.setBool(key, value);
    if (value is List<String>) return _prefs.setStringList(key, value);
    throw ArgumentError('Unsupported type: ${value.runtimeType}');
  }

  /// Returns the saved value, or null if missing / a different type.
  /// Example: AppPrefs.get<String>('key')
  static T? get<T>(String key) {
    final value = _prefs.get(key);
    return value is T ? value : null;
  }

  static String getString(String key, {String defaultValue = ''}) =>
      _prefs.getString(key) ?? defaultValue;

  static bool getBool(String key, {bool defaultValue = false}) =>
      _prefs.getBool(key) ?? defaultValue;

  static int getInt(String key, {int defaultValue = 0}) =>
      _prefs.getInt(key) ?? defaultValue;

  static bool has(String key) => _prefs.containsKey(key);

  static Future<bool> remove(String key) => _prefs.remove(key);

  /// Removes everything.
  static Future<bool> clear() => _prefs.clear();

  // ============================================================
  // ORGANIZATION
  // ============================================================
  static String get companyName => getString(PrefKeys.companyName);
  static String get companyAddress => getString(PrefKeys.companyAddress);
  static String get companyTimezone => getString(PrefKeys.companyTimezone);
  static String get companyImage => getString(PrefKeys.companyImage);
  static int get companyId => getInt(PrefKeys.companyId);

  /// True when a company was saved (id is stored as a positive int).
  static bool get hasCompany => companyId > 0;

  /// Saves the fields from the "organizationDetail" object of the API.
  static Future<void> saveOrganization(Map detail) async {
    await save(PrefKeys.companyName, detail['name']?.toString());
    await save(PrefKeys.companyAddress, detail['address']?.toString());
    await save(PrefKeys.companyTimezone, detail['timezone']?.toString());
    await save(PrefKeys.companyImage, detail['image']?.toString());

    // Store the id as an int (the API may send it as a number or a string).
    // If it's missing or not numeric, the key is removed.
    await save(
      PrefKeys.companyId,
      int.tryParse(detail['id']?.toString() ?? ''),
    );
  }

  /// Removes only the saved organization.
  static Future<void> clearOrganization() async {
    await remove(PrefKeys.companyName);
    await remove(PrefKeys.companyAddress);
    await remove(PrefKeys.companyTimezone);
    await remove(PrefKeys.companyImage);
    await remove(PrefKeys.companyId);
  }

  // ============================================================
  // CLIENT TOKEN
  // ============================================================
  static String? get clientToken => get<String>(PrefKeys.clientToken);

  static Future<bool> setClientToken(String token) =>
      save(PrefKeys.clientToken, token);

  static Future<bool> clearClientToken() => remove(PrefKeys.clientToken);

  // ============================================================
  // CLIENT CODE (entered on ClientCodeView, checked on Reset Client)
  // ============================================================
  static String? get clientCode => get<String>(PrefKeys.clientCode);

  /// True when a non-empty client code is saved.
  static bool get hasClientCode => (clientCode ?? '').trim().isNotEmpty;

  static Future<bool> setClientCode(String code) =>
      save(PrefKeys.clientCode, code.trim());

  static Future<bool> clearClientCode() => remove(PrefKeys.clientCode);

  // ============================================================
  // CLIENT SETTINGS (from /client/access -> data.clientDetail)
  // ============================================================

  /// Raw value from the API: "Yes" / "No"
  static String get photoMandatoryStatus =>
      getString(PrefKeys.photoMandatoryStatus, defaultValue: 'No');

  /// true when the API says "Yes"
  static bool get isPhotoMandatory =>
      photoMandatoryStatus.trim().toLowerCase() == 'yes';

  /// Raw value from the API, e.g. "30 Minutes"
  static String get minLunchTime => getString(PrefKeys.minLunchTime);

  /// Just the number, e.g. 30 (0 if missing)
  static int get minLunchMinutes =>
      int.tryParse(RegExp(r'\d+').firstMatch(minLunchTime)?.group(0) ?? '') ??
          0;

  /// Saves the settings from the "clientDetail" object of the API.
  static Future<void> saveClientSettings(Map detail) async {
    await save(
      PrefKeys.photoMandatoryStatus,
      detail['photoMandatoryStatus']?.toString(),
    );
    await save(
      PrefKeys.minLunchTime,
      detail['min_lunch_time']?.toString(),
    );
  }

  static Future<void> clearClientSettings() async {
    await remove(PrefKeys.photoMandatoryStatus);
    await remove(PrefKeys.minLunchTime);
  }

  // ============================================================
  // DEVICE (client/device/create)
  // ============================================================

  /// This device's id for the current client (0 when not registered).
  /// Sent as `client_device_id` with attendance.
  static int get clientDeviceId => getInt(PrefKeys.clientDeviceId);

  static Future<bool> setClientDeviceId(int id) =>
      save(PrefKeys.clientDeviceId, id);

  /// Fallback device id for platforms without a hardware id (e.g. web).
  /// Kept on client reset so the device stays the same device.
  static String? get generatedDeviceId => get<String>(PrefKeys.generatedDeviceId);

  static Future<bool> setGeneratedDeviceId(String id) =>
      save(PrefKeys.generatedDeviceId, id);

  // ============================================================
  // RESET CLIENT
  // ============================================================

  /// Removes everything tied to the current client
  /// (code, token, settings, device id). Keeps the organization.
  static Future<void> clearClient() async {
    await clearClientCode();
    await clearClientToken();
    await clearClientSettings();
    await remove(PrefKeys.clientDeviceId);
    await remove(PrefKeys.clientAccessData);
  }
}