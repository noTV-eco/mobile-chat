import 'package:material_ui/material_ui.dart';

/// Flat message bubble outline: 12 dp corners, tightened to 4 dp on the
/// sender's side where bubbles of one run meet and on the lower corner of the
/// last bubble of a run. No tail, so nothing needs reserved space.
@immutable
class BubbleBorder extends OutlinedBorder {
  const BubbleBorder({
    required this.outgoing,
    this.tail = true,
    this.joinTop = false,
    this.joinBottom = false,
    this.radius = 12,
    this.joinedRadius = 4,
    this.tailRadius = 4,
    super.side,
  });

  final bool outgoing;

  /// Last bubble of a run: the sender's lower corner is tight.
  final bool tail;
  final bool joinTop;
  final bool joinBottom;
  final double radius;
  final double joinedRadius;
  final double tailRadius;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  /// Corner radius on the sender's side, top and bottom.
  (double, double) get senderRadii => (
    joinTop ? joinedRadius : radius,
    tail ? tailRadius : (joinBottom ? joinedRadius : radius),
  );

  RRect _rrect(Rect rect) {
    final maxR = rect.shortestSide / 2;
    Radius r(double v) => Radius.circular(v.clamp(0.0, maxR));
    final (top, bottom) = senderRadii;
    return outgoing
        ? RRect.fromRectAndCorners(
            rect,
            topLeft: r(radius),
            bottomLeft: r(radius),
            topRight: r(top),
            bottomRight: r(bottom),
          )
        : RRect.fromRectAndCorners(
            rect,
            topRight: r(radius),
            bottomRight: r(radius),
            topLeft: r(top),
            bottomLeft: r(bottom),
          );
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_rrect(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_rrect(rect).deflate(side.strokeInset));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawRRect(
      _rrect(rect).inflate(side.strokeOffset / 2),
      side.toPaint(),
    );
  }

  @override
  BubbleBorder copyWith({BorderSide? side}) => BubbleBorder(
    outgoing: outgoing,
    tail: tail,
    joinTop: joinTop,
    joinBottom: joinBottom,
    radius: radius,
    joinedRadius: joinedRadius,
    tailRadius: tailRadius,
    side: side ?? this.side,
  );

  @override
  ShapeBorder scale(double t) => copyWith(side: side.scale(t));

  bool _sameGeometry(BubbleBorder o) =>
      o.outgoing == outgoing &&
      o.tail == tail &&
      o.joinTop == joinTop &&
      o.joinBottom == joinBottom &&
      o.radius == radius &&
      o.joinedRadius == joinedRadius &&
      o.tailRadius == tailRadius;

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is BubbleBorder && _sameGeometry(a)) {
      return copyWith(side: BorderSide.lerp(a.side, side, t));
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is BubbleBorder && _sameGeometry(b)) {
      return copyWith(side: BorderSide.lerp(side, b.side, t));
    }
    return super.lerpTo(b, t);
  }

  @override
  bool operator ==(Object other) =>
      other is BubbleBorder && _sameGeometry(other) && other.side == side;

  @override
  int get hashCode => Object.hash(
    outgoing,
    tail,
    joinTop,
    joinBottom,
    radius,
    joinedRadius,
    tailRadius,
    side,
  );
}

bool _isPictograph(int r) =>
    (r >= 0x1F000 && r <= 0x1FAFF) ||
    (r >= 0x2600 && r <= 0x27BF) ||
    (r >= 0x2300 && r <= 0x23FF) ||
    (r >= 0x2B00 && r <= 0x2BFF) ||
    (r >= 0x2190 && r <= 0x21FF) ||
    r == 0x00A9 ||
    r == 0x00AE ||
    r == 0x203C ||
    r == 0x2049 ||
    r == 0x2122 ||
    r == 0x2139 ||
    r == 0x3030 ||
    r == 0x303D ||
    r == 0x3297 ||
    r == 0x3299;

bool _isEmojiJoiner(int r) =>
    r == 0x200D || // zero-width joiner
    r == 0xFE0F || // emoji presentation selector
    r == 0x20E3 || // keycap
    (r >= 0xE0020 && r <= 0xE007F) || // tag sequences
    r == 0x20 ||
    r == 0x0A;

/// True for a message made of one to three emoji and nothing else; such
/// messages are shown large and without a bubble.
bool isJumboEmoji(String text) {
  final t = text.trim();
  if (t.isEmpty || t.characters.length > 3) return false;
  var pictographs = 0;
  for (final r in t.runes) {
    if (_isPictograph(r)) {
      pictographs++;
    } else if (!_isEmojiJoiner(r)) {
      return false;
    }
  }
  return pictographs > 0;
}
