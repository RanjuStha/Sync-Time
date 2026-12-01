import 'package:flutter/material.dart';
import 'package:flexyear/utils/app_strings.dart';
import 'package:flexyear/utils/app_colors.dart';
import 'package:flexyear/utils/app_ui.dart';

/// Bottom sheet to add a comment (remark) for today's attendance.
/// [onSubmit] returns null on success (sheet closes) or an error message
/// (shown under the field).
class AttendanceCommentSheet extends StatefulWidget {
  const AttendanceCommentSheet({
    super.key,
    required this.onSubmit,
    this.initialText = '',
  });

  final Future<String?> Function(String comment) onSubmit;

  /// Pre-fills the field when editing an existing comment.
  final String initialText;

  /// Returns true when the comment was saved.
  static Future<bool> show(
      BuildContext context, {
        required Future<String?> Function(String comment) onSubmit,
        String initialText = '',
      }) async {
    final saved = await AppUI.showSheet<bool>(
      context,
      builder: (_) => AttendanceCommentSheet(
        onSubmit: onSubmit,
        initialText: initialText,
      ),
    );
    return saved ?? false;
  }

  @override
  State<AttendanceCommentSheet> createState() => _AttendanceCommentSheetState();
}

class _AttendanceCommentSheetState extends State<AttendanceCommentSheet> {
  late final TextEditingController _commentController =
  TextEditingController(text: widget.initialText);

  bool _isLoading = false;
  String? _error;

  bool get _canAdd => _commentController.text.trim().isNotEmpty && !_isLoading;

  @override
  void initState() {
    super.initState();
    // Enable/disable "Add Comment" and clear the error as the user types
    _commentController.addListener(() {
      if (mounted) setState(() => _error = null);
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (!_canAdd) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final error = await widget.onSubmit(_commentController.text.trim());
    if (!mounted) return;

    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _isLoading = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Lifts the sheet above the keyboard
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + keyboard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppUI.label(
            AppStrings.tr('comment_title'),
            size: 20,
            bold: true,
          ),
          AppUI.gap(8),
          AppUI.label(AppStrings.tr('comment_message')),
          AppUI.gap(16),

          AppUI.textField(
            context,
            controller: _commentController,
            hint: AppStrings.tr('comment_hint'),
            icon: Icons.comment_outlined,
            errorText: _error,
            autofocus: true,
            maxLength: 255,
            fillColor: AppColors.panel,
            onSubmitted: (_) => _add(),
          ),
          AppUI.gap(20),

          Row(
            children: [
              Expanded(
                child: AppUI.button(
                  text: AppStrings.tr('no_not_now'),
                  color: AppColors.danger,
                  onPressed:
                  _isLoading ? null : () => Navigator.of(context).pop(false),
                ),
              ),
              AppUI.hGap(12),
              Expanded(
                child: AppUI.button(
                  text: AppStrings.tr('add_comment'),
                  color: AppColors.success,
                  isLoading: _isLoading,
                  onPressed: _canAdd ? _add : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}