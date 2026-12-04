import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/material.dart';
import 'package:flexyear/utils/app_strings.dart';
import 'package:flexyear/controllers/attendance_controller.dart';
import 'package:flexyear/models/department.dart';
import 'package:flexyear/services/app_prefs.dart';
import 'package:flexyear/services/client_session.dart';
import 'package:flexyear/utils/app_colors.dart';
import 'package:flexyear/utils/app_split_layout.dart';
import 'package:flexyear/utils/app_ui.dart';
import 'package:flexyear/views/attendance_comment_sheet.dart';
import 'package:flexyear/views/camera_capture_view.dart';
import 'package:flexyear/views/timeclock_sheet.dart';

class AttendanceView extends StatefulWidget {
  const AttendanceView({
    super.key,
    required this.code,
    required this.userName,
    required this.userId,
    required this.userImageUrl,
    required this.type,
    required this.id,
  });

  final String code;
  final String userName;
  final String userId;
  final String? userImageUrl;
  final String? type;
  final int id;

  @override
  State<AttendanceView> createState() => _AttendanceViewState();
}

class _AttendanceViewState extends State<AttendanceView> {
  late final AttendanceController controller;

  /// True while the camera screen is open, so a double tap
  /// can't push it twice.
  bool _isCameraOpen = false;

  // ---------------- Auto close ----------------
  /// The page closes itself after this many idle seconds.
  static const int _autoCloseSeconds = 15;

  Timer? _autoCloseTimer;

  /// Seconds left before closing; null while paused (e.g. comment sheet open).
  final ValueNotifier<int?> _secondsLeft = ValueNotifier<int?>(_autoCloseSeconds);

  /// How many things are currently pausing the countdown.
  int _pauseCount = 0;

  @override
  void initState() {
    super.initState();
    controller = AttendanceController(
      code: widget.code,
      userName: widget.userName,
      userId: widget.userId,
      position: widget.type ?? AppStrings.tr('employee'),
      userImageUrl: widget.userImageUrl,
      id: widget.id,
      onActionDone: (action) {
        if (!mounted) return;
        AppUI.snack(
          context,
          AppStrings.tr('action_success', {'action': controller.labelFor(action)}),
        );
      },
      onTimeclockPending: _showTimeclockConfirmation,
      departments: ClientSession.departmentsFor(widget.code),
    );
    _restartAutoClose();
  }

  // ============================================================
  // TIMECLOCK CONFIRMATION (when timeclockFlag is "true")
  // ============================================================
  Future<void> _showTimeclockConfirmation() {
    // No auto close while loading or reviewing the changes
    return _whilePaused(() async {
      final (items, error) = await controller.loadTimeclockExceptions();
      if (!mounted) return;

      if (error != null) {
        AppUI.snack(context, error);
        return;
      }
      if (items.isEmpty) return;

      await TimeclockSheet.show(
        context,
        exceptions: items,
        onRespond: controller.respondTimeclock,
      );
      if (!mounted) return;

      await controller.getStatus(); // times may have changed
    });
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    _secondsLeft.dispose();
    controller.dispose();
    super.dispose();
  }

