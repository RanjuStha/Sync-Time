import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flexyear/utils/app_time.dart';
import 'package:flexyear/models/client_person.dart';
import 'package:flexyear/services/app_prefs.dart';
import 'package:flexyear/services/client_session.dart';
import 'package:flexyear/services/client_setup_service.dart';
import 'package:flexyear/services/device_service.dart';

class PinCodeController extends ChangeNotifier {
  PinCodeController({
    required this.companyName,
    required this.companyAddress,
    this.onVerified,
    this.onClientReset,
  }) {
    pinController.addListener(_onPinChanged);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      now.value = AppTime.now();
    });

    // Fetch the latest employees as soon as the PIN screen opens
    refreshClient();
  }

  /// Called with the matched person after a successful verify.
  final void Function(ClientPerson person)? onVerified;
  final VoidCallback? onClientReset;

  final String companyName;
  final String companyAddress;
  String? refreshError;
  String? resetError;

  // ---------------- Texts ----------------
  final String codeLabel = 'Enter Your PIN Code';
  final String pinHint = 'PIN Code';
  final String verifyButtonText = 'Verify PIN & Process';

  // ---------------- State ----------------
  final TextEditingController pinController = TextEditingController();
  final ValueNotifier<DateTime> now = ValueNotifier(AppTime.now());
  Timer? _timer;

  bool isLoading = false;
  String? pinError;

  ClientPerson? _person;
  ClientPerson? get person => _person;

  bool _disposed = false;

  bool get canVerify => pinController.text.trim().isNotEmpty && !isLoading;

  // ---------------- PIN visibility ----------------
  /// PIN is hidden by default; the eye icon toggles it.
  bool _pinVisible = false;
  bool get pinVisible => _pinVisible;

  void togglePinVisibility() {
    _pinVisible = !_pinVisible;
    notifyListeners();
  }

  void _onPinChanged() {
    // Clear stale result/error as soon as the user edits the PIN
    if (_person != null || pinError != null) {
      _person = null;
      pinError = null;
    }
    notifyListeners();
  }

  // ---------------- Verify PIN ----------------
  Future<void> verifyPin() async {
    if (!canVerify) return;
    isLoading = true;
    pinError = null;
    _person = null;
    notifyListeners();

    try {
      // Latest employees from /client/access (also saved to prefs).
      // If the refresh fails, the last saved list is used instead.
      final refreshed = await refreshClient();
      if (!refreshed && !ClientSession.hasPeople) {
        pinError = refreshError ?? 'Could not refresh client data.';
        return; // finally block still resets isLoading
      }

      final match = ClientSession.findByCode(pinController.text);
      if (match == null) {
        pinError = 'Invalid PIN. Please try again.';
      } else {
        _person = match;
        onVerified?.call(match);
      }
    } catch (_) {
      pinError = 'Something went wrong. Please try again.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Re-runs the client code API with the saved client code, so any change
  /// on the server (new employees, settings, devices) is picked up.
  /// Called when the PIN screen opens and on every Verify.
  /// ClientSession.load saves the data to prefs, replacing the previous copy.
  /// Then checks this device against clientDeviceDetail and registers it
  /// (client/device/create) only if it isn't listed.
  Future<bool> refreshClient() async {
    try {
      final savedCode = AppPrefs.clientCode?.trim() ?? '';
      final result = savedCode.isNotEmpty
          ? await ClientSetupService.setup(savedCode)
      // Older installs without a saved code: use the saved token
          : await ClientSetupService.setupFromSavedToken();
      refreshError = result.error;

      if (result.success) {
        // Doesn't hold up the PIN check; no API call when already listed
        unawaited(_checkDevice());
      }
      return result.success;
    } catch (e) {
      debugPrint('client refresh error: $e');
      refreshError = null;
      return false;
    }
  }

  /// One device check at a time (screen open + Verify can overlap).
  bool _isCheckingDevice = false;

  Future<void> _checkDevice() async {
    if (_isCheckingDevice) return;
    _isCheckingDevice = true;
    try {
      final error = await DeviceService.register();
      if (error != null) debugPrint('device registration failed: $error');
    } finally {
      _isCheckingDevice = false;
    }
  }

  /// Returns null on success, or an error message on failure.
  Future<String?> resetClient(String clientCode) async {
    final result = await ClientSetupService.setup(clientCode);
    if (!result.success) return result.error ?? 'Invalid client code.';

    clear();
    onClientReset?.call();
    return null;
  }

  /// Empties the PIN and hides it again, ready for the next person.
  void clear() {
    _pinVisible = false;
    pinController.clear(); // listener resets person/error and notifies
    notifyListeners(); // in case the field was already empty
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    pinController.removeListener(_onPinChanged);
    pinController.dispose();
    now.dispose();
    super.dispose();
  }
}