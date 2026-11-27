import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'player_page.dart';

// ───────────────────────── الألوان ─────────────────────────
const kViolet = Color(0xFF7C4DFF);
const kMint = Color(0xFF00E5B0);
const kBg = Color(0xFF0F0B1E);
const kCard = Color(0xFF1A1433);

void main() => runApp(const VodozoApp());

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
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: kCard,
          indicatorColor: kViolet,
        ),
      ),
      home: const Shell(),
    );
  }
}

// ───────────────────────── الشعار ─────────────────────────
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
    // مثلث متجه للأسفل = حرف V + زر تشغيل + سهم تنزيل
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

// ───────────────────────── التنزيلات ─────────────────────────
enum DlStatus { running, done, failed }

class DownloadItem extends ChangeNotifier {
  DownloadItem(this.title, this.isAudio);
  final String title;
  final bool isAudio;
  double progress = 0;
  DlStatus status = DlStatus.running;
  String? path;
  String? error;

  void update({double? p, DlStatus? s, String? path, String? err}) {
    if (p != null) progress = p;
    if (s != null) status = s;
    if (path != null) this.path = path;
    if (err != null) error = err;
    notifyListeners();
  }
}

final downloads = ValueNotifier<List<DownloadItem>>([]);
final yt = YoutubeExplode();

String _safe(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();

Future<Directory> _dir() async {
  final base = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
  final d = Directory('${base.path}/Vodozo');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

bool isYoutube(String u) {
  final h = Uri.tryParse(u)?.host.toLowerCase() ?? '';
  return h.contains('youtube.com') || h.contains('youtu.be');
}

final _directRe = RegExp(r'\.(mp4|mp3|m4a|webm|mkv|mov|aac|wav|ogg)(\?.*)?$', caseSensitive: false);

Future<void> downloadYoutube(StreamInfo info, String title, bool audio) async {
  final item = DownloadItem(title, audio);
  downloads.value = [item, ...downloads.value];
  try {
    final dir = await _dir();
    final c = info.container.name;
    final ext = audio ? (c == 'webm' ? 'webm' : 'm4a') : c;
    final file = File('${dir.path}/${_safe(title)}.$ext');
    final total = info.size.totalBytes;
    var got = 0;
    final sink = file.openWrite();
    await for (final chunk in yt.videos.streamsClient.get(info)) {
      got += chunk.length;
      sink.add(chunk);
      item.update(p: total > 0 ? got / total : 0);
    }
    await sink.flush();
    await sink.close();
    item.update(p: 1, s: DlStatus.done, path: file.path);
  } catch (e) {
    item.update(s: DlStatus.failed, err: '$e');
  }
}

Future<void> downloadDirect(String url) async {
  final uri = Uri.parse(url);
  final name = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'file';
  final item = DownloadItem(name, RegExp(r'\.(mp3|m4a|aac|wav|ogg)$', caseSensitive: false).hasMatch(name));
  downloads.value = [item, ...downloads.value];
  try {
    final dir = await _dir();
    final path = '${dir.path}/${_safe(name)}';
    await Dio().download(url, path, onReceiveProgress: (r, t) {
      if (t > 0) item.update(p: r / t);
    });
    item.update(p: 1, s: DlStatus.done, path: path);
  } catch (e) {
    item.update(s: DlStatus.failed, err: '$e');
  }
}

// ───────────────────────── خادم Termux (yt-dlp) ─────────────────────────
const kServer = 'http://127.0.0.1:8765';

Future<void> downloadViaServer(String url, String title, bool audio) async {
  final item = DownloadItem(title, audio);
  downloads.value = [item, ...downloads.value];
  String? tmp;
  try {
    final dir = await _dir();
    tmp = '${dir.path}/.dl_${DateTime.now().millisecondsSinceEpoch}';
    final res = await Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(minutes: 30),
    )).download(
      '$kServer/get',
      tmp,
      queryParameters: {'url': url, 'audio': audio ? '1' : '0'},
      onReceiveProgress: (r, t) {
        if (t > 0) item.update(p: r / t);
      },
    );
    final raw = res.headers.value('x-filename');
    final name = _safe(raw != null ? Uri.decodeComponent(raw) : (audio ? 'audio.mp3' : 'video.mp4'));
    final finalPath = '${dir.path}/$name';
    await File(tmp).rename(finalPath);
    item.update(p: 1, s: DlStatus.done, path: finalPath);
  } catch (e) {
    if (tmp != null) {
      try {
        await File(tmp).delete();
      } catch (_) {}
    }
    item.update(s: DlStatus.failed, err: '$e');
  }
}

