import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

const kViolet = Color(0xFF7C4DFF);
const kMint = Color(0xFF00E5B0);
const kBg = Color(0xFF0F0B1E);
const kCard = Color(0xFF1A1433);

/// بيانات المستخدم الحالي (من users/{uid})
final ValueNotifier<Map<String, dynamic>?> me = ValueNotifier(null);

/// الاسم الظاهر الذي كتبه المستخدم وقت التسجيل
String? pendingDisplayName;

String get myUid => FirebaseAuth.instance.currentUser!.uid;

Future<void> logout() async {
  me.value = null;
  await FirebaseAuth.instance.signOut();
}

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

int asInt(dynamic v) => v is num ? v.toInt() : 0;

String fmtCount(num n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return '$n';
}

class Avatar extends StatelessWidget {
  final String? url;
  final String name;
  final double radius;
  const Avatar({super.key, this.url, this.name = '', this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final has = url != null && url!.isNotEmpty;
    return CircleAvatar(
      radius: radius,
      backgroundColor: kViolet.withOpacity(.35),
      backgroundImage: has ? NetworkImage(url!) : null,
      child: has
          ? null
          : Text(
              name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase(),
              style: TextStyle(fontSize: radius * .8, fontWeight: FontWeight.bold),
            ),
    );
  }
}

class VodozoLogo extends StatelessWidget {
  final double size;
  const VodozoLogo({super.key, this.size = 80});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(w * .28)),
      Paint()
        ..shader = const LinearGradient(
          colors: [kViolet, kMint],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(rect),
    );
    final path = Path()
      ..moveTo(w * .27, w * .30)
      ..lineTo(w * .73, w * .30)
      ..lineTo(w * .50, w * .70)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .06
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(Offset(w * .5, w * .82), w * .045, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
