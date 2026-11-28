import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'profile_page.dart';
import 'services.dart';
import 'ui.dart';

class InboxPage extends StatelessWidget {
  const InboxPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الرسائل'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'بحث عن مستخدم',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UserSearchPage())),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('chats').where('members', arrayContains: myUid).snapshots(),
        builder: (c, snap) {
          if (snap.hasError) return Center(child: Text(describeError(snap.error!)));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = List.of(snap.data!.docs)
            ..sort((a, b) => tsMillis(b.data()['lastAt']).compareTo(tsMillis(a.data()['lastAt'])));
          if (docs.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('ما عندك محادثات.\nاضغط على البحث وابحث عن اسم مستخدم حتى تراسله.',
                    textAlign: TextAlign.center),
              ),
            );
          }
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (c, i) {
              final d = docs[i].data();
              final members = List<String>.from(d['members'] ?? const []);
              final other = members.firstWhere((m) => m != myUid, orElse: () => myUid);
              final names = Map<String, dynamic>.from(d['names'] ?? const {});
              final photos = Map<String, dynamic>.from(d['photos'] ?? const {});
              final name = (names[other] ?? 'مستخدم').toString();
              final photo = (photos[other] ?? '').toString();
              return ListTile(
                leading: Avatar(url: photo, name: name, radius: 24),
                title: Text(name),
                subtitle: Text((d['lastMessage'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ChatPage(otherUid: other, otherName: name, otherPhoto: photo)),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  final String otherUid;
  final String otherName;
  final String otherPhoto;
  const ChatPage({super.key, required this.otherUid, required this.otherName, required this.otherPhoto});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final ctl = TextEditingController();
  late final String cid = chatIdOf(myUid, widget.otherUid);

  Future<void> send() async {
    final t = ctl.text.trim();
    if (t.isEmpty) return;
    ctl.clear();
    final m = me.value ?? {};
    final db = FirebaseFirestore.instance;
    final cref = db.collection('chats').doc(cid);
    final b = db.batch();
    b.set(
      cref,
      {
        'members': [myUid, widget.otherUid],
        'names': {myUid: m['displayName'] ?? '', widget.otherUid: widget.otherName},
        'photos': {myUid: m['photoUrl'] ?? '', widget.otherUid: widget.otherPhoto},
        'lastMessage': t,
        'lastAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    b.set(cref.collection('messages').doc(), {
      'from': myUid,
      'text': t,
      'createdAt': FieldValue.serverTimestamp(),
    });
    try {
      await b.commit();
    } catch (e) {
      if (!mounted) return;
      ctl.text = t;
      toast(context, describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ProfilePage(uid: widget.otherUid, isTab: false)),
          ),
          child: Row(children: [
            Avatar(url: widget.otherPhoto, name: widget.otherName, radius: 16),
            const SizedBox(width: 10),
            Flexible(child: Text(widget.otherName, overflow: TextOverflow.ellipsis)),
          ]),
        ),
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('chats')
                .doc(cid)
                .collection('messages')
                .orderBy('createdAt', descending: true)
                .limit(100)
                .snapshots(),
            builder: (c, snap) {
              if (snap.hasError || (snap.hasData && snap.data!.docs.isEmpty)) {
                return const Center(child: Text('ابدأ المحادثة، اكتب أول رسالة'));
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = snap.data!.docs;
              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: docs.length,
                itemBuilder: (c, i) {
                  final d = docs[i].data();
                  final isMine = d['from'] == myUid;
                  return Align(
                    alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
                      decoration: BoxDecoration(
                        color: isMine ? kViolet : kCard,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text((d['text'] ?? '').toString()),
                    ),
                  );
                },
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: ctl,
                  maxLength: 1000,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: 'اكتب رسالة...',
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: kCard,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.send, color: kMint), onPressed: send),
            ]),
          ),
        ),
      ]),
    );
  }
}

class UserSearchPage extends StatefulWidget {
  const UserSearchPage({super.key});

  @override
  State<UserSearchPage> createState() => _UserSearchPageState();
}

class _UserSearchPageState extends State<UserSearchPage> {
  List<Map<String, dynamic>> results = [];
  bool loading = false;
  String? err;
  Timer? deb;

  @override
  void dispose() {
    deb?.cancel();
    super.dispose();
  }

  void onChanged(String v) {
    deb?.cancel();
    final q = v.trim().toLowerCase().replaceAll('@', '');
    if (q.isEmpty) {
      setState(() => results = []);
      return;
    }
    deb = Timer(const Duration(milliseconds: 400), () => search(q));
  }

  Future<void> search(String q) async {
    setState(() {
      loading = true;
      err = null;
    });
    try {
      final r = await FirebaseFirestore.instance
          .collection('users')
          .where('usernameLower', isGreaterThanOrEqualTo: q)
          .where('usernameLower', isLessThan: '$q')
          .limit(20)
          .get();
      final list = r.docs.map((d) => {...d.data(), 'uid': d.id}).where((u) => u['uid'] != myUid).toList();
      if (mounted) setState(() => results = list);
    } catch (e) {
      if (mounted) setState(() => err = describeError(e));
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          onChanged: onChanged,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: 'ابحث باسم المستخدم', border: InputBorder.none),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err != null
              ? Center(child: Text(err!))
              : ListView.builder(
                  itemCount: results.length,
                  itemBuilder: (c, i) {
                    final u = results[i];
                    final name = (u['displayName'] ?? '').toString();
                    return ListTile(
                      leading: Avatar(url: (u['photoUrl'] ?? '').toString(), name: name, radius: 22),
                      title: Text(name),
                      subtitle: Text('@${u['username'] ?? ''}', textDirection: TextDirection.ltr, textAlign: TextAlign.right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ProfilePage(uid: u['uid'] as String, isTab: false)),
                      ),
                    );
                  },
                ),
    );
  }
}