class ServerSheet extends StatefulWidget {
  final String url;
  final ScaffoldMessengerState messenger;
  const ServerSheet({super.key, required this.url, required this.messenger});

  @override
  State<ServerSheet> createState() => _ServerSheetState();
}

class _ServerSheetState extends State<ServerSheet> {
  late final Future<Map<String, dynamic>> future = _load();

  Future<Map<String, dynamic>> _load() async {
    final r = await Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 90),
    )).get('$kServer/info', queryParameters: {'url': widget.url});
    return Map<String, dynamic>.from(r.data as Map);
  }

  void _start(String title, bool audio) {
    Navigator.pop(context);
    downloadViaServer(widget.url, title, audio);
    widget.messenger.showSnackBar(const SnackBar(content: Text('بدأ التحضير — شوفه بقسم التنزيلات')));
  }

  String _err(Object e) {
    if (e is DioException) {
      if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
        return 'خادم Termux مو شغال.\nافتح Termux ونفّذ:\nbash ~/vodozo-server/start.sh';
      }
      final d = e.response?.data;
      if (d is Map && d['error'] != null) return '${d['error']}';
    }
    return '$e';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<Map<String, dynamic>>(
          future: future,
          builder: (c, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SizedBox(height: 140, child: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(_err(snap.error!), textAlign: TextAlign.center),
              );
            }
            final d = snap.data!;
            final title = (d['title'] ?? 'video').toString();
            final thumb = d['thumbnail']?.toString();
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (thumb != null && thumb.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      thumb,
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.videocam, color: kViolet),
                  title: const Text('تنزيل فيديو'),
                  onTap: () => _start(title, false),
                ),
                ListTile(
                  leading: const Icon(Icons.music_note, color: kMint),
                  title: const Text('تنزيل صوت فقط'),
                  onTap: () => _start(title, true),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// نقطة الدخول الموحدة: تستقبل رابط وتقرر شنو تسوي
void handleLink(BuildContext context, String raw) {
  final url = raw.trim();
  final messenger = ScaffoldMessenger.of(context);
  if (url.isEmpty) return;
  if (isYoutube(url)) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      isScrollControlled: true,
      builder: (_) => YtSheet(url: url, messenger: messenger),
    );
  } else if (_directRe.hasMatch(url)) {
    downloadDirect(url);
    messenger.showSnackBar(const SnackBar(content: Text('بدأ التنزيل — شوفه بقسم التنزيلات')));
  } else {
    if (url.startsWith('http')) {
      showModalBottomSheet(
        context: context,
        backgroundColor: kCard,
        isScrollControlled: true,
        builder: (_) => ServerSheet(url: url, messenger: messenger),
      );
    } else {
      messenger.showSnackBar(const SnackBar(content: Text('الصق رابط صحيح يبدأ بـ http')));
    }
  }
}

// ───────────────────────── نافذة جودات يوتيوب ─────────────────────────
class YtSheet extends StatefulWidget {
  final String url;
  final ScaffoldMessengerState messenger;
  const YtSheet({super.key, required this.url, required this.messenger});

  @override
  State<YtSheet> createState() => _YtSheetState();
}

class _YtData {
  final Video video;
  final StreamManifest manifest;
  _YtData(this.video, this.manifest);
}

class _YtSheetState extends State<YtSheet> {
  late final Future<_YtData> future = _load();

  Future<_YtData> _load() async {
    final v = await yt.videos.get(widget.url);
    final m = await yt.videos.streamsClient.getManifest(v.id);
    return _YtData(v, m);
  }

