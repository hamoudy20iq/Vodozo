import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'feed_page.dart';
import 'inbox_page.dart';
import 'services.dart';
import 'ui.dart';

class ProfilePage extends StatefulWidget {
  final String uid;
  final bool isTab;
  const ProfilePage({super.key, required this.uid, this.isTab = false});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<Map<String, dynamic>> videos = [];
  bool loading = true;
  String? error;

  bool get mine => widget.uid == myUid;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final q = await FirebaseFirestore.instance
          .collection('videos')
          .where('uid', isEqualTo: widget.uid)
          .get();
      final list = q.docs.map((d) => {...d.data(), 'id': d.id}).toList()
        ..sort((a, b) => tsMillis(b['createdAt']).compareTo(tsMillis(a['createdAt'])));
      if (mounted) {
        setState(() {
          videos = list;
          loading = false;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = describeError(e);
        });
      }
    }
  }

  void openViewer(int i) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ViewerPage(videos: videos, index: i)),
    ).then((_) => load());
  }

  @override
  Widget build(BuildContext context) {
    final totalLikes = videos.fold<int>(0, (s, v) => s + asInt(v['likeCount']));
    return Scaffold(
      appBar: widget.isTab ? null : AppBar(),
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('users').doc(widget.uid).snapshots(),
          builder: (c, snap) {
            final u = snap.data?.data();
            if (u == null) {
              return Center(
                child: snap.hasError
                    ? Text(describeError(snap.error!))
                    : snap.connectionState == ConnectionState.waiting
                        ? const CircularProgressIndicator()
                        : const Text('المستخدم غير موجود'),
              );
            }
            final name = (u['displayName'] ?? '').toString();
            final bio = (u['bio'] ?? '').toString();
            return RefreshIndicator(
              onRefresh: load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [
                        Avatar(url: (u['photoUrl'] ?? '').toString(), name: name, radius: 48),
                        const SizedBox(height: 10),
                        Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        Text('@${u['username'] ?? ''}',
                            textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white60)),
                        if (bio.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(bio, textAlign: TextAlign.center),
                        ],
                        const SizedBox(height: 14),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          _stat('${videos.length}', 'فيديو'),
                          const SizedBox(width: 40),
                          _stat(fmtCount(totalLikes), 'إعجاب'),
                        ]),
                        const SizedBox(height: 14),
                        if (mine)
                          Row(children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.push(
                                    context, MaterialPageRoute(builder: (_) => const EditProfilePage())),
                                child: const Text('تعديل الملف'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert),
                              onSelected: (v) {
                                if (v == 'about') {
                                  Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutPage()));
                                } else if (v == 'out') {
                                  logout();
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'about', child: Text('حول التطبيق')),
                                PopupMenuItem(value: 'out', child: Text('تسجيل الخروج')),
                              ],
                            ),
                          ])
                        else
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatPage(
                                    otherUid: widget.uid,
                                    otherName: name,
                                    otherPhoto: (u['photoUrl'] ?? '').toString(),
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.chat_bubble_outline),
                              label: const Text('مراسلة'),
                            ),
                          ),
                      ]),
                    ),
                  ),
                  if (loading)
                    const SliverToBoxAdapter(
                        child: Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())))
                  else if (error != null)
                    SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(24), child: Text(error!, textAlign: TextAlign.center)))
                  else if (videos.isEmpty)
                    SliverToBoxAdapter(
                        child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Center(child: Text(mine ? 'ما نشرت شي بعد' : 'ما كو فيديوهات'))))
                  else
                    SliverGrid(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 2,
                        crossAxisSpacing: 2,
                        childAspectRatio: .62,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (c, i) {
                          final v = videos[i];
                          return GestureDetector(
                            onTap: () => openViewer(i),
                            child: Stack(fit: StackFit.expand, children: [
                              Container(color: kCard),
                              Image.network(
                                thumbOf((v['videoUrl'] ?? '').toString()),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(Icons.play_circle_outline),
                              ),
                              Positioned(
                                left: 6,
                                bottom: 4,
                                child: Row(children: [
                                  const Icon(Icons.favorite, size: 14, color: Colors.white),
                                  const SizedBox(width: 3),
                                  Text(fmtCount(asInt(v['likeCount'])),
                                      style: const TextStyle(fontSize: 12, shadows: [Shadow(blurRadius: 4)])),
                                ]),
                              ),
                            ]),
                          );
                        },
                        childCount: videos.length,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _stat(String n, String label) => Column(children: [
        Text(n, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
      ]);
}

class ViewerPage extends StatelessWidget {
  final List<Map<String, dynamic>> videos;
  final int index;
  const ViewerPage({super.key, required this.videos, required this.index});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        FeedPage(videos: videos, initialIndex: index),
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: IconButton(
              icon: const Icon(Icons.arrow_forward, shadows: [Shadow(blurRadius: 8)]),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
      ]),
    );
  }
}

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final TextEditingController name = TextEditingController(text: (me.value?['displayName'] ?? '').toString());
  late final TextEditingController bio = TextEditingController(text: (me.value?['bio'] ?? '').toString());
  String photo = (me.value?['photoUrl'] ?? '').toString();
  bool busy = false;
  String? err;

  Future<void> pickPhoto() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
      if (x == null) return;
      setState(() {
        busy = true;
        err = null;
      });
      final url = await uploadToCloudinary(x.path, video: false);
      if (mounted) setState(() => photo = url);
    } catch (e) {
      if (mounted) setState(() => err = describeError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty) {
      setState(() => err = 'الاسم مطلوب');
      return;
    }
    setState(() {
      busy = true;
      err = null;
    });
    try {
      await FirebaseFirestore.instance.collection('users').doc(myUid).update({
        'displayName': name.text.trim(),
        'bio': bio.text.trim(),
        'photoUrl': photo,
      });
      if (mounted) Navigator.pop(context);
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
    return Scaffold(
      appBar: AppBar(title: const Text('تعديل الملف')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Center(
          child: GestureDetector(
            onTap: busy ? null : pickPhoto,
            child: Stack(children: [
              Avatar(url: photo, name: name.text, radius: 52),
              Positioned(
                bottom: 0,
                right: 0,
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: kMint,
                  child: busy
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                      : const Icon(Icons.camera_alt, size: 16, color: Colors.black),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: name,
          maxLength: 30,
          decoration: _dec('الاسم الظاهر'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: bio,
          maxLength: 120,
          maxLines: 3,
          decoration: _dec('نبذة عنك'),
        ),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 16),
        FilledButton(onPressed: busy ? null : save, child: const Text('حفظ')),
      ]),
    );
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: kCard,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      );
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حول')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const SizedBox(height: 16),
        const Center(child: VodozoLogo(size: 96)),
        const SizedBox(height: 12),
        const Center(child: Text('Vodozo', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
        const Center(child: Text('الإصدار 2.0.0', style: TextStyle(color: Colors.white54))),
        const SizedBox(height: 28),
        Card(
          color: kCard,
          child: ListTile(
            leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFFE040FB)),
            title: const Text('@h6v_l', textDirection: TextDirection.ltr, textAlign: TextAlign.right),
            subtitle: const Text('تابعني على إنستغرام'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => launchUrl(Uri.parse('https://www.instagram.com/h6v_l/'), mode: LaunchMode.externalApplication),
          ),
        ),
        const SizedBox(height: 28),
        const Center(
          child: Text('جميع الحقوق محفوظة لدى ابوعوض الحجي',
              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}
