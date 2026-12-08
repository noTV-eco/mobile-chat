import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// Centered icon + title + explanation + optional action, used for empty and
/// error states. Scrollable so it never overflows at large text scales, and so it
/// can sit inside a [RefreshIndicator].
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = isError ? scheme.error : scheme.primary;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : 0,
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(Insets.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 34, color: tint),
                    ),
                    const SizedBox(height: Insets.lg),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (message != null && message!.isNotEmpty) ...[
                      const SizedBox(height: Insets.xs),
                      Text(
                        message!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    if (actionLabel != null && onAction != null) ...[
                      const SizedBox(height: Insets.lg),
                      FilledButton.tonalIcon(
                        onPressed: onAction,
                        icon: Icon(actionIcon ?? Icons.refresh, size: 18),
                        label: Text(actionLabel!),
                      ),
                    ],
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

/// Slow opacity pulse for skeleton placeholders. One controller per skeleton
/// list, not per row.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final Animation<double> _opacity = Tween<double>(
    begin: 0.45,
    end: 1,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    _ctrl.repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Respect "remove animations" accessibility setting.
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return FadeTransition(opacity: _opacity, child: widget.child);
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = Radii.sm,
    this.circle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final color = ChatColors.of(context).subtle;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Placeholder rows shaped like chat list tiles.
class ChatListSkeleton extends StatelessWidget {
  const ChatListSkeleton({super.key, this.rows = 9, this.semanticLabel});

  final int rows;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      liveRegion: true,
      child: ExcludeSemantics(
        child: SkeletonPulse(
          child: ListView.builder(
            physics: const NeverScrollableScrollPhysics(),
            itemCount: rows,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Insets.lg,
                vertical: Insets.md,
              ),
              child: Row(
                children: [
                  const SkeletonBox(width: 44, height: 44, circle: true),
                  const SizedBox(width: Insets.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FractionallySizedBox(
                          widthFactor: 0.45 + (i % 3) * 0.12,
                          child: const SkeletonBox(height: 12),
                        ),
                        const SizedBox(height: Insets.sm),
                        FractionallySizedBox(
                          widthFactor: 0.7 + (i % 2) * 0.15,
                          child: const SkeletonBox(height: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Placeholder bubbles while a conversation loads.
class MessageListSkeleton extends StatelessWidget {
  const MessageListSkeleton({super.key, this.semanticLabel});

  final String? semanticLabel;

  static const _rows = [
    (false, 0.55, 44.0),
    (false, 0.4, 36.0),
    (true, 0.5, 44.0),
    (false, 0.65, 60.0),
    (true, 0.35, 36.0),
    (true, 0.6, 52.0),
    (false, 0.45, 36.0),
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      liveRegion: true,
      child: ExcludeSemantics(
        child: SkeletonPulse(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth.clamp(0.0, 560.0);
              return ListView(
                reverse: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(Insets.md),
                children: [
                  for (final (out, factor, height) in _rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Insets.xs),
                      child: Align(
                        alignment: out
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: SkeletonBox(
                          width: maxW * factor,
                          height: height,
                          radius: Radii.lg,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Confirmation dialog for destructive or hard-to-undo actions.
/// Returns true only when the user explicitly confirms.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
  IconData? icon,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return AlertDialog(
        icon: icon != null
            ? Icon(icon, color: destructive ? scheme.error : scheme.primary)
            : null,
        title: Text(title),
        content: message != null ? Text(message) : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
