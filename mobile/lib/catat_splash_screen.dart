import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:lottie/lottie.dart';

const double bookCueProgress = 0.20;
const double meowCueProgress = 0.56;

abstract interface class SplashAudioController {
  bool get hasSplitCues;
  Future<void> configure();
  Future<void> prepare();
  Future<void> playIntroCue();
  Future<void> playBookSpreadCue();
  Future<void> playMeowCue();
  Future<void> stop();
  Future<void> dispose();
}

class AudioplayersSplashAudioController implements SplashAudioController {
  final AudioPlayer _fullTrackPlayer = AudioPlayer();
  final AudioPlayer _bookSpreadPlayer = AudioPlayer();
  final AudioPlayer _meowPlayer = AudioPlayer();
  bool _hasSplitCues = false;

  @override
  bool get hasSplitCues => _hasSplitCues;

  @override
  Future<void> configure() async {
    if (kIsWeb) return;
    final audioContext = AudioContext(
      android: const AudioContextAndroid(
        audioFocus: AndroidAudioFocus.none,
        contentType: AndroidContentType.sonification,
        usageType: AndroidUsageType.assistanceSonification,
      ),
      iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
    );
    await Future.wait([
      _fullTrackPlayer.setAudioContext(audioContext),
      _bookSpreadPlayer.setAudioContext(audioContext),
      _meowPlayer.setAudioContext(audioContext),
    ]);
  }

  @override
  Future<void> prepare() async {
    final assets = (await AssetManifest.loadFromAssetBundle(rootBundle))
        .listAssets()
        .toSet();
    final cueExtension = kIsWeb ? 'mp3' : 'm4a';
    final bookCue = 'assets/audio/catat_book_spread.$cueExtension';
    final meowCue = 'assets/audio/catat_meow.$cueExtension';
    _hasSplitCues = assets.contains(bookCue) && assets.contains(meowCue);

    if (_hasSplitCues) {
      await Future.wait([
        _bookSpreadPlayer.setSource(
          AssetSource('audio/catat_book_spread.$cueExtension'),
        ),
        _meowPlayer.setSource(AssetSource('audio/catat_meow.$cueExtension')),
      ]);
      return;
    }

    const syncedAudio = 'assets/audio/catat-splash-audio-synced.mp3';
    final fullTrackSource = assets.contains(syncedAudio)
        ? 'audio/catat-splash-audio-synced.mp3'
        : kIsWeb
        ? 'audio/catat-splash-audio.mp3'
        : 'audio/catat-splash-audio.m4a';
    await _fullTrackPlayer.setSource(AssetSource(fullTrackSource));
  }

  @override
  Future<void> playIntroCue() {
    if (_hasSplitCues) return Future<void>.value();
    return _fullTrackPlayer.resume();
  }

  @override
  Future<void> playBookSpreadCue() {
    if (!_hasSplitCues) return Future<void>.value();
    return _bookSpreadPlayer.resume();
  }

  @override
  Future<void> playMeowCue() {
    if (!_hasSplitCues) return Future<void>.value();
    return _meowPlayer.resume();
  }

  @override
  Future<void> stop() async {
    final activePlayers = _hasSplitCues
        ? [_bookSpreadPlayer, _meowPlayer]
        : [_fullTrackPlayer];
    await Future.wait(activePlayers.map((player) => player.stop()));
  }

  @override
  Future<void> dispose() async {
    await Future.wait([
      _fullTrackPlayer.dispose(),
      _bookSpreadPlayer.dispose(),
      _meowPlayer.dispose(),
    ]);
  }
}

class CatatSplashScreen extends StatefulWidget {
  const CatatSplashScreen({
    required this.nextScreenBuilder,
    this.audioController,
    super.key,
  });

  final Future<Widget> Function() nextScreenBuilder;
  final SplashAudioController? audioController;

  @override
  State<CatatSplashScreen> createState() => _CatatSplashScreenState();
}

