import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'profile_page.dart';
import 'services.dart';
import 'ui.dart';

class FeedPage extends StatefulWidget {
  final bool active;
  final List<Map<String, dynamic>>? videos;
  final int initialIndex;
  const FeedPage({super.key, this.active = true, this.videos, this.initialIndex = 0});

  @override
  State<FeedPage> createState() => FeedPageState();
}

class FeedPageState extends State<FeedPage> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;
  late final PageController pc = PageController(initialPage: widget.initialIndex);
  int page = 0;

  @override
  void initState() {
    super.initState();
    page = widget.initialIndex;
    if (widget.videos != null) {
      items = List.of(widget.videos!);
      loading = false;
    } else {
      load();
    }
  }

  @override
  void dispose() {
    pc.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final q = await FirebaseFirestore.instance
          .collection('videos')
          .orderBy('createdAt', descending: true)
          .limit(40)
          .get();
      items = q.docs.map((d) => {...d.data(), 'id': d.id}).toList();
      page = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (pc.hasClients) pc.jumpToPage(0);
      });
    } catch (e) {
      error = describeError(e);
    }
    if (mounted) setState(() => loading = false);
  }

  Widget _msg(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center),
            if (widget.videos == null) ...[
              const SizedBox(height: 12),
              FilledButton(onPressed: load, child: const Text('تحديث')),
            ],
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return _msg('تعذر تحميل الفيديوهات\n$error');
    if (items.isEmpty) return _msg('ما كو فيديوهات للآن.\nكن أول واحد ينشر!');
    return Stack(children: [
      PageView.builder(
        scrollDirection: Axis.vertical,
        controller: pc,
        itemCount: items.length,
        onPageChanged: (i) => setState(() => page = i),
        itemBuilder: (c, i) => VideoPage(
          key: ValueKey(items[i]['id']),
          video: items[i],
          active: widget.active && i == page,
          onDeleted: () {
            final id = items[i]['id'];
            setState(() => items.removeWhere((v) => v['id'] == id));
          },
        ),
      ),
      if (widget.videos == null)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const SizedBox(width: 48),
                const Text('Vodozo',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 8)])),
                IconButton(icon: const Icon(Icons.refresh), onPressed: load),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class VideoPage extends StatefulWidget {
  final Map<String, dynamic> video;
  final bool active;
  final VoidCallback? onDeleted;
  const VideoPage({super.key, required this.video, required this.active, this.onDeleted});

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  VideoPlayerController? c;
  bool failed = false;
  bool paused = false;
  bool liked = false;
  int likes = 0;
  int comments = 0;

  String get id => widget.video['id'] as String;
  bool get mine => widget.video['uid'] == myUid;

  DocumentReference<Map<String, dynamic>> get ref =>
      FirebaseFirestore.instance.collection('videos').doc(id);

  @override
  void initState() {
    super.initState();
    likes = asInt(widget.video['likeCount']);
    comments = asInt(widget.video['commentCount']);
    _checkLiked();
    if (widget.active) _init();
  }

  @override
  void didUpdateWidget(covariant VideoPage old) {
    super.didUpdateWidget(old);
    if (widget.active != old.active) {
      if (widget.active) {
        _init();
      } else {
        c?.pause();
      }
    }
  }

  @override
  void dispose() {
    c?.dispose();
    super.dispose();
  }

  Future<void> _checkLiked() async {
    try {
      final d = await ref.collection('likes').doc(myUid).get();
      if (mounted) setState(() => liked = d.exists);
    } catch (_) {}
  }

  Future<void> _init() async {
    if (c != null) {
      paused = false;
      c!.play();
      if (mounted) setState(() {});
      return;
    }
    try {
      final ctl = VideoPlayerController.networkUrl(Uri.parse(widget.video['videoUrl'] as String));
      c = ctl;
      await ctl.initialize();
      await ctl.setLooping(true);
      if (!mounted) return;
      if (widget.active) ctl.play();
      setState(() {});
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void _togglePlay() {
    final ctl = c;
    if (ctl == null || !ctl.value.isInitialized) return;
    setState(() {
      if (ctl.value.isPlaying) {
        ctl.pause();
        paused = true;
      } else {
        ctl.play();
        paused = false;
      }
    });
  }

  Future<void> _toggleLike() async {
    final lref = ref.collection('likes').doc(myUid);
    final was = liked;
    setState(() {
      liked = !was;
      likes += was ? -1 : 1;
    });
    try {
      final b = FirebaseFirestore.instance.batch();
      if (was) {
        b.delete(lref);
        b.update(ref, {'likeCount': FieldValue.increment(-1)});
      } else {
        b.set(lref, {'at': FieldValue.serverTimestamp()});
        b.update(ref, {'likeCount': FieldValue.increment(1)});
      }
      await b.commit();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        liked = was;
        likes += was ? 1 : -1;
      });
      toast(context, describeError(e));
    }
  }

  Future<void> _openProfile() async {
    c?.pause();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProfilePage(uid: widget.video['uid'] as String, isTab: false)),
    );
    if (mounted && widget.active && !paused) c?.play();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الفيديو؟'),
        content: const Text('راح يندحف من حسابك ومن الصفحة الرئيسية.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.delete();
      widget.onDeleted?.call();
    } catch (e) {
      if (mounted) toast(context, describeError(e));
    }
  }

  Widget _action(IconData icon, String label, VoidCallback onTap, {Color color = Colors.white}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [
          Icon(icon, size: 34, color: color, shadows: const [Shadow(blurRadius: 8)]),
          if (label.isNotEmpty)
            Text(label, style: const TextStyle(fontSize: 12, shadows: [Shadow(blurRadius: 6)])),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.video;
    final ctl = c;
    final ready = ctl != null && ctl.value.isInitialized;
    final caption = (v['caption'] ?? '').toString();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlay,
      onDoubleTap: () {
        if (!liked) _toggleLike();
      },
      child: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Colors.black),
        if (!ready)
          Image.network(
            thumbOf((v['videoUrl'] ?? '').toString()),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        if (ready)
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: ctl.value.size.width,
              height: ctl.value.size.height,
              child: VideoPlayer(ctl),
            ),
          ),
        if (!ready && !failed && widget.active) const Center(child: CircularProgressIndicator()),
        if (failed) const Center(child: Text('تعذر تشغيل الفيديو')),
        if (paused && ready)
          const Center(child: Icon(Icons.play_arrow_rounded, size: 90, color: Colors.white70)),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              height: 260,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 10,
          bottom: 40,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            GestureDetector(
              onTap: _openProfile,
              child: Avatar(
                url: (v['photoUrl'] ?? '').toString(),
                name: (v['displayName'] ?? v['username'] ?? '').toString(),
                radius: 24,
              ),
            ),
            const SizedBox(height: 10),
            _action(Icons.favorite, fmtCount(likes), _toggleLike, color: liked ? Colors.redAccent : Colors.white),
            _action(Icons.chat_bubble, fmtCount(comments), () {
              showComments(context, id, () => setState(() => comments++));
            }),
            _action(Icons.share, 'نسخ', () {
              Clipboard.setData(ClipboardData(text: (v['videoUrl'] ?? '').toString()));
              toast(context, 'تم نسخ رابط الفيديو');
            }),
            if (mine) _action(Icons.delete_outline, '', _delete),
          ]),
        ),
        Positioned(
          left: 16,
          right: 80,
          bottom: 22,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            GestureDetector(
              onTap: _openProfile,
              child: Text('@${v['username'] ?? ''}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 6)])),
            ),
            if (caption.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(caption, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(shadows: [Shadow(blurRadius: 6)])),
            ],
          ]),
        ),
        if (ready)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: VideoProgressIndicator(
              ctl,
              allowScrubbing: false,
              padding: EdgeInsets.zero,
              colors: const VideoProgressColors(playedColor: kMint, backgroundColor: Colors.white24),
            ),
          ),
      ]),
    );
  }
}

