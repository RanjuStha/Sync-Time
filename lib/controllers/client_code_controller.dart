import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flexyear/utils/app_time.dart';
import 'package:flexyear/services/app_prefs.dart';
import 'package:flexyear/services/client_setup_service.dart';
import 'package:flexyear/services/device_service.dart';

class ClientCodeController extends ChangeNotifier {
  ClientCodeController({this.onVerified}) {
    // Rebuild the button when the code text changes
    codeController.addListener(notifyListeners);

    // Live clock: ticks every second
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      now.value = AppTime.now();
    });
  }

  /// Called after the client is verified and saved (use it to navigate).
  final VoidCallback? onVerified;

  // ---------- Texts ----------
  final String codeLabel = 'Enter your client code';
  final String codeHint = 'Client Code';
  final String setupButtonText = 'Setup Client';

  // ---------- Live time / date ----------
  // Separate notifier so only the clock rebuilds every second
  final ValueNotifier<DateTime> now = ValueNotifier<DateTime>(AppTime.now());
  Timer? _timer;

  // ---------- Client code ----------
  final TextEditingController codeController = TextEditingController();

  String? _codeError;
  String? get codeError => _codeError;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _disposed = false;

  bool get canSetup => codeController.text.trim().isNotEmpty && !_isLoading;

  Future<void> setupClient() async {
    if (!canSetup) return;

    final code = codeController.text.trim();

    _codeError = null;
    _isLoading = true;
    notifyListeners();

    final result = await ClientSetupService.setup(code);

    if (_disposed) return;

    if (result.success) {
      await AppPrefs.setClientCode(code); // remembered for the reset check

      // Register this device with the client (client/device/create).
      // A failure doesn't block setup; it's retried on the next setup.
      final deviceError = await DeviceService.register();
      if (deviceError != null) {
        debugPrint('device registration failed: $deviceError');
      }

      if (_disposed) return;
      _isLoading = false;
      notifyListeners();
      onVerified?.call();
      return;
    }

    _isLoading = false;
    _codeError = result.error;
    notifyListeners();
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
    codeController.dispose();
    super.dispose();
  }
}