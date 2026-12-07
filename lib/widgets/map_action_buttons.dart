import 'package:flutter/material.dart';

class MapActionButtons extends StatelessWidget {
  final VoidCallback onHereNowPressed;
  final VoidCallback? onHereDoublePressed;
  final VoidCallback onHereFromClipboard;
  final VoidCallback? onTargetPressed;
  final VoidCallback? onTargetLongPressed;
  final bool hasActiveTarget;
  final bool targetEnabled;
  final bool hereEnabled;
  final double buttonOpacity;

  const MapActionButtons({
    super.key,
    required this.onHereNowPressed,
    this.onHereDoublePressed,
    required this.onHereFromClipboard,
    this.onTargetPressed,
    this.onTargetLongPressed,
    this.hasActiveTarget = false,
    this.targetEnabled = false,
    this.hereEnabled = true,
    this.buttonOpacity = 0.3,
  });


  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSquareButton(
          label: 'ЦЕЛЬ',
          icon: Icons.flag,
          color: hasActiveTarget ? Colors.red : Colors.amber[700]!,
          onTap: onTargetPressed,
          onLongPress: onTargetLongPressed,
          enabled: targetEnabled,
          longPressEnabled: true,
        ),
        const SizedBox(height: 12),
        _buildSquareButton(
          label: 'Я ЗДЕСЬ',
          icon: Icons.my_location,
          color: Theme.of(context).colorScheme.primary,
          onTap: onHereNowPressed,
          onDoubleTap: onHereDoublePressed,
          onLongPress: onHereFromClipboard,
          enabled: hereEnabled,
          doubleTapEnabled: true,
          longPressEnabled: true,
        ),
      ],
    );
  }

  Widget _buildSquareButton({
    required String label,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
    VoidCallback? onDoubleTap,
    VoidCallback? onLongPress,
    bool enabled = true,
    bool doubleTapEnabled = false,
    bool longPressEnabled = true,
  }) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        onDoubleTap: doubleTapEnabled ? onDoubleTap : null,
        onLongPress: longPressEnabled ? onLongPress : null,
        child: Container(
          width: 75,
          height: 75,
          decoration: BoxDecoration(
            color: color.withValues(alpha: buttonOpacity),
            borderRadius: BorderRadius.circular(12),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: Colors.black.withAlpha(60),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 30),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
