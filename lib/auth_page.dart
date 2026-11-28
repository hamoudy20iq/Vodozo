import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'services.dart';
import 'ui.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool signup = false;
  bool busy = false;
  bool hide = true;
  String? err;
  final user = TextEditingController();
  final name = TextEditingController();
  final pass = TextEditingController();

  Future<void> submit() async {
    final u = user.text.trim().toLowerCase();
    final p = pass.text;
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u)) {
      setState(() => err = 'اسم المستخدم: من 3 إلى 20 حرف إنجليزي أو رقم أو _');
      return;
    }
    if (signup && name.text.trim().isEmpty) {
      setState(() => err = 'اكتب اسمك الظاهر');
      return;
    }
    if (p.length < 6) {
      setState(() => err = 'كلمة المرور 6 أحرف على الأقل');
      return;
    }
    setState(() {
      busy = true;
      err = null;
    });
    final email = '$u@vodozo.app';
    try {
      if (signup) {
        pendingDisplayName = name.text.trim();
        await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: p);
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: p);
      }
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
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const VodozoLogo(size: 84),
              const SizedBox(height: 10),
              const Text('Vodozo', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(signup ? 'سوّي حسابك' : 'سجّل دخولك',
                  style: const TextStyle(color: Colors.white60)),
              const SizedBox(height: 24),
              if (signup) ...[
                _field(name, 'الاسم الظاهر', Icons.badge_outlined),
                const SizedBox(height: 12),
              ],
              _field(user, 'اسم المستخدم (إنجليزي)', Icons.alternate_email, ltr: true),
              const SizedBox(height: 12),
              _field(pass, 'كلمة المرور', Icons.lock_outline,
                  ltr: true,
                  obscure: hide,
                  suffix: IconButton(
                    icon: Icon(hide ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => hide = !hide),
                  )),
              if (err != null) ...[
                const SizedBox(height: 12),
                Text(err!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  onPressed: busy ? null : submit,
                  child: busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(signup ? 'إنشاء الحساب' : 'دخول', style: const TextStyle(fontSize: 16)),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                          signup = !signup;
                          err = null;
                        }),
                child: Text(signup ? 'عندي حساب، دخول' : 'ما عندي حساب، إنشاء حساب'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String hint, IconData icon,
      {bool ltr = false, bool obscure = false, Widget? suffix}) {
    return TextField(
      controller: c,
      obscureText: obscure,
      textDirection: ltr ? TextDirection.ltr : null,
      autocorrect: false,
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: kCard,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
    );
  }
}
