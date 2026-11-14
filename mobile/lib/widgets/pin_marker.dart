import 'package:flutter/material.dart';

String timeAgo(DateTime? t) {
  if (t == null) return 'No location yet';
  final d = DateTime.now().difference(t.toLocal());
  if (d.inSeconds < 60) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} hr ago';
  return '${d.inDays} d ago';
}

/// Pin-shaped map marker: photo in a white pin, name + "x min ago" on the right.
/// The pin tip is at the bottom centre, so the Marker uses Alignment.topCenter.
class PinMarker extends StatelessWidget {
  final String name;
  final Widget avatar;
  final DateTime? lastSeen;
  final bool stale;

  const PinMarker({
    super.key,
    required this.name,
    required this.avatar,
    this.lastSeen,
    this.stale = false,
  });

  static const double pinSize = 56;
  static const double tail = 12;
  static const double width = 280;
  static const double height = pinSize + tail;

  @override
  Widget build(BuildContext context) {
    final halo = <Shadow>[
      for (final o in const [Offset(1, 1), Offset(-1, -1), Offset(1, -1), Offset(-1, 1)])
        Shadow(color: Colors.white, offset: o, blurRadius: 2),
    ];
    final photo = ClipOval(
      child: SizedBox(width: pinSize - 6, height: pinSize - 6, child: avatar),
    );

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: width / 2 - pinSize / 2,
            top: 0,
            child: SizedBox(
              width: pinSize,
              height: height,
              child: CustomPaint(
                painter: _PinPainter(),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: stale ? Opacity(opacity: 0.6, child: photo) : photo,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: width / 2 + pinSize / 2 + 6,
            top: 8,
            right: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                    shadows: halo,
                  ),
                ),
                Text(
                  timeAgo(lastSeen),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1A73E8),
                    shadows: halo,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final circle = Path()..addOval(Rect.fromCircle(center: Offset(r, r), radius: r));
    final tip = Path()
      ..moveTo(r - 10, r * 2 - 5)
      ..lineTo(r, size.height)
      ..lineTo(r + 10, r * 2 - 5)
      ..close();
    final pin = Path.combine(PathOperation.union, circle, tip);
    canvas.drawShadow(pin, Colors.black54, 3, true);
    canvas.drawPath(pin, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
