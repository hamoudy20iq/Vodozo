import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:video_player/video_player.dart';

const _violet = Color(0xFF7C4DFF);
const _mint = Color(0xFF00E5B0);

/// مشغل داخلي للفيديو والصوت المنزّل
class PlayerPage extends StatefulWidget {
  final String path;
  final String title;
  final bool isAudio;
  const PlayerPage({
    super.key,
    required this.path,
    required this.title,
    required this.isAudio,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late final VideoPlayerController c;
  bool ready = false;
  String? error;
  bool showControls = true;
  bool landscape = false;
  double speed = 1.0;
  Timer? hideTimer;

  @override
  void initState() {
    super.initState();
    c = VideoPlayerController.file(File(widget.path));
    c.addListener(() {
      if (mounted) setState(() {});
    });
    c.initialize().then((_) {
      if (!mounted) return;
      setState(() => ready = true);
      c.play();
      _scheduleHide();
    }).catchError((e) {
      if (mounted) setState(() => error = '$e');
    });
  }

  @override
  void dispose() {
    hideTimer?.cancel();
    c.dispose();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _scheduleHide() {
    hideTimer?.cancel();
    if (widget.isAudio) return;
    hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && c.value.isPlaying) setState(() => showControls = false);
    });
  }

  void _toggleControls() {
    setState(() => showControls = !showControls);
    if (showControls) _scheduleHide();
  }

  void _togglePlay() {
    c.value.isPlaying ? c.pause() : c.play();
    _scheduleHide();
  }

  void _skip(int seconds) {
    final pos = c.value.position + Duration(seconds: seconds);
    final max = c.value.duration;
    c.seekTo(pos < Duration.zero ? Duration.zero : (pos > max ? max : pos));
    _scheduleHide();
  }

  void _toggleLandscape() {
    landscape = !landscape;
    SystemChrome.setPreferredOrientations(landscape
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : [DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(
        landscape ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    setState(() {});
    _scheduleHide();
  }

  String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = two(d.inMinutes.remainder(60));
    final s = two(d.inSeconds.remainder(60));
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: error != null
            ? _errorView()
            : !ready
                ? const Center(child: CircularProgressIndicator())
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleControls,
                    child: Stack(children: [
                      Center(
                        child: widget.isAudio
                            ? _audioArt()
                            : AspectRatio(
                                aspectRatio: c.value.aspectRatio,
                                child: VideoPlayer(c),
                              ),
                      ),
                      if (showControls || widget.isAudio) ...[
                        _topBar(),
                        _bottomBar(),
                      ],
                    ]),
                  ),
      ),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, color: Colors.redAccent, size: 48),
            const SizedBox(height: 12),
            const Text('تعذر تشغيل الملف داخل التطبيق',
                style: TextStyle(color: Colors.white)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => OpenFilex.open(widget.path),
              icon: const Icon(Icons.open_in_new),
              label: const Text('فتح بتطبيق آخر'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('رجوع'),
            ),
          ]),
        ),
      );

  Widget _audioArt() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(48),
              gradient: const LinearGradient(
                colors: [_violet, _mint],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: const Icon(Icons.music_note_rounded, size: 90, color: Colors.white),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              widget.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      );

  Widget _topBar() => Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.black87, Colors.transparent],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Text(
                  widget.isAudio ? '' : widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              PopupMenuButton<double>(
                icon: const Icon(Icons.speed, color: Colors.white),
                tooltip: 'السرعة',
                initialValue: speed,
                onSelected: (v) {
                  speed = v;
                  c.setPlaybackSpeed(v);
                  setState(() {});
                  _scheduleHide();
                },
                itemBuilder: (_) => [
                  for (final s in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                    PopupMenuItem(value: s, child: Text('${s}x')),
                ],
              ),
              if (!widget.isAudio)
                IconButton(
                  icon: Icon(
                    landscape ? Icons.fullscreen_exit : Icons.fullscreen,
                    color: Colors.white,
                  ),
                  onPressed: _toggleLandscape,
                ),
            ]),
          ),
        ),
      );

  Widget _bottomBar() {
    final dur = c.value.duration;
    final pos = c.value.position;
    final maxMs = dur.inMilliseconds.toDouble();
    final curMs = pos.inMilliseconds.clamp(0, dur.inMilliseconds).toDouble();
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 24, 12, 8),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.transparent, Colors.black87],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Text(_fmt(pos), style: const TextStyle(color: Colors.white, fontSize: 12)),
              Expanded(
                child: Slider(
                  activeColor: _mint,
                  inactiveColor: Colors.white24,
                  min: 0,
                  max: maxMs > 0 ? maxMs : 1,
                  value: curMs,
                  onChanged: (v) => c.seekTo(Duration(milliseconds: v.toInt())),
                  onChangeEnd: (_) => _scheduleHide(),
                ),
              ),
              Text(_fmt(dur), style: const TextStyle(color: Colors.white, fontSize: 12)),
            ]),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                iconSize: 32,
                icon: const Icon(Icons.replay_10, color: Colors.white),
                onPressed: () => _skip(-10),
              ),
              const SizedBox(width: 12),
              IconButton(
                iconSize: 56,
                icon: Icon(
                  c.value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                  color: _mint,
                ),
                onPressed: _togglePlay,
              ),
              const SizedBox(width: 12),
              IconButton(
                iconSize: 32,
                icon: const Icon(Icons.forward_10, color: Colors.white),
                onPressed: () => _skip(10),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
