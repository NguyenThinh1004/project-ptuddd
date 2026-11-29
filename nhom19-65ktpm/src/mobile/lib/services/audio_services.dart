import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

abstract interface class EnglishTtsService {
  Future<void> speak(String text);
  Future<void> stop();
}

class FlutterEnglishTtsService implements EnglishTtsService {
  FlutterTts? _tts;

  @override
  Future<void> speak(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final tts = _tts ??= FlutterTts();
    await tts.setLanguage('en-US');
    await tts.setSpeechRate(0.45);
    await tts.setPitch(1.0);
    await tts.awaitSpeakCompletion(true);
    await tts.speak(trimmed);
  }

  @override
  Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (error) {
      debugPrint('Không thể dừng TTS: $error');
    }
  }
}

abstract interface class OnDeviceSttService {
  bool get isListening;
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String message)? onError,
  });
  Future<void> startListening({
    required void Function(String words, bool isFinal) onResult,
    String localeId = 'en_US',
  });
  Future<void> stopListening();
  Future<void> cancel();
}

class DeviceSpeechToTextService implements OnDeviceSttService {
  DeviceSpeechToTextService({SpeechToText? speechToText})
      : _stt = speechToText ?? SpeechToText();

  final SpeechToText _stt;
  bool _initialized = false;
  void Function(String status)? _onStatus;
  void Function(String message)? _onError;

  @override
  bool get isListening => _stt.isListening;

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String message)? onError,
  }) async {
    _onStatus = onStatus;
    _onError = onError;
    if (_initialized) return _stt.isAvailable;

    _initialized = await _stt.initialize(
      onStatus: (status) => _onStatus?.call(status),
      onError: _handleError,
    );
    return _initialized;
  }

  void _handleError(SpeechRecognitionError error) {
    final message = switch (error.errorMsg) {
      'error_permission' =>
        'Chưa được cấp quyền micro cho nhận diện giọng nói trên thiết bị.',
      'error_no_match' =>
        'Chưa nhận diện được giọng nói rõ ràng. Hãy thử đọc chậm và rõ hơn.',
      'error_speech_timeout' =>
        'Không phát hiện giọng nói. Hãy bấm micro và đọc lại câu mẫu.',
      _ => 'Không thể nhận diện giọng nói trên thiết bị (${error.errorMsg}).',
    };
    _onError?.call(message);
  }

  @override
  Future<void> startListening({
    required void Function(String words, bool isFinal) onResult,
    String localeId = 'en_US',
  }) async {
    if (!_initialized) {
      final available = await initialize(onStatus: _onStatus, onError: _onError);
      if (!available) {
        throw StateError(
          'Thiết bị chưa hỗ trợ hoặc chưa cấp quyền nhận diện giọng nói On-Device.',
        );
      }
    }
    await _stt.listen(
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenMode: ListenMode.confirmation,
        localeId: localeId,
      ),
      onResult: (SpeechRecognitionResult result) {
        onResult(result.recognizedWords, result.finalResult);
      },
    );
  }

  @override
  Future<void> stopListening() async {
    if (_stt.isListening) {
      await _stt.stop();
    }
  }

  @override
  Future<void> cancel() async {
    if (_stt.isListening) {
      await _stt.cancel();
    }
  }
}
