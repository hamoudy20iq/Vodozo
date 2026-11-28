import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'auth_page.dart';
import 'config.dart';
import 'feed_page.dart';
import 'firebase_options.dart';
import 'inbox_page.dart';
import 'post_page.dart';
import 'profile_page.dart';
import 'ui.dart';

String? bootError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kFirebaseOk) {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    } catch (e) {
      bootError = '$e';
    }
  }
  runApp(const VodozoApp());
}

class VodozoApp extends StatelessWidget {
  const VodozoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vodozo',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(primary: kViolet, secondary: kMint, surface: kCard),
        appBarTheme: const AppBarTheme(backgroundColor: kBg, surfaceTintColor: Colors.transparent),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: kCard,
          indicatorColor: kViolet,
        ),
      ),
      home: (!kFirebaseOk || bootError != null) ? SetupScreen(error: bootError) : const AuthGate(),
    );
  }
}

class SetupScreen extends StatelessWidget {
  final String? error;
  const SetupScreen({super.key, this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const VodozoLogo(size: 72),
              const SizedBox(height: 16),
              const Text('Firebase مو مضبوط', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const Text(
                'ارفع ملف google-services.json إلى مجلد config بالمستودع على GitHub، ثم أعد البناء.\n'
                'الخطوات كاملة بملف SETUP.md.',
                textAlign: TextAlign.center,
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (c, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.data == null) return const AuthPage();
        return Shell(key: ValueKey(snap.data!.uid));
      },
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int sel = 0; // 0 رئيسية، 1 نشر، 2 رسائل، 3 حسابي
  int profileGen = 0; // يزيد بعد النشر حتى يتحدّث الملف الشخصي
  StreamSubscription? sub;
  bool creating = false;

  @override
  void initState() {
    super.initState();
    final u = FirebaseAuth.instance.currentUser!;
    final ref = FirebaseFirestore.instance.collection('users').doc(u.uid);
    sub = ref.snapshots().listen((s) async {
      if (s.exists) {
        me.value = {...s.data()!, 'uid': u.uid};
      } else if (!creating) {
        creating = true;
        final username = (u.email ?? 'user@').split('@').first;
        try {
          await ref.set({
            'username': username,
            'usernameLower': username.toLowerCase(),
            'displayName': pendingDisplayName ?? username,
            'bio': '',
            'photoUrl': '',
            'createdAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {
          creating = false;
        }
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  Future<void> openPost() async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const PostPage()));
    if (ok == true && mounted) {
      toast(context, 'تم نشر الفيديو');
      setState(() {
        profileGen++;
        sel = 3;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final stackIndex = sel == 0 ? 0 : (sel == 2 ? 1 : 2);
    return Scaffold(
      body: IndexedStack(index: stackIndex, children: [
        FeedPage(active: sel == 0),
        const InboxPage(),
        ProfilePage(key: ValueKey('me$profileGen'), uid: myUid, isTab: true),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: sel,
        onDestinationSelected: (i) {
          if (i == 1) {
            openPost();
          } else {
            setState(() => sel = i);
          }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.add_circle, color: kMint, size: 34), label: 'نشر'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_rounded), label: 'الرسائل'),
          NavigationDestination(icon: Icon(Icons.person_rounded), label: 'حسابي'),
        ],
      ),
    );
  }
}
