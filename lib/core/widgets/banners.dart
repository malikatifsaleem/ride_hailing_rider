import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

enum BannerTone { info, warning, danger, success }

class InlineBanner extends StatelessWidget {
  const InlineBanner({
    required this.message,
    this.tone = BannerTone.info,
    this.icon,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String message;
  final BannerTone tone;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  (Color, Color, IconData) get _style => switch (tone) {
        BannerTone.info => (AppColors.infoSoft, AppColors.info, Icons.info_outline_rounded),
        BannerTone.warning => (AppColors.warningSoft, AppColors.warning, Icons.warning_amber_rounded),
        BannerTone.danger => (AppColors.dangerSoft, AppColors.danger, Icons.error_outline_rounded),
        BannerTone.success => (AppColors.primarySoft, AppColors.primaryDark, Icons.check_circle_outline),
      };

  @override
  Widget build(BuildContext context) {
    final (background, foreground, defaultIcon) = _style;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(icon ?? defaultIcon, color: foreground, size: 20),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ),
            if (actionLabel != null && onAction != null)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: foreground,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(actionLabel!),
              ),
          ],
        ),
      ),
    );
  }
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({required this.visible, super.key});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AnimatedSlide(
      duration: AppDurations.normal,
      offset: visible ? Offset.zero : const Offset(0, -1.2),
      child: AnimatedOpacity(
        duration: AppDurations.normal,
        opacity: visible ? 1 : 0,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
            child: Material(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              elevation: 4,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
                    SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        "You're offline. We'll reconnect automatically.",
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
