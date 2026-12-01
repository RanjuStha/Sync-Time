import 'package:flutter/material.dart';

class LanguageSheet extends StatelessWidget {
  const LanguageSheet({
    super.key,
    this.userName = 'User',
    this.onSpanish,
    this.onEnglish,
  });

  final String userName;

  /// Called after the sheet closes when "Switch To Spanish" is tapped.
  final VoidCallback? onSpanish;

  /// Called after the sheet closes when "Continue in English" is tapped.
  final VoidCallback? onEnglish;

  /// Shows the sheet as a modal bottom sheet.
  static Future<void> show(
      BuildContext context, {
        String userName = 'User',
        VoidCallback? onSpanish,
        VoidCallback? onEnglish,
      }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false, // pick a language or use the close button
      enableDrag: false,
      constraints: const BoxConstraints(maxWidth: 600),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => LanguageSheet(
        userName: userName,
        onSpanish: onSpanish,
        onEnglish: onEnglish,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 12, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Title (bold green) + close button
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  'Hello, $userName!',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Please choose which language you prefer.',
                  style: TextStyle(fontSize: 14, color: Colors.black87),
                ),
                const SizedBox(height: 20),

                Row(
                  children: [
                    // Spanish
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            onSpanish?.call();
                          },
                          icon: const _EspBadge(),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Switch To Spanish'),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.black87,
                            side: BorderSide(color: Colors.grey.shade400),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // English
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            onEnglish?.call();
                          },
                          icon: const _UsaFlagBadge(),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Continue in English'),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Size shared by both language badges.
const double _badgeSize = 28;

/// Blue circle with "ESP" in white.
class _EspBadge extends StatelessWidget {
  const _EspBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _badgeSize,
      height: _badgeSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.blue.shade700,
        shape: BoxShape.circle,
      ),
      child: const Text(
        'ESP',
        style: TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// US flag cropped into a circle, same size as the ESP badge.
class _UsaFlagBadge extends StatelessWidget {
  const _UsaFlagBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _badgeSize,
      height: _badgeSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: ClipOval(
        child: FittedBox(
          fit: BoxFit.cover, // fills the circle, crops the flag's sides
          child: const Text('🇺🇸', style: TextStyle(fontSize: 40, height: 1)),
        ),
      ),
    );
  }
}