  // ============================================================
  // AUTO CLOSE: back to the PIN screen after 15 idle seconds.
  // Paused while the comment sheet, camera, lunch alert or an
  // action is in progress; restarts on any tap.
  // ============================================================
  void _restartAutoClose() {
    _autoCloseTimer?.cancel();
    if (_pauseCount > 0) {
      _secondsLeft.value = null;
      return;
    }

    _secondsLeft.value = _autoCloseSeconds;
    _autoCloseTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = (_secondsLeft.value ?? _autoCloseSeconds) - 1;
      if (left <= 0) {
        _autoClose();
      } else {
        _secondsLeft.value = left;
      }
    });
  }

  void _autoClose() {
    _autoCloseTimer?.cancel();
    if (!mounted) return;

    // Only close if this page is on top (nothing opened over it).
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop();
    } else {
      _restartAutoClose();
    }
  }

  /// Runs [task] with the countdown paused, then restarts it.
  Future<T> _whilePaused<T>(Future<T> Function() task) async {
    _pauseCount++;
    _autoCloseTimer?.cancel();
    _secondsLeft.value = null;
    try {
      return await task();
    } finally {
      _pauseCount--;
      if (mounted) _restartAutoClose();
    }
  }

  /// Any tap on the page gives the user another 15 seconds.
  void _onUserActivity() {
    if (_pauseCount == 0) _restartAutoClose();
  }

  // ============================================================
  // ACTION FLOW
  //  - Photo mandatory ("Yes"): open camera -> capture -> perform
  //  - Photo not mandatory ("No"): perform right away, no camera
  // ============================================================
  Future<void> _onActionPressed(AttendanceAction action) {
    // Countdown is paused for the whole flow (alert, camera, API call).
    return _whilePaused(() async {
      // End Lunch: block until the minimum lunch time is over
      // (checked before the camera opens, so no photo is wasted).
      if (action == AttendanceAction.endLunch) {
        final remaining = controller.lunchRemainingText;
        if (remaining != null) {
          await _showLunchNotOverDialog(remaining);
          return;
        }
      }

      if (!controller.needsPhoto) {
        await controller.perform(action);
        return;
      }

      final photoPath = await _takePhoto(action);

      // User cancelled the camera, or left this screen
      if (photoPath == null || !mounted) return;

      await controller.perform(action, photoPath: photoPath);
    });
  }

  /// Alert shown when End Lunch is tapped before the minimum lunch time.
  Future<void> _showLunchNotOverDialog(String remaining) {
    final minLunch = AppPrefs.minLunchMinutes;

    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: AppColors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Alert icon in a soft circle
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.access_time_filled_rounded,
                      size: 40,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Title
                  Text(
                    AppStrings.tr('lunch_not_over_title'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),

                  // Message
                  Text(
                    minLunch > 0
                        ? AppStrings.tr('lunch_min_message', {'min': minLunch})
                        : AppStrings.tr('lunch_not_over_short'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Remaining time, highlighted
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          AppStrings.tr('try_again_in'),
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          remaining,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // OK button
                  SizedBox(
                    width: double.infinity,
                    child: AppUI.button(
                      text: AppStrings.tr('ok'),
                      color: AppColors.primary,
                      radius: 10,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Opens the camera and returns the captured photo path (null if cancelled).
  Future<String?> _takePhoto(AttendanceAction action) async {
    if (_isCameraOpen) return null;
    setState(() => _isCameraOpen = true);

    try {
      return await CameraCaptureView.open(
        context,
        title: controller.labelFor(action),
      );
    } finally {
      if (mounted) setState(() => _isCameraOpen = false);
    }
  }

  // ============================================================
  // REPORT: screenshot of the page
  // ============================================================
  final GlobalKey _screenshotKey = GlobalKey();
  bool _isCapturingReport = false;

  Future<void> _onReportPressed() {
    // No auto close while capturing / showing the preview
    return _whilePaused(() async {
      setState(() => _isCapturingReport = true);
      final png = await _captureScreenshot();
      if (!mounted) return;
      setState(() => _isCapturingReport = false);

      if (png == null) {
        AppUI.snack(context, AppStrings.tr('screenshot_failed'));
        return;
      }

      // Preview; tapping OK sends it to the admin (issueTicket)
      final sent = await _showScreenshotPreview(png);
      if (sent == true && mounted) {
        AppUI.snack(context, AppStrings.tr('report_sent'));
      }
    });
  }

  /// PNG bytes of the page. Captured at 1x so the upload stays small
  /// (a tablet screen at full resolution can be several MB in base64).
  Future<Uint8List?> _captureScreenshot() async {
    try {
      // Let the button's pressed state finish drawing first
      await WidgetsBinding.instance.endOfFrame;

      final boundary = _screenshotKey.currentContext?.findRenderObject()
      as RenderRepaintBoundary?;
      if (boundary == null || !mounted) return null;

      final image = await boundary.toImage(pixelRatio: 1.0);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data?.buffer.asUint8List();
    } catch (e) {
      debugPrint('screenshot error: $e');
      return null;
    }
  }

  /// Shows the screenshot. OK posts it to issueTicket.
  /// Returns true when sent; null when dismissed without sending.
  Future<bool?> _showScreenshotPreview(Uint8List png) {
    bool isSending = false;
    String? sendError;

    return showDialog<bool>(
      context: context,
      barrierDismissible: true, // tap outside = don't send
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> send() async {
            setDialogState(() {
              isSending = true;
              sendError = null;
            });
            final error = await controller.submitIssueTicket(png);
            if (!dialogContext.mounted) return;

            if (error == null) {
              Navigator.of(dialogContext).pop(true);
            } else {
              setDialogState(() {
                isSending = false;
                sendError = error;
              });
            }
          }

          return PopScope(
            canPop: !isSending, // can't close while uploading
            child: Dialog(
              backgroundColor: AppColors.white,
              insetPadding: const EdgeInsets.all(24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.check_circle, color: AppColors.success),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AppUI.label(
                              AppStrings.tr('screenshot_taken'),
                              size: 18,
                              bold: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Flexible(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Image.memory(png, fit: BoxFit.contain),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // What happens with the screenshot
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline,
                                size: 20, color: AppColors.primary),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                AppStrings.tr('screenshot_admin_note'),
                                style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      if (sendError != null) ...[
                        Text(
                          sendError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.red, fontSize: 13),
                        ),
                        const SizedBox(height: 10),
                      ],

                      AppUI.button(
                        text: AppStrings.tr('ok'),
                        isLoading: isSending,
                        onPressed: isSending ? null : send,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // ATTENDANCE COMMENT
  // ============================================================
  Future<void> _onAddCommentPressed() async {
    // No auto close while the comment sheet is open
    final saved = await _whilePaused(
          () => AttendanceCommentSheet.show(
        context,
        initialText: controller.comment,
        onSubmit: controller.submitComment, // POST attendance/update
      ),
    );
    if (!saved || !mounted) return; // "No, Not Now" / dismissed

    AppUI.snack(context, AppStrings.tr('comment_added'));
  }

  /// Light grey card with rounded right corners.
  /// Only shown while the user is checked in.
  Widget _commentCard(double scale) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.canComment) return const SizedBox.shrink();

        final firstName = controller.userName.trim().split(' ').first;

        return Container(
          width: double.infinity,
          // Roomier inside, with extra on the left since the card
          // starts at the screen edge
          padding: EdgeInsets.fromLTRB(28 * scale, 24 * scale, 20 * scale, 24 * scale),
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.horizontal(
              right: Radius.circular(16 * scale),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppUI.label(
                AppStrings.tr('hello_name', {'name': firstName}),
                size: 18,
                bold: true,
                maxLines: 1,
                scale: scale,
              ),
              AppUI.gap(8, scale),
              AppUI.caption(
                controller.hasComment
                    ? AppStrings.tr('your_comment', {'comment': controller.comment})
                    : AppStrings.tr('comment_question'),
                size: 13,
                scale: scale,
              ),
              AppUI.gap(20, scale),
              AppUI.button(
                text: controller.hasComment
                    ? AppStrings.tr('edit_your_comment')
                    : AppStrings.tr('add_your_comment'),
                icon: controller.hasComment
                    ? Icons.edit_outlined
                    : Icons.add_comment_outlined,
                color: AppColors.primary,
                height: 48,
                fontSize: 15,
                onPressed: _onAddCommentPressed,
                scale: scale,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Side padding of the left panel / narrow header in AppSplitLayout.
  static const double _sidePadding = 16;

  /// Stretches [child] over the layout's left padding so it touches the
  /// left edge of the screen (the card has rounded right corners only).
  /// Must be used where the height is bounded (e.g. inside Expanded).
  Widget _flushLeft(double scale, Widget child) {
    final extra = _sidePadding * scale;
    return LayoutBuilder(
      builder: (context, box) => OverflowBox(
        alignment: Alignment.centerRight,
        minWidth: box.maxWidth + extra,
        maxWidth: box.maxWidth + extra,
        child: child,
      ),
    );
  }

  /// Company icon + name (replaces the app logo on this screen).
  Widget _companyBrand(double scale) {
    final imageUrl = AppPrefs.companyImage;
    final name = AppPrefs.companyName.isNotEmpty
        ? AppPrefs.companyName
        : AppStrings.tr('company_name');
    final address = AppPrefs.companyAddress.trim();
    final size = 56 * scale;

    final fallback = Icon(
      Icons.apartment,
      size: size * 0.55,
      color: AppColors.textSecondary,
    );

    return Row(
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.circular(12 * scale),
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          child: imageUrl.isEmpty
              ? fallback
              : Image.network(
            imageUrl,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => fallback,
          ),
        ),
        AppUI.hGap(12, scale),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppUI.label(
                name,
                size: 20,
                bold: true,
                maxLines: 2,
                scale: scale,
              ),
              if (address.isNotEmpty) ...[
                AppUI.gap(2, scale),
                AppUI.caption(address, size: 13, scale: scale),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Wide layout left side:
  /// company, then clock image (not checked in) OR comment card (checked in),
  /// then time/date.
  Widget _buildLeftSide(double scale) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final checkedIn = controller.canComment;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Space above the company details
            AppUI.gap(24, scale),
            _companyBrand(scale),
            AppUI.gap(24, scale),
            if (checkedIn)
            // Centered between the company and the time/date
              Expanded(
                child: _flushLeft(
                  scale,
                  Center(
                    child: SingleChildScrollView(child: _commentCard(scale)),
                  ),
                ),
              )
            else
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AppUI.clockImage(scale: scale),
                  ),
                ),
              ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: AppUI.dateTime(
                now: controller.now,
                scale: scale,
                formatDate: AppStrings.isSpanish ? AppStrings.longDate : null,
              ),
            ),
          ],
        );
      },
    );
  }

  /// Narrow layout header: company, then clock image OR comment card.
  Widget _buildCompactHeader(double scale, bool showImage) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final checkedIn = controller.canComment;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _companyBrand(scale),
            if (checkedIn) ...[
              AppUI.gap(16, scale),
              _commentCard(scale),
            ] else if (showImage) ...[
              AppUI.gap(16, scale),
              Center(child: AppUI.clockImage(scale: scale * 0.8)),
            ],
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Any tap anywhere on the page resets the auto-close countdown
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _onUserActivity(),
      child: Stack(
        children: [
          // Everything inside is what the Report screenshot captures
          RepaintBoundary(
            key: _screenshotKey,
            child: _buildLayout(),
          ),

          // Snackbar-style "Loading..." while any response is on the way
          // (status, timeclock changes, or a Check In / Lunch / Checkout)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final busy = controller.isBusy || controller.isLoading;
                return AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, 0.5),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: busy
                      ? _buildLoadingBar()
                      : const SizedBox.shrink(key: ValueKey('idle')),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLayout() {
    return AppSplitLayout(
      left: _buildLeftSide,
      // Narrow screens have no left side, so this goes in the header
      compactHeader: _buildCompactHeader,
      // "Close This Page (12s)", without the count while paused
      // Top row: "Report" on the left, "Close This Page (12s)" on the right,
      // at opposite ends so one can't be tapped instead of the other
      topAction: (scale) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          AppUI.textButton(
            text: AppStrings.tr('report'),
            icon: Icons.report_outlined,
            color: AppColors.danger,
            onPressed: _isCapturingReport ? null : _onReportPressed,
            scale: scale,
          ),
          ValueListenableBuilder<int?>(
            valueListenable: _secondsLeft,
            builder: (context, seconds, _) => AppUI.textButton(
              text: seconds == null
                  ? controller.closeText
                  : '${controller.closeText} (${seconds}s)',
              icon: Icons.close,
              color: AppColors.primary,
              onPressed: () => Navigator.of(context).pop(),
              scale: scale,
            ),
          ),
        ],
      ),
      content: _buildContent,
      footer: (scale) => AppUI.poweredBy(scale: scale),
      compactFooter: (s) => AppUI.dateTime(
        now: controller.now,
        scale: s * 0.8,
        formatDate: AppStrings.isSpanish ? AppStrings.longDate : null,
      ),
    );
  }

  // ============================================================
  // CONTENT: header + button grid
  // ============================================================
  Widget _buildContent(double scale) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(scale),
        if (controller.hasDepartments) ...[
          AppUI.gap(20, scale),
          _buildDepartmentField(scale),
        ],
        AppUI.gap(24, scale),
        _buildButtonGrid(scale),
      ],
    );
  }

  // ============================================================
  // DEPARTMENT (only when the person has departments)
  // ============================================================
  Widget _buildDepartmentField(double scale) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AppUI.label(
              AppStrings.tr('department'),
              size: 14,
              weight: FontWeight.w600,
              scale: scale,
            ),
            AppUI.gap(8, scale),
            DropdownButtonFormField<Department>(
              value: controller.selectedDepartment,
              isExpanded: true,
              hint: Text(AppStrings.tr('select_department')),
              icon: const Icon(Icons.keyboard_arrow_down),
              style: TextStyle(
                fontSize: 16 * scale,
                color: AppColors.textPrimary,
              ),
              // Same look as AppUI.textField
              decoration: InputDecoration(
                // Space between the icon and the field's left edge
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(left: 14, right: 10),
                  child: Icon(Icons.business_center_outlined),
                ),
                prefixIconConstraints: const BoxConstraints(minHeight: 48),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                filled: true,
                fillColor: AppColors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
              items: [
                for (final d in controller.departments)
                  DropdownMenuItem<Department>(
                    value: d,
                    child: Text(d.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              // Saved to prefs as soon as it's picked
              onChanged: controller.isLoading ? null : controller.selectDepartment,
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // HEADER: avatar + greeting + name + #ID . position
  // ============================================================
  Widget _buildHeader(double scale) {
    final radius = 32 * scale;
    final url = controller.userImageUrl;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: AppColors.white,
          backgroundImage: url != null ? NetworkImage(url) : null,
          child: url == null
              ? Icon(Icons.person, size: radius, color: Colors.black38)
              : null,
        ),
        AppUI.hGap(16, scale),
        Expanded(
          child: ValueListenableBuilder<DateTime>(
            valueListenable: controller.now,
            builder: (context, now, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppUI.caption(
                    AppStrings.greeting(now),
                    size: 14,
                    scale: scale,
                  ),
                  AppUI.gap(2, scale),
                  AppUI.label(
                    controller.userName,
                    size: 24,
                    bold: true,
                    maxLines: 1,
                    scale: scale,
                  ),
                  AppUI.gap(2, scale),
                  AppUI.caption(
                    controller.subtitle,
                    size: 13,
                    scale: scale,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  // ============================================================
  // 2 x 2 BUTTON GRID (+ error message)
  // ============================================================
  Widget _buildButtonGrid(double scale) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final gap = 12 * scale;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
                mainAxisExtent: 72 * AppUI.soft(scale),
              ),
              children: [
                _actionButton(
                    AttendanceAction.checkIn, AppColors.success, scale),
                _actionButton(
                    AttendanceAction.startLunch, AppColors.warning, scale),
                _actionButton(
                    AttendanceAction.endLunch, AppColors.danger, scale),
                _actionButton(
                    AttendanceAction.checkOut, AppColors.primary, scale),
              ],
            ),

            // Errors from the status load or from the last action
            if (controller.actionError != null ||
                controller.statusError != null) ...[
              AppUI.gap(12, scale),
              Text(
                controller.actionError ?? controller.statusError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.red, fontSize: 13 * scale),
              ),
            ],

            // Status failed: buttons stay disabled until it loads
            if (controller.statusError != null && !controller.isBusy) ...[
              AppUI.gap(8, scale),
              Center(
                child: AppUI.textButton(
                  text: AppStrings.tr('retry'),
                  icon: Icons.refresh,
                  color: AppColors.primary,
                  onPressed: controller.getStatus,
                  scale: scale,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Full-width green bar at the bottom: spinner + "Loading...".
  Widget _buildLoadingBar() {
    // Material gives the text a proper style (no yellow underline),
    // since this bar sits outside the page's Scaffold.
    return Material(
      key: const ValueKey('loading'),
      color: AppColors.success,
      elevation: 6,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppUI.spinner(size: 18, color: Colors.white),
              const SizedBox(width: 12),
              Text(
                AppStrings.tr('loading'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionButton(AttendanceAction action, Color color, double scale) {
    final doneAt = controller.timeLabelFor(action);

    return AppUI.button(
      text: controller.labelFor(action),
      // Shows when this step was done, e.g. "✓ 9:02 AM"
      subtitle: doneAt != null ? '✓ $doneAt' : null,
      color: color,
      radius: 12,
      fontSize: 18,
      height: 72,
      isLoading: controller.loadingAction == action,
      // Other buttons are disabled while one action is running
      // or while the camera is open
      onPressed: controller.canDo(action) && !_isCameraOpen
          ? () => _onActionPressed(action)
          : null,
      scale: scale,
    );
  }
}