  void _start(StreamInfo info, String title, bool audio) {
    Navigator.pop(context);
    downloadYoutube(info, title, audio);
    widget.messenger.showSnackBar(const SnackBar(content: Text('بدأ التنزيل — شوفه بقسم التنزيلات')));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<_YtData>(
          future: future,
          builder: (c, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SizedBox(height: 140, child: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError) {
              return SizedBox(height: 140, child: Center(child: Text('تعذر جلب الفيديو: ${snap.error}')));
            }
            final d = snap.data!;
            final title = d.video.title;
            final muxed = d.manifest.muxed.toList()
              ..sort((a, b) => b.videoResolution.height.compareTo(a.videoResolution.height));
            final audio = d.manifest.audioOnly.isEmpty ? null : d.manifest.audioOnly.withHighestBitrate();
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                for (final s in muxed)
                  ListTile(
                    leading: const Icon(Icons.videocam, color: kViolet),
                    title: Text('فيديو ${s.videoQualityLabel}'),
                    subtitle: Text('${s.container.name} • ${s.size.totalMegaBytes.toStringAsFixed(1)} MB'),
                    onTap: () => _start(s, title, false),
                  ),
                if (audio != null)
                  ListTile(
                    leading: const Icon(Icons.music_note, color: kMint),
                    title: const Text('صوت فقط'),
                    subtitle: Text('${audio.container.name} • ${audio.size.totalMegaBytes.toStringAsFixed(1)} MB'),
                    onTap: () => _start(audio, title, true),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ───────────────────────── الهيكل الرئيسي ─────────────────────────
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int index = 0;
  final browserKey = GlobalKey<BrowserPageState>();

  void openInBrowser(String url) {
    browserKey.currentState?.load(url);
    setState(() => index = 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: index, children: [
        HomePage(onOpen: openInBrowser),
        BrowserPage(key: browserKey),
        const DownloadsPage(),
        const AboutPage(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.public), label: 'المتصفح'),
          NavigationDestination(icon: Icon(Icons.download_rounded), label: 'التنزيلات'),
          NavigationDestination(icon: Icon(Icons.info_outline), label: 'حول'),
        ],
      ),
    );
  }
}

// ───────────────────────── الرئيسية ─────────────────────────
class Site {
  final String name, url;
  final IconData icon;
  final Color color;
  const Site(this.name, this.url, this.icon, this.color);
}

const sites = [
  Site('YouTube', 'https://m.youtube.com', Icons.smart_display, Color(0xFFFF3D3D)),
  Site('TikTok', 'https://www.tiktok.com', Icons.music_video, Color(0xFF00E5B0)),
  Site('Instagram', 'https://www.instagram.com', Icons.camera_alt, Color(0xFFE040FB)),
  Site('Facebook', 'https://m.facebook.com', Icons.facebook, Color(0xFF448AFF)),
  Site('X', 'https://x.com', Icons.alternate_email, Color(0xFFB0BEC5)),
  Site('Vimeo', 'https://vimeo.com', Icons.play_circle, Color(0xFF40C4FF)),
  Site('Dailymotion', 'https://www.dailymotion.com', Icons.movie, Color(0xFF7C4DFF)),
  Site('SoundCloud', 'https://soundcloud.com', Icons.graphic_eq, Color(0xFFFF9100)),
];

class HomePage extends StatefulWidget {
  final void Function(String) onOpen;
  const HomePage({super.key, required this.onOpen});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ctrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const SizedBox(height: 8),
        const Center(child: VodozoLogo(size: 84)),
        const SizedBox(height: 10),
        const Center(
          child: Text('Vodozo', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 1)),
        ),
        const Center(child: Text('حمّل الفيديو والصوت بسهولة', style: TextStyle(color: Colors.white60))),
        const SizedBox(height: 20),
        TextField(
          controller: ctrl,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            hintText: 'الصق رابط الفيديو هنا',
            filled: true,
            fillColor: kCard,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            prefixIcon: IconButton(
              icon: const Icon(Icons.paste),
              onPressed: () async {
                final data = await Clipboard.getData('text/plain');
                if (data?.text != null) ctrl.text = data!.text!;
              },
            ),
            suffixIcon: IconButton(
              icon: const Icon(Icons.download_rounded, color: kMint),
              onPressed: () => handleLink(context, ctrl.text),
            ),
          ),
          onSubmitted: (v) => handleLink(context, v),
        ),
        const SizedBox(height: 24),
        const Text('المواقع', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 14,
          crossAxisSpacing: 10,
          children: [
            for (final s in sites)
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => widget.onOpen(s.url),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  CircleAvatar(radius: 26, backgroundColor: s.color.withOpacity(.18), child: Icon(s.icon, color: s.color)),
                  const SizedBox(height: 6),
                  Text(s.name, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),
                ]),
              ),
          ],
        ),
      ]),
    );
  }
}