void showComments(BuildContext context, String videoId, VoidCallback onAdded) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: kCard,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _CommentsSheet(videoId: videoId, onAdded: onAdded),
    ),
  );
}

class _CommentsSheet extends StatefulWidget {
  final String videoId;
  final VoidCallback onAdded;
  const _CommentsSheet({required this.videoId, required this.onAdded});

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  final ctl = TextEditingController();
  bool sending = false;

  Future<void> send() async {
    final t = ctl.text.trim();
    if (t.isEmpty || sending) return;
    setState(() => sending = true);
    final m = me.value ?? {};
    final vref = FirebaseFirestore.instance.collection('videos').doc(widget.videoId);
    try {
      final b = FirebaseFirestore.instance.batch();
      b.set(vref.collection('comments').doc(), {
        'uid': myUid,
        'username': m['username'] ?? '',
        'displayName': m['displayName'] ?? '',
        'photoUrl': m['photoUrl'] ?? '',
        'text': t,
        'createdAt': FieldValue.serverTimestamp(),
      });
      b.update(vref, {'commentCount': FieldValue.increment(1)});
      await b.commit();
      ctl.clear();
      widget.onAdded();
    } catch (e) {
      if (mounted) toast(context, describeError(e));
    }
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 460,
      child: Column(children: [
        const SizedBox(height: 12),
        const Text('التعليقات', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const Divider(),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('videos')
                .doc(widget.videoId)
                .collection('comments')
                .orderBy('createdAt', descending: true)
                .limit(100)
                .snapshots(),
            builder: (c, snap) {
              if (snap.hasError) return Center(child: Text(describeError(snap.error!)));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = snap.data!.docs;
              if (docs.isEmpty) return const Center(child: Text('ما كو تعليقات، اكتب أول تعليق'));
              return ListView.builder(
                itemCount: docs.length,
                itemBuilder: (c, i) {
                  final d = docs[i].data();
                  return ListTile(
                    leading: Avatar(
                      url: (d['photoUrl'] ?? '').toString(),
                      name: (d['displayName'] ?? d['username'] ?? '').toString(),
                    ),
                    title: Text('@${d['username'] ?? ''}',
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 13, color: Colors.white70)),
                    subtitle: Text((d['text'] ?? '').toString(), style: const TextStyle(color: Colors.white)),
                  );
                },
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: ctl,
                maxLength: 300,
                onSubmitted: (_) => send(),
                decoration: InputDecoration(
                  hintText: 'اكتب تعليق...',
                  counterText: '',
                  isDense: true,
                  filled: true,
                  fillColor: kBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
            IconButton(
              icon: sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send, color: kMint),
              onPressed: send,
            ),
          ]),
        ),
      ]),
    );
  }
}
