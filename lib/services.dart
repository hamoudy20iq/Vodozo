import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'config.dart';

/// رفع ملف (فيديو أو صورة) إلى Cloudinary وإرجاع الرابط
Future<String> uploadToCloudinary(
  String path, {
  required bool video,
  void Function(double)? onProgress,
}) async {
  if (!kCloudinaryOk) {
    throw 'Cloudinary غير مضبوط. عدّل ملف config/cloudinary.json ثم أعد البناء.';
  }
  final dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(minutes: 15),
    receiveTimeout: const Duration(minutes: 3),
  ));
  final form = FormData.fromMap({
    'upload_preset': kUploadPreset,
    'file': await MultipartFile.fromFile(path),
  });
  final r = await dio.post(
    'https://api.cloudinary.com/v1_1/$kCloudName/${video ? 'video' : 'image'}/upload',
    data: form,
    onSendProgress: (s, t) {
      if (t > 0) onProgress?.call(s / t);
    },
  );
  final url = (r.data is Map) ? r.data['secure_url'] : null;
  if (url is! String) throw 'ردّ Cloudinary غير متوقع';
  return url;
}

/// صورة مصغرة من رابط فيديو Cloudinary
String thumbOf(String url) {
  if (url.isEmpty) return '';
  final u = url.replaceFirst('/video/upload/', '/video/upload/so_0,w_360,h_640,c_fill/');
  return u.replaceFirst(RegExp(r'\.[A-Za-z0-9]+$'), '.jpg');
}

int tsMillis(dynamic v) => v is Timestamp ? v.millisecondsSinceEpoch : 0;

String chatIdOf(String a, String b) {
  final l = [a, b]..sort();
  return l.join('_');
}

String describeError(Object e) {
  if (e is DioException) {
    final d = e.response?.data;
    if (d is Map && d['error'] is Map && d['error']['message'] != null) {
      return 'Cloudinary: ${d['error']['message']}';
    }
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout) {
      return 'ما كو اتصال بالإنترنت';
    }
    return 'فشل الرفع (${e.response?.statusCode ?? e.type.name})';
  }
  if (e is FirebaseAuthException) return authMessage(e);
  if (e is FirebaseException) {
    if (e.code == 'permission-denied') {
      return 'ما عندك صلاحية. تأكد من قواعد Firestore (Rules).';
    }
    return e.message ?? e.code;
  }
  return '$e';
}

String authMessage(FirebaseAuthException e) {
  switch (e.code) {
    case 'email-already-in-use':
      return 'اسم المستخدم مأخوذ، جرّب غيره';
    case 'weak-password':
      return 'كلمة المرور ضعيفة (6 أحرف على الأقل)';
    case 'invalid-credential':
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-email':
      return 'اسم المستخدم أو كلمة المرور غلط';
    case 'network-request-failed':
      return 'ما كو اتصال بالإنترنت';
    case 'operation-not-allowed':
      return 'فعّل Email/Password من Authentication بموقع Firebase';
    case 'too-many-requests':
      return 'محاولات كثيرة، انتظر شوي وجرّب';
    default:
      return e.message ?? e.code;
  }
}