class _CatatSplashScreenState extends State<CatatSplashScreen>
    with TickerProviderStateMixin {
  static const _backgroundColor = Color(0xFFF8FAFC);

  late final AnimationController _controller;
  late final AnimationController _exitController;
  late final Animation<double> _entranceOpacity;
  late final Animation<double> _entranceScale;
  late final Animation<double> _exitOpacity;
  late final Animation<double> _exitScale;
  late final Future<String> _animationAsset;
  late final Future<Widget> _nextScreen;
  late final SplashAudioController _audioController;
  bool _compositionStarted = false;
  bool _navigating = false;
  bool _bookCueFired = false;
  bool _meowCueFired = false;

  @override
  void initState() {
    super.initState();
    FlutterNativeSplash.remove();
    _audioController =
        widget.audioController ?? AudioplayersSplashAudioController();
    _animationAsset = _resolveAnimationAsset();
    _nextScreen = widget.nextScreenBuilder();
    _controller = AnimationController(vsync: this)
      ..addStatusListener(_handleAnimationStatus);
    _entranceOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.18, curve: Curves.easeOut),
    );
    _entranceScale = Tween<double>(begin: 0.94, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0, 0.22, curve: Curves.easeOutCubic),
      ),
    );
    _exitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _exitOpacity = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(parent: _exitController, curve: Curves.easeInCubic),
    );
    _exitScale = Tween<double>(begin: 1, end: 0.9).animate(
      CurvedAnimation(parent: _exitController, curve: Curves.easeInCubic),
    );
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      unawaited(_navigateToNextScreen());
    }
  }

  void _handleCompositionLoaded(LottieComposition composition) {
    if (_compositionStarted) return;
    _compositionStarted = true;
    _controller.duration = composition.duration;
    _controller.addListener(_handleAnimationProgress);
    unawaited(_prepareAndStart());
  }

  Future<void> _prepareAndStart() async {
    try {
      await _audioController.configure();
    } on Exception catch (error, stackTrace) {
      _reportAudioError(error, stackTrace, 'configuring the audio session');
      if (!mounted) return;
      _controller.forward(from: 0);
      return;
    }

    if (!mounted) return;
    try {
      await _audioController.prepare();
    } on Exception catch (error, stackTrace) {
      _reportAudioError(error, stackTrace, 'preparing the splash audio');
      if (!mounted) return;
      _controller.forward(from: 0);
      return;
    }

    if (!mounted) return;
    await _startPlaybackAndAnimation();
  }

  Future<void> _startPlaybackAndAnimation() async {
    if (!mounted || _navigating) return;
    _controller.forward(from: 0);
    try {
      if (!_audioController.hasSplitCues) {
        await _audioController.playIntroCue();
      }
    } on Exception catch (error, stackTrace) {
      _reportAudioError(error, stackTrace, 'playing the splash audio');
    }
  }

  void _handleAnimationProgress() {
    if (!_audioController.hasSplitCues || _navigating) return;

    if (_controller.value >= bookCueProgress && !_bookCueFired) {
      _bookCueFired = true;
      unawaited(
        _playCue(
          _audioController.playBookSpreadCue,
          'playing the book-spread cue',
        ),
      );
    }

    if (_controller.value >= meowCueProgress && !_meowCueFired) {
      _meowCueFired = true;
      unawaited(_playCue(_audioController.playMeowCue, 'playing the meow cue'));
    }
  }

  Future<void> _playCue(
    Future<void> Function() playCue,
    String operation,
  ) async {
    try {
      await playCue();
    } on Exception catch (error, stackTrace) {
      _reportAudioError(error, stackTrace, operation);
    }
  }

  Future<String> _resolveAnimationAsset() async {
    const syncedAsset = 'assets/animations/catat-splash-v4-audio-synced.json';
    const v43Asset = 'assets/animations/catat-splash-v4_3.json';
    const fallbackAsset = 'assets/animations/catat-splash-v4.json';
    final assets = (await AssetManifest.loadFromAssetBundle(rootBundle))
        .listAssets()
        .toSet();
    if (assets.contains(syncedAsset)) return syncedAsset;
    if (assets.contains(v43Asset)) return v43Asset;

    debugPrint(
      'Catat splash assets $syncedAsset and $v43Asset are missing; '
      'using $fallbackAsset.',
    );
    return fallbackAsset;
  }

  Future<void> _navigateToNextScreen() async {
    if (_navigating) return;
    _navigating = true;

    try {
      await _audioController.stop();
    } on Exception catch (error, stackTrace) {
      _reportAudioError(error, stackTrace, 'stopping the splash audio');
    }

    try {
      await _exitController.forward().orCancel;
    } on TickerCanceled {
      return;
    }

    final nextScreen = await _nextScreen;
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 350),
        reverseTransitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, _, _) => nextScreen,
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
          child: child,
        ),
      ),
    );
  }

  void _reportAudioError(
    Exception error,
    StackTrace stackTrace,
    String operation,
  ) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'Catat splash screen',
        context: ErrorDescription('while $operation'),
      ),
    );
  }

  Future<void> _disposeAudioController() async {
    try {
      await _audioController.dispose();
    } on Exception catch (error, stackTrace) {
      _reportAudioError(error, stackTrace, 'disposing the audio player');
    }
  }

  @override
  void dispose() {
    _controller
      ..removeStatusListener(_handleAnimationStatus)
      ..removeListener(_handleAnimationProgress)
      ..dispose();
    _exitController.dispose();
    unawaited(_disposeAudioController());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('splash-screen'),
      backgroundColor: _backgroundColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: Center(
              child: FadeTransition(
                key: const Key('splash-exit-fade'),
                opacity: _exitOpacity,
                child: ScaleTransition(
                  key: const Key('splash-exit-scale'),
                  scale: _exitScale,
                  child: FadeTransition(
                    key: const Key('splash-entrance-fade'),
                    opacity: _entranceOpacity,
                    child: ScaleTransition(
                      key: const Key('splash-entrance-scale'),
                      scale: _entranceScale,
                      child: FutureBuilder<String>(
                        future: _animationAsset,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            Error.throwWithStackTrace(
                              snapshot.error!,
                              snapshot.stackTrace!,
                            );
                          }
                          final animationAsset = snapshot.data;
                          if (animationAsset == null) {
                            return const SizedBox(width: 280, height: 280);
                          }
                          return Lottie.asset(
                            animationAsset,
                            width: 280,
                            height: 280,
                            controller: _controller,
                            repeat: false,
                            onLoaded: _handleCompositionLoaded,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
