import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:noemt_m3e/noemt_m3e.dart';

import '../../theme.dart';

/// Centered icon + title + explanation + optional action, used for empty and
/// error states. Scrollable so it never overflows at large text scales, and
/// so it can sit inside a [RefreshIndicator].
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

  /// Kept for call sites; the action is a plain text button.
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ChatColors.of(context);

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
                constraints: const BoxConstraints(maxWidth: 320),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: M3eShapeAvatar(
                        spec: isError ? M3eShapeSpec.sunny : M3eShapeSpec.cookie9,
                        size: 88,
                        background: isError
                            ? theme.colorScheme.errorContainer
                            : theme.colorScheme.secondaryContainer,
                        child: Icon(
                          icon,
                          size: 36,
                          color: isError
                              ? theme.colorScheme.onErrorContainer
                              : theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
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
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                    if (actionLabel != null && onAction != null) ...[
                      const SizedBox(height: Insets.lg),
                      FilledButton(
                        onPressed: onAction,
                        child: Text(actionLabel!),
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

/// A quiet, static placeholder block.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = Radii.xs,
    this.circle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: ChatColors.of(context).surface,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Placeholder rows shaped like chat list rows.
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
        child: ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: Insets.sm),
          itemCount: rows,
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Insets.lg,
              vertical: Insets.md - 2,
            ),
            child: Row(
              children: [
                const SkeletonBox(width: 48, height: 48, circle: true),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FractionallySizedBox(
                        widthFactor: 0.4 + (i % 3) * 0.12,
                        child: const SkeletonBox(height: 12),
                      ),
                      const SizedBox(height: Insets.sm),
                      FractionallySizedBox(
                        widthFactor: 0.6 + (i % 2) * 0.2,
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
    );
  }
}

/// Placeholder bubbles while a conversation loads.
class MessageListSkeleton extends StatelessWidget {
  const MessageListSkeleton({super.key, this.semanticLabel});

  final String? semanticLabel;

  static const _rows = [
    (false, 0.55, 40.0),
    (false, 0.4, 40.0),
    (true, 0.5, 40.0),
    (false, 0.65, 58.0),
    (true, 0.35, 40.0),
    (true, 0.6, 58.0),
    (false, 0.45, 40.0),
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      liveRegion: true,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth.clamp(0.0, 560.0);
            return ListView(
              reverse: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(Insets.lg),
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
    );
  }
}

/// Three softly pulsing dots, the "someone is typing" signal. Only animates
/// while it is on screen; static when the platform asks for reduced motion.
class TypingDots extends StatefulWidget {
  const TypingDots({super.key, required this.color, this.size = 5});

  final Color color;
  final double size;

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final s = widget.size;
    return ExcludeSemantics(
      child: SizedBox(
        width: s * 3 + s * 0.8 * 2,
        height: s * 2.2,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(
                      alpha: still
                          ? 0.8
                          : 0.45 +
                                0.55 *
                                    math.max(
                                      0,
                                      math.sin(
                                        (_ctrl.value - i * 0.16) * 2 * math.pi,
                                      ),
                                    ),
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plain sentence-case heading for a group of rows ("Pinned", "Account").
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key, this.padding, this.trailing});

  final String text;
  final EdgeInsetsGeometry? padding;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding:
          padding ??
          const EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg, Insets.xs),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: ChatColors.of(context).muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            ?trailing,
          ],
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
        title: Text(title),
        content: message != null ? Text(message) : null,
        actionsPadding: const EdgeInsets.fromLTRB(
          Insets.lg,
          0,
          Insets.lg,
          Insets.lg,
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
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
