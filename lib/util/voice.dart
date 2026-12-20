// Voice in the AI chat: speak a question instead of typing it, and hear an answer read aloud.
// Both run on the device's own speech services (iOS Speech / Android SpeechRecognizer and the
// system text-to-speech voice): free, nothing goes to our servers.

import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class Voice {
  Voice._();
  static final Voice instance = Voice._();

  final _stt = SpeechToText();
  final _tts = FlutterTts();
  bool? _sttReady;
  bool _ttsReady = false;

  /// The text of the message being read aloud, so its button can show "stop".
  String? speaking;
  void Function()? onSpeakingChanged;

  /// Asks for microphone and speech permission the first time. False when refused or unavailable.
  Future<bool> canListen() async {
    _sttReady ??= await _stt.initialize(onError: (_) {}, onStatus: (_) {});
    return _sttReady!;
  }

  bool get listening => _stt.isListening;

  /// Listens in Vietnamese until the learner stops talking for a few seconds (or after a minute).
  Future<void> listen({
    required void Function(String words, bool done) onWords,
    required void Function() onDone,
  }) async {
    await stopSpeaking();
    final locales = await _stt.locales();
    final vi = locales.where((l) => l.localeId.toLowerCase().startsWith('vi')).firstOrNull;
    _stt.statusListener = (s) {
      if (s == SpeechToText.doneStatus || s == SpeechToText.notListeningStatus) onDone();
    };
    await _stt.listen(
      onResult: (SpeechRecognitionResult r) => onWords(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(
        localeId: vi?.localeId ?? 'vi_VN',
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        cancelOnError: true,
      ),
    );
  }

  Future<void> stopListening() => _stt.stop();

  Future<void> _initTts() async {
    if (_ttsReady) return;
    _ttsReady = true;
    await _tts.setSharedInstance(true);
    // Play through the speaker even after the microphone was used, and over the silent switch.
    await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
      IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
      IosTextToSpeechAudioCategoryOptions.mixWithOthers,
    ], IosTextToSpeechAudioMode.spokenAudio);
    await _tts.setLanguage('vi-VN');
    await _tts.setSpeechRate(0.45); // a little slower than normal, for children
    await _tts.awaitSpeakCompletion(false);
    void done() {
      speaking = null;
      onSpeakingChanged?.call();
    }

    _tts.setCompletionHandler(done);
    _tts.setCancelHandler(done);
    _tts.setErrorHandler((_) => done());
  }

  /// Reads a message aloud; reading the same message again stops it.
  Future<void> toggleSpeak(String message) async {
    await _initTts();
    if (speaking == message) return stopSpeaking();
    await _tts.stop();
    speaking = message;
    onSpeakingChanged?.call();
    await _tts.speak(speakableText(message));
  }

  Future<void> stopSpeaking() async {
    if (!_ttsReady) return;
    await _tts.stop();
    speaking = null;
    onSpeakingChanged?.call();
  }
}

/// A tutor message as it should sound: no drawing specs, Markdown marks or LaTeX commands.
String speakableText(String md) {
  var t = md.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
  t = t.replaceAllMapped(RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}'), (m) => '${m[1]} phần ${m[2]}');
  t = t.replaceAllMapped(RegExp(r'\\sqrt\{([^{}]*)\}'), (m) => 'căn bậc hai của ${m[1]}');
  const words = {
    r'\times': ' nhân ',
    r'\cdot': ' nhân ',
    r'\div': ' chia ',
    r'\le': ' nhỏ hơn hoặc bằng ',
    r'\ge': ' lớn hơn hoặc bằng ',
    r'\neq': ' khác ',
    r'\pi': ' pi ',
    r'\Rightarrow': ', vậy ',
    r'\%': ' phần trăm',
  };
  words.forEach((k, v) => t = t.replaceAll(k, v));
  t = t.replaceAll(RegExp(r'\^\{?2\}?'), ' bình phương').replaceAll(RegExp(r'\^\{?3\}?'), ' lập phương');
  t = t.replaceAll(RegExp(r'\\[a-zA-Z]+'), ' ');
  t = t.replaceAll(RegExp(r'[$*_#`>{}|\\]'), ' ');
  t = t.replaceAllMapped(RegExp(r'(\d)\s*-\s*(\d)'), (m) => '${m[1]} trừ ${m[2]}');
  t = t.replaceAllMapped(RegExp(r'(\d)\s*\+\s*(\d)'), (m) => '${m[1]} cộng ${m[2]}');
  t = t.replaceAll(RegExp(r'^\s*[-•]\s+', multiLine: true), '');
  return t.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\n{2,}'), '\n').trim();
}
