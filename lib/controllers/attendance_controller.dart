import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:camera/camera.dart' show XFile;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flexyear/utils/app_strings.dart';
import 'package:flexyear/utils/app_time.dart';
import 'package:flexyear/services/api.dart';
import 'package:flexyear/services/api_urls.dart';
import 'package:flexyear/services/app_prefs.dart';
import 'package:flexyear/services/client_session.dart';
import 'package:flexyear/models/client_person.dart';
import 'package:flexyear/models/department.dart';
import 'package:flexyear/models/timeclock_exception.dart';

enum AttendanceAction { checkIn, startLunch, endLunch, checkOut }

enum AttendanceStatus { notCheckedIn, checkedIn, onLunch, lunchDone, checkedOut }

class AttendanceController extends ChangeNotifier {
  AttendanceController({
    required this.userName,
    required this.userId,
    required this.position,
    required this.code, // the PIN / employee code, sent as `token`
    required this.id,
    this.userImageUrl,
    this.onActionDone,
    this.onTimeclockPending,
    this.departments = const [],
  }) {
    _restoreDepartment();

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      now.value = AppTime.now();
    });

    // Fetch the current status as soon as the screen opens
    getStatus();
  }

  final String userName;
  final String userId;
  final String position;
  final String code;
  final String? userImageUrl;
  final int id;

  /// This person's departments from /client/access ("departments").
  /// Empty when they have none; the dropdown is hidden then.
  final List<Department> departments;

  final void Function(AttendanceAction action)? onActionDone;

  /// Called once when the status says timeclockFlag is true.
  /// The view uses it to load the changes and open the confirmation sheet.
  final VoidCallback? onTimeclockPending;

  // ---------------- Texts ----------------
  String get closeText => AppStrings.tr('close_page');

  String get subtitle => '#$userId  •  $position';

  String labelFor(AttendanceAction a) {
    switch (a) {
      case AttendanceAction.checkIn:
        return AppStrings.tr('check_in');
      case AttendanceAction.startLunch:
        return AppStrings.tr('start_lunch');
      case AttendanceAction.endLunch:
        return AppStrings.tr('end_lunch');
      case AttendanceAction.checkOut:
        return AppStrings.tr('check_out');
    }
  }

  // ---------------- State ----------------
  final ValueNotifier<DateTime> now = ValueNotifier(AppTime.now());
  Timer? _timer;
  bool _disposed = false;

  AttendanceAction? loadingAction;
  bool get isLoading => loadingAction != null;

  bool isStatusLoading = false;

  /// True while the timeclock changes are being fetched.
  bool isTimeclockLoading = false;

  /// Any response still on its way (status or timeclock changes).
  bool get isBusy => isStatusLoading || isTimeclockLoading;

  /// Buttons are usable only once every response is in and the
  /// latest status loaded without an error.
  bool get isReady => statusData != null && statusError == null && !isBusy;
  String? statusError;
  String? actionError;
  Map<String, dynamic>? statusData;
  AttendanceStatus status = AttendanceStatus.notCheckedIn;

  /// True when the client requires a photo for every action
  /// (photoMandatoryStatus == "Yes"). The view opens the camera only then.
  bool get needsPhoto => AppPrefs.isPhotoMandatory;

  /// Whether a button should be enabled for the current status.
  bool canDo(AttendanceAction a) {
    if (isLoading || !isReady) return false;
    switch (a) {
      case AttendanceAction.checkIn:
        return status == AttendanceStatus.notCheckedIn;
      case AttendanceAction.startLunch:
        return status == AttendanceStatus.checkedIn;
      case AttendanceAction.endLunch:
        return status == AttendanceStatus.onLunch;
      case AttendanceAction.checkOut:
        return status == AttendanceStatus.checkedIn ||
            status == AttendanceStatus.lunchDone;
    }
  }

  // ---------------- Helpers ----------------
  /// Maps the button to the `mode` the API expects.
  String _modeFor(AttendanceAction a) {
    switch (a) {
      case AttendanceAction.checkIn:
        return 'checkin';
      case AttendanceAction.startLunch:
        return 'lunchin';
      case AttendanceAction.endLunch:
        return 'lunchout';
      case AttendanceAction.checkOut:
        return 'checkout';
    }
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  String _formatDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

  /// "2026-11-18 03:53:52"
  String _formatDateTime(DateTime d) =>
      '${_formatDate(d)} ${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

  Future<String> _deviceName() async {
    try {
      final info = DeviceInfoPlugin();
      if (kIsWeb) {
        final w = await info.webBrowserInfo;
        return '${w.browserName.name} on ${w.platform ?? 'Web'}'; // e.g. "safari on MacIntel"
      }
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        return '${a.manufacturer} ${a.model}'; // e.g. "samsung SM-S948U1"
      }
      if (Platform.isIOS) {
        final i = await info.iosInfo;
        return i.name; // e.g. "Ranju's iPad"
      }
      if (Platform.isMacOS) {
        final m = await info.macOsInfo;
        return m.computerName;
      }
      if (Platform.isWindows) {
        final w = await info.windowsInfo;
        return w.computerName;
      }
    } catch (_) {}
    return 'Unknown';
  }

  /// Reads the captured image and returns it as a base64 data URL.
  /// Works everywhere: a file path on mobile/macOS/Windows, a blob: URL on web.
  Future<String> _imageToBase64(String path) async {
    final bytes = await XFile(path).readAsBytes();
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  }

  // ---------------- Action times (from the status API) ----------------
  // Status response:
  //   attendanceDetail:     { checkin: 0/1, lunchin: 0/1, lunchout: 0/1, checkout: 0/1 }
  //   attendanceDetailData: { checkin: <time|null>, lunchin: ..., lunchout: ..., checkout: ... }
  //   attendanceDate:       "2026-11-27"

  /// The attendance date the server is reporting on (falls back to today).
  DateTime get _attendanceDate {
    final parsed = DateTime.tryParse('${statusData?['attendanceDate'] ?? ''}');
    final d = parsed ?? AppTime.now();
    return DateTime(d.year, d.month, d.day);
  }

  /// Parses a time value from attendanceDetailData.
  /// Accepts "2026-11-27 09:02:15", ISO strings, or just "09:02:15"
  /// (combined with attendanceDate).
  DateTime? _serverTime(String key) {
    final data = statusData?['attendanceDetailData'];
    if (data is! Map) return null;

    final raw = data[key]?.toString().trim() ?? '';
    if (raw.isEmpty || raw == 'null') return null;

    final full = DateTime.tryParse(raw);
    if (full != null) return full;

    // Time only, e.g. "09:02" or "09:02:15"
    final m = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(raw);
    if (m == null) return null;
    final day = _attendanceDate;
    return DateTime(
      day.year,
      day.month,
      day.day,
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.tryParse(m.group(3) ?? '') ?? 0,
    );
  }

  /// When [a] was done today, or null if it hasn't been done.
  DateTime? timeFor(AttendanceAction a) => _serverTime(_modeFor(a));

  /// Display text for when [a] was done, e.g. "9:02 AM".
  /// Adds the date ("Nov 26, 9:02 PM") when it wasn't on the attendance date.
  String? timeLabelFor(AttendanceAction a) {
    final t = timeFor(a);
    if (t == null) return null;

    final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final time = '$hour12:${_two(t.minute)} ${t.hour < 12 ? 'AM' : 'PM'}';

    final day = _attendanceDate;
    final sameDay =
        t.year == day.year && t.month == day.month && t.day == day.day;
    if (sameDay) return time;

    return '${AppStrings.shortDate(t)}, $time';
  }

  // ---------------- Department ----------------
  bool get hasDepartments => departments.isNotEmpty;

  Department? _selectedDepartment;
  Department? get selectedDepartment => _selectedDepartment;

  /// Saved per employee, so it's preselected next time.
  String get _departmentKey => 'department_$id';

  /// Picks the saved department if it's still in the list.
  /// With only one department, that one is selected (and saved).
  void _restoreDepartment() {
    if (!hasDepartments) return;

    final savedKey = AppPrefs.getInt(_departmentKey, defaultValue: -1);
    for (final d in departments) {
      if (d.key == savedKey) {
        _selectedDepartment = d;
        return;
      }
    }
    if (departments.length == 1) selectDepartment(departments.first);
  }

  Future<void> selectDepartment(Department? d) async {
    _selectedDepartment = d;
    notifyListeners();
    await AppPrefs.save(_departmentKey, d?.key); // null removes it
  }

  // ---------------- Timeclock exceptions ----------------
  bool _timeclockPrompted = false;

  /// timeclockFlag comes as a string ("true"/"false"), so accept every form.
  bool get timeclockPending {
    final v = statusData?['timeclockFlag'];
    return v == true || v == 1 || '$v'.toLowerCase() == 'true' || '$v' == '1';
  }

  /// GET attendance/timeclock-exception?employee_id=..&client_id=..
  /// Returns the modified days, or an error message.
  Future<(List<TimeclockException>, String?)> loadTimeclockExceptions() async {
    isTimeclockLoading = true;
    notifyListeners();
    try {
      final clientId = ClientSession.clientDetail['id'];
      final res = await Api.get(
        '${ApiUrls.timeclockException}?employee_id=$id&client_id=$clientId',
      );

      if (!res.success) return (<TimeclockException>[], res.message);

      // Response: { data: { results: [ ... ] } }
      final data = res.map['data'];
      final list = data is Map && data['results'] is List
          ? data['results'] as List
          : const [];

      final items = list
          .whereType<Map>()
          .map(TimeclockException.fromJson)
          .where((e) => e.id > 0)
          .toList();
      return (items, null);
    } catch (e) {
      debugPrint('timeclock-exception error: $e');
      return (<TimeclockException>[], AppStrings.tr('err_timeclock_load'));
    } finally {
      isTimeclockLoading = false;
      notifyListeners();
    }
  }

  /// POST attendance/{id}/approved  or  attendance/{id}/rejected
  /// Returns null on success, or an error message.
  Future<String?> respondTimeclock(
      TimeclockException item, {
        required bool accept,
      }) async {
    try {
      final url = accept
          ? ApiUrls.timeclockApprove(item.id)
          : ApiUrls.timeclockReject(item.id);
      final res = await Api.post(url, body: {});
      return res.success ? null : res.message;
    } catch (e) {
      debugPrint('timeclock respond error: $e');
      return AppStrings.tr('err_timeclock_send');
    }
  }

  // ---------------- Attendance comment (remark) ----------------
  Map? get _detailData {
    final d = statusData?['attendanceDetailData'];
    return d is Map ? d : null;
  }

  /// Today's attendance record id (set by the server after Check In).
  int? get attendanceId =>
      int.tryParse('${_detailData?['attendance_id'] ?? ''}');

  /// The comment card is shown while the user is checked in
  /// (after Check In, before Checkout) and the record exists.
  bool get canComment =>
      attendanceId != null &&
          (status == AttendanceStatus.checkedIn ||
              status == AttendanceStatus.onLunch ||
              status == AttendanceStatus.lunchDone);

  /// The saved remark from the server (empty if none).
  String get comment {
    final r = _detailData?['remark'];
    return r == null || '$r' == 'null' ? '' : '$r'.trim();
  }

  bool get hasComment => comment.isNotEmpty;

  /// Sends the remark to attendance/update.
  /// Returns null on success, or an error message to show in the sheet.
  Future<String?> submitComment(String text) async {
    final remark = text.trim();
    if (remark.isEmpty) return AppStrings.tr('err_comment_empty');

    final attId = attendanceId;
    if (attId == null) return AppStrings.tr('err_no_attendance');

    try {
      final res = await Api.post(
        ApiUrls.attendanceUpdate,
        body: {
          'attendance_id': attId,
          'remark': remark,
        },
      );
      if (_disposed) return null;
      if (!res.success) return res.message;

      await getStatus(); // reload so the card shows the saved remark
      return null;
    } catch (e) {
      debugPrint('attendance/update error: $e');
      return AppStrings.tr('err_comment_save');
    }
  }

  // ---------------- Lunch timing ----------------
  /// Pref key for the local lunch start time of this employee.
  String get _lunchStartKey => 'lunch_start_$id';

  /// When this employee's lunch started.
  /// 1. The lunch-in time from the status API (attendanceDetailData.lunchin).
  /// 2. Otherwise the time saved locally when Start Lunch succeeded.
  DateTime? get lunchStartTime =>
      timeFor(AttendanceAction.startLunch) ??
          DateTime.tryParse(AppPrefs.getString(_lunchStartKey));

  /// Time left before the minimum lunch is over.
  /// null when there's no minimum, no known start time, or it's already over.
  Duration? get lunchRemaining {
    final minMinutes = AppPrefs.minLunchMinutes;
    if (minMinutes <= 0) return null;

    final start = lunchStartTime;
    if (start == null) return null;

    // Compare wall-clock times only. AppTime.now() is in the client's
    // timezone (e.g. -08:00), while the saved/parsed start time has no
    // timezone and would otherwise be read in the device's timezone.
    final endsAt = _wallClock(start).add(Duration(minutes: minMinutes));
    final left = endsAt.difference(_wallClock(AppTime.now()));
    return left > Duration.zero ? left : null;
  }

  /// Same date and time digits, with the timezone stripped
  /// (stored as UTC so daylight-saving can't shift it).
  DateTime _wallClock(DateTime d) => DateTime.utc(
      d.year, d.month, d.day, d.hour, d.minute, d.second, d.millisecond);

  /// Alert text when End Lunch is tapped too early, or null if allowed.
  String? get lunchNotOverMessage {
    final left = lunchRemaining;
    if (left == null) return null;
    return AppStrings.tr('lunch_not_over_msg', {'time': _formatDuration(left)});
  }

  /// Remaining lunch time as text, e.g. "12 min 05 sec", or null if over.
  String? get lunchRemainingText {
    final left = lunchRemaining;
    return left == null ? null : _formatDuration(left);
  }

  /// "12 min 05 sec" / "45 sec" (rounded up to the next second)
  String _formatDuration(Duration d) {
    final total = (d.inMilliseconds / 1000).ceil();
    final min = total ~/ 60;
    final sec = total % 60;
    return min > 0
        ? AppStrings.tr('duration_min_sec', {'min': min, 'sec': _two(sec)})
        : AppStrings.tr('duration_sec', {'sec': sec});
  }

  /// Searches a nested Map/List for [key] and returns the first match.
  /// Used because I can't see where exactly the API puts these ids.
  dynamic _find(dynamic source, String key) {
    if (source is Map) {
      if (source.containsKey(key) && source[key] != null) return source[key];
      for (final v in source.values) {
        final r = _find(v, key);
        if (r != null) return r;
      }
    } else if (source is List) {
      for (final v in source) {
        final r = _find(v, key);
        if (r != null) return r;
      }
    }
    return null;
  }

  // ---------------- Actions ----------------
  /// [photoPath] is the image captured for this action.
  /// - Photo mandatory ("Yes"): required; the request is refused without it.
  /// - Photo not mandatory ("No"): leave it out; no photo param is sent.
  Future<void> perform(
      AttendanceAction action, {
        String? photoPath,
      }) async {
    if (!canDo(action)) return;

    final hasPhoto = photoPath != null && photoPath.isNotEmpty;

    // Safety net: the view shows an alert before getting here.
    if (action == AttendanceAction.endLunch && lunchNotOverMessage != null) {
      actionError = lunchNotOverMessage;
      notifyListeners();
      return;
    }

    if (needsPhoto && !hasPhoto) {
      actionError = AppStrings.tr('photo_required', {'action': labelFor(action)});
      notifyListeners();
      return;
    }

    actionError = null;
    loadingAction = action;
    notifyListeners();

    try {
      final clientDetail = ClientSession.clientDetail;
      final actionTime = _formatDateTime(AppTime.now());

      final body = <String, dynamic>{
        'mode': _modeFor(action),
        'time': actionTime,
        // Only sent when the client requires a photo
        if (needsPhoto) 'userImage': await _imageToBase64(photoPath!),
        'employee_id': id, // id
        'auth_id': userId, // user_id
        'organization_id': AppPrefs.companyId,
        'client_id': clientDetail['id'],
        'client_device_id': 0,
        'department_id': _selectedDepartment?.key ?? 0,
        'device_type': 'Tablet',
        'type': 'Tablet',
        'device_name': await _deviceName(),
        if (action == AttendanceAction.checkIn) 'checkin_message': '',
        if (action == AttendanceAction.checkOut) 'checkout_message': '',
      };

      debugPrint('attendance/create body keys: ${body.keys.toList()}');

      final res = await Api.post(ApiUrls.attendanceCreate, body: body);

      if (_disposed) return;

      if (res.success) {
        // Remember when lunch started; forget it once lunch ends.
        if (action == AttendanceAction.startLunch) {
          await AppPrefs.save(_lunchStartKey, actionTime);
        } else if (action == AttendanceAction.endLunch ||
            action == AttendanceAction.checkOut) {
          await AppPrefs.remove(_lunchStartKey);
        }        if (_disposed) return;
        onActionDone?.call(action);
      } else {
        actionError = res.message;
      }
    } catch (e, st) {
      debugPrint('attendance/create error: $e\n$st');
      actionError = AppStrings.tr('err_action');
    } finally {
      if (!_disposed) {
        loadingAction = null;
        notifyListeners();
      }
    }

    if (_disposed) return;
    await getStatus(); // refresh so the buttons update
  }

  // ---------------- Status ----------------
  Future<void> getStatus() async {
    isStatusLoading = true;
    statusError = null;
    notifyListeners();

    try {
      final res = await Api.post(
        ApiUrls.employeeSetup,
        body: {
          'token': code,
          'client_id': '${ClientSession.clientDetail['id']}',
          'access_detail': 'false',
          'date': _formatDate(AppTime.now()),
        },
      );

      if (res.success) {
        final data = res.map['data'];
        if (data is Map) {
          statusData = Map<String, dynamic>.from(data);
          status = _parseStatus(statusData!);
        } else {
          statusError = AppStrings.tr('err_invalid_response');
        }
      } else {
        statusError = res.message;
      }
    } catch (e) {
      debugPrint('employee status error: $e');
      statusError = AppStrings.tr('err_status');
    }

    if (_disposed) return;
    isStatusLoading = false;
    notifyListeners();

    // Ask once per page open when the server flags timeclock changes
    if (timeclockPending && !_timeclockPrompted) {
      _timeclockPrompted = true;
      onTimeclockPending?.call();
    }
  }

  /// A step counts as done when its flag in attendanceDetail is 1,
  /// or when attendanceDetailData has a time for it.
  AttendanceStatus _parseStatus(Map<String, dynamic> data) {
    final detail = data['attendanceDetail'];

    bool done(String key) {
      final v = detail is Map ? detail[key] : null;
      final flagged = v == 1 || v == true || v == '1';
      return flagged || _serverTime(key) != null;
    }

    // Check the latest step first
    if (done('checkout')) return AttendanceStatus.checkedOut;
    if (done('lunchout')) return AttendanceStatus.lunchDone;
    if (done('lunchin')) return AttendanceStatus.onLunch;
    if (done('checkin')) return AttendanceStatus.checkedIn;
    return AttendanceStatus.notCheckedIn;
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    now.dispose();
    super.dispose();
  }
}