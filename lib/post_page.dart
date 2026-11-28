import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'config.dart';
import 'services.dart';
import 'ui.dart';

class PostPage extends StatefulWidget {
  const PostPage({super.key});

  @override
  State<PostPage> createState() => _PostPageState();
}

class _PostPageState extends State<PostPage> {
  XFile? file;
  VideoPlayerController? pv;
  final cap = TextEditingController();
  double progress = 0;
  bool busy = false;
  String? err;

  @override
  void dispose() {
    pv?.dispose();
    cap.dispose();
    super.dispose();
  }

  Future<void> pick(ImageSource s) async {
    try {
      final x = await ImagePicker().pickVideo(source: s, maxDuration: const Duration(seconds: 90));
      if (x == null) return;
      final ctl = VideoPlayerController.file(File(x.path));
      await ctl.initialize();
      await ctl.setLooping(true);
      await ctl.play();
      pv?.dispose();
      if (!mounted) return;
      setState(() {
        file = x;
        pv = ctl;
        err = null;
      });
    } catch (e) {
      if (mounted) setState(() => err = 'تعذر فتح الفيديو: $e');
    }
  }

  Future<void> publish() async {
    final x = file;
    if (x == null) return;
    if (!kCloudinaryOk) {
      setState(() => err = 'رفع الفيديو غير مضبوط. عدّل config/cloudinary.json بالمستودع ثم أعد البناء.');
      return;
    }
    final size = await File(x.path).length();
    if (size > 100 * 1024 * 1024) {
      setState(() => err = 'حجم الفيديو أكبر من 100MB، اختر فيديو أصغر');
      return;
    }
    pv?.pause();
    setState(() {
      busy = true;
      progress = 0;
      err = null;
    });
    try {
      final url = await uploadToCloudinary(x.path, video: true, onProgress: (p) {
        if (mounted) setState(() => progress = p);
      });
      final m = me.value ?? {};
      await FirebaseFirestore.instance.collection('videos').add({
        'uid': myUid,
        'username': m['username'] ?? '',
        'displayName': m['displayName'] ?? '',
        'photoUrl': m['photoUrl'] ?? '',
        'caption': cap.text.trim(),
        'videoUrl': url,
        'likeCount': 0,
        'commentCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          err = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctl = pv;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('فيديو جديد')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (ctl == null) ...[
              const SizedBox(height: 40),
              const Icon(Icons.video_library_rounded, size: 72, color: kViolet),
              const SizedBox(height: 12),
              const Text('اختر فيديو قصير (حد أقصى 90 ثانية و100MB)',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('من المعرض'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => pick(ImageSource.camera),
                icon: const Icon(Icons.videocam),
                label: const Text('تصوير الآن'),
              ),
            ] else ...[
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AspectRatio(aspectRatio: ctl.value.aspectRatio, child: VideoPlayer(ctl)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cap,
                enabled: !busy,
                maxLength: 150,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'اكتب وصف للفيديو...',
                  filled: true,
                  fillColor: kCard,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
              if (busy) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: progress == 0 || progress >= 1 ? null : progress, color: kMint),
                const SizedBox(height: 6),
                Text(progress >= 1 ? 'جاري الحفظ...' : 'جاري الرفع ${(progress * 100).toInt()}%',
                    textAlign: TextAlign.center),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: busy ? null : publish,
                icon: const Icon(Icons.cloud_upload),
                label: const Text('نشر'),
              ),
              TextButton(
                onPressed: busy ? null : () => pick(ImageSource.gallery),
                child: const Text('تغيير الفيديو'),
              ),
            ],
            if (err != null) ...[
              const SizedBox(height: 12),
              Text(err!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent)),
            ],
          ]),
        ),
      ),
    );
  }
}
