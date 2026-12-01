import 'package:flutter/material.dart';
import 'package:flexyear/utils/app_strings.dart';
import 'package:flexyear/models/timeclock_exception.dart';
import 'package:flexyear/utils/app_colors.dart';
import 'package:flexyear/utils/app_ui.dart';

/// "Timeclock Confirmation" bottom sheet.
/// One expandable row per modified day, each with Deny / Accept.
/// Closes by itself once every day has been answered.
class TimeclockSheet extends StatefulWidget {
  const TimeclockSheet({
    super.key,
    required this.exceptions,
    required this.onRespond,
  });

  final List<TimeclockException> exceptions;

  /// Returns null on success, or an error message to show in that row.
  final Future<String?> Function(TimeclockException item, {required bool accept})
  onRespond;

  static Future<void> show(
      BuildContext context, {
        required List<TimeclockException> exceptions,
        required Future<String?> Function(TimeclockException item,
            {required bool accept})
        onRespond,
      }) {
    return AppUI.showSheet<void>(
      context,
      dismissible: false, // closes only after every day is answered
      builder: (_) => TimeclockSheet(exceptions: exceptions, onRespond: onRespond),
    );
  }

  @override
  State<TimeclockSheet> createState() => _TimeclockSheetState();
}

class _TimeclockSheetState extends State<TimeclockSheet> {
  late final List<TimeclockException> _pending = [...widget.exceptions];

  /// Rows that are open. The first one starts expanded.
  late final Set<int> _expanded = {
    if (widget.exceptions.isNotEmpty) widget.exceptions.first.id,
  };

  int? _loadingId;
  bool? _loadingAccept;
  final Map<int, String> _errors = {};

  Future<void> _respond(TimeclockException item, {required bool accept}) async {
    if (_loadingId != null) return;
    setState(() {
      _loadingId = item.id;
      _loadingAccept = accept;
      _errors.remove(item.id);
    });

    final error = await widget.onRespond(item, accept: accept);
    if (!mounted) return;

    setState(() {
      _loadingId = null;
      _loadingAccept = null;
      if (error == null) {
        _pending.remove(item);
        _expanded.remove(item.id);
        if (_pending.isNotEmpty) _expanded.add(_pending.first.id);
      } else {
        _errors[item.id] = error;
      }
    });

    if (error == null) {
      AppUI.snack(
        context,
        AppStrings.tr(accept ? 'changes_accepted' : 'changes_denied'),
      );
      if (_pending.isEmpty) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppUI.gap(8),
          AppUI.label(
            AppStrings.tr('timeclock_title'),
            size: 20,
            bold: true,
          ),
          AppUI.gap(4),
          AppUI.caption(
            AppStrings.tr('timeclock_subtitle'),
            size: 14,
          ),
          AppUI.gap(16),

          for (final item in _pending) ...[
            _buildRow(item),
            AppUI.gap(12),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // ONE EXPANDABLE ROW (one modified day)
  // ============================================================
  Widget _buildRow(TimeclockException item) {
    final isOpen = _expanded.contains(item.id);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: date + ^ / v
          InkWell(
            onTap: () => setState(() {
              isOpen ? _expanded.remove(item.id) : _expanded.add(item.id);
            }),
            child: Container(
              color: AppColors.panel,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(Icons.event_note, color: AppColors.primary, size: 20),
                  AppUI.hGap(10),
                  Expanded(
                    child: AppUI.label(item.dateLabel, size: 15, bold: true),
                  ),
                  AnimatedRotation(
                    turns: isOpen ? 0 : 0.5, // ^ when open, v when closed
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.keyboard_arrow_up),
                  ),
                ],
              ),
            ),
          ),

          // Body
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 200),
            crossFadeState:
            isOpen ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity),
            secondChild: _buildRowBody(item),
          ),
        ],
      ),
    );
  }

  Widget _buildRowBody(TimeclockException item) {
    final isLoading = _loadingId == item.id;
    final error = _errors[item.id];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppUI.label(
            AppStrings.tr('timeclock_modified', {'date': item.dateLabel}),
            size: 14,
          ),
          AppUI.gap(16),

          _buildTable(item),
          AppUI.gap(12),

          Row(
            children: [
              AppUI.label(AppStrings.tr('total_hours'), size: 14, bold: true),
              AppUI.label(item.totalHours, size: 14),
            ],
          ),
          AppUI.gap(16),

          AppUI.label(
            AppStrings.tr('timeclock_confirm'),
            size: 14,
            weight: FontWeight.w600,
          ),
          AppUI.gap(12),

          if (error != null) ...[
            Text(error, style: const TextStyle(color: Colors.red, fontSize: 13)),
            AppUI.gap(8),
          ],

          Row(
            children: [
              Expanded(
                child: AppUI.button(
                  text: AppStrings.tr('deny_changes'),
                  color: AppColors.danger,
                  isLoading: isLoading && _loadingAccept == false,
                  onPressed: _loadingId != null
                      ? null
                      : () => _respond(item, accept: false),
                ),
              ),
              AppUI.hGap(12),
              Expanded(
                child: AppUI.button(
                  text: AppStrings.tr('accept_changes'),
                  color: AppColors.success,
                  isLoading: isLoading && _loadingAccept == true,
                  onPressed: _loadingId != null
                      ? null
                      : () => _respond(item, accept: true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TABLE: ATTENDANCE STATUS | ORIGINAL ENTRY | UPDATED ENTRY
  // ============================================================
  Widget _buildTable(TimeclockException item) {
    const headerStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.bold,
      letterSpacing: 0.5,
      color: Colors.black54,
    );

    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: child,
    );

    final rows = <TableRow>[
      TableRow(
        decoration: BoxDecoration(color: AppColors.panel),
        children: [
          cell(Text(AppStrings.tr('col_status'), style: headerStyle)),
          cell(Text(AppStrings.tr('col_original'), style: headerStyle)),
          cell(Text(AppStrings.tr('col_updated'), style: headerStyle)),
        ],
      ),
    ];

    if (item.changes.isEmpty) {
      rows.add(TableRow(children: [
        cell(const Text('-')),
        cell(const Text('-')),
        cell(const Text('-')),
      ]));
    }

    for (final c in item.changes) {
      rows.add(TableRow(
        children: [
          cell(Text(c.label, style: const TextStyle(fontSize: 14))),
          // Original: struck through, like a correction
          cell(Text(
            c.original ?? '-',
            style: TextStyle(
              fontSize: 14,
              color: AppColors.danger,
              decoration:
              c.original != null ? TextDecoration.lineThrough : null,
              decorationColor: AppColors.danger,
              decorationThickness: 2,
            ),
          )),
          // Updated: highlighted
          cell(Text(
            c.updated ?? '-',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.success,
            ),
          )),
        ],
      ));
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        border: TableBorder.all(color: Colors.grey.shade300),
        columnWidths: const {
          0: FlexColumnWidth(1.3),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: rows,
      ),
    );
  }
}