// ───────────────────────── المتصفح ─────────────────────────
class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key});
  @override
  State<BrowserPage> createState() => BrowserPageState();
}

class BrowserPageState extends State<BrowserPage> {
  String current = 'https://www.google.com';
  final bar = TextEditingController(text: 'https://www.google.com');

  late final WebViewController web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(
      onPageStarted: _setUrl,
      onUrlChange: (c) {
        if (c.url != null) _setUrl(c.url!);
      },
    ))
    ..loadRequest(Uri.parse('https://www.google.com'));

  void _setUrl(String u) {
    if (!mounted) return;
    setState(() {
      current = u;
      bar.text = u;
    });
  }

  void load(String input) {
    var t = input.trim();
    if (t.isEmpty) return;
    if (!t.startsWith('http')) {
      t = (t.contains('.') && !t.contains(' '))
          ? 'https://$t'
          : 'https://www.google.com/search?q=${Uri.encodeComponent(t)}';
    }
    web.loadRequest(Uri.parse(t));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Row(children: [
            IconButton(icon: const Icon(Icons.arrow_forward), onPressed: () async {
              if (await web.canGoBack()) web.goBack();
            }),
            Expanded(
              child: TextField(
                controller: bar,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: kCard,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
                onSubmitted: load,
              ),
            ),
            IconButton(icon: const Icon(Icons.refresh), onPressed: web.reload),
            IconButton(
              icon: const Icon(Icons.download_rounded, color: kMint),
              tooltip: 'تنزيل',
              onPressed: () => handleLink(context, current),
            ),
          ]),
        ),
        Expanded(child: WebViewWidget(controller: web)),
      ]),
    );
  }
}

// ───────────────────────── التنزيلات ─────────────────────────
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ValueListenableBuilder<List<DownloadItem>>(
        valueListenable: downloads,
        builder: (c, list, _) {
          if (list.isEmpty) {
            return const Center(child: Text('ما كو تنزيلات للآن', style: TextStyle(color: Colors.white54)));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            itemBuilder: (c, i) => AnimatedBuilder(
              animation: list[i],
              builder: (c, _) {
                final it = list[i];
                return Card(
                  color: kCard,
                  child: ListTile(
                    leading: Icon(it.isAudio ? Icons.music_note : Icons.videocam, color: it.isAudio ? kMint : kViolet),
                    title: Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: it.status == DlStatus.running
                        ? Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: LinearProgressIndicator(value: it.progress == 0 ? null : it.progress, color: kMint),
                          )
                        : Text(it.status == DlStatus.done ? 'اكتمل' : 'فشل: ${it.error ?? ''}',
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: it.status == DlStatus.done
                        ? IconButton(
                            icon: const Icon(Icons.play_circle_fill, color: kMint, size: 34),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PlayerPage(path: it.path!, title: it.title, isAudio: it.isAudio),
                              ),
                            ),
                          )
                        : null,
                    onTap: it.status == DlStatus.done
                        ? () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PlayerPage(path: it.path!, title: it.title, isAudio: it.isAudio),
                              ),
                            )
                        : null,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ───────────────────────── حول ─────────────────────────
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(20), children: [
        const SizedBox(height: 16),
        const Center(child: VodozoLogo(size: 96)),
        const SizedBox(height: 12),
        const Center(child: Text('Vodozo', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
        const Center(child: Text('الإصدار 1.0.0', style: TextStyle(color: Colors.white54))),
        const SizedBox(height: 28),
        Card(
          color: kCard,
          child: ListTile(
            leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFFE040FB)),
            title: const Text('@h6v_l', textDirection: TextDirection.ltr, textAlign: TextAlign.right),
            subtitle: const Text('تابعني على إنستغرام'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => launchUrl(Uri.parse('https://www.instagram.com/h6v_l/'),
                mode: LaunchMode.externalApplication),
          ),
        ),
        const SizedBox(height: 28),
        const Center(
          child: Text('جميع الحقوق محفوظة لدى ابوعوض الحجي',
              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 10),
        const Center(
          child: Text('للاستخدام الشخصي فقط. احترم حقوق صاحب المحتوى وشروط استخدام المواقع.',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 12)),
        ),
      ]),
    );
  }
}
