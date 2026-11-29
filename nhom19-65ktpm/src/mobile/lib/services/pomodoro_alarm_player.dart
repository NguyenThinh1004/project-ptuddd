import 'package:just_audio/just_audio.dart';

abstract interface class PomodoroAlarmPlayer {
  Future<void> play();
  Future<void> dispose();
}

class AssetPomodoroAlarmPlayer implements PomodoroAlarmPlayer {
  AudioPlayer? _player;
  bool _assetLoaded = false;

  @override
  Future<void> play() async {
    final player = _player ??= AudioPlayer();
    if (!_assetLoaded) {
      await player.setAsset('assets/audio/pomodoro_bell.wav');
      _assetLoaded = true;
    } else {
      await player.stop();
    }
    await player.seek(Duration.zero);
    await player.play();
  }

  @override
  Future<void> dispose() async {
    final player = _player;
    _player = null;
    _assetLoaded = false;
    await player?.dispose();
  }
}
