// Voice in the AI chat: speak a question instead of typing it, and hear an answer read aloud.
// Both run on the device's own speech services (iOS Speech / Android SpeechRecognizer and the
// system text-to-speech voice): free, nothing goes to our servers.

import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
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
  final Map<String, Map<String, String>> _voices = {}; // 'vi' / 'en' → the best voice installed
  int _run = 0; // bumped on each new read or stop, so a stopped read does not go on

  /// The text of the message being read aloud, so its button can show "stop".
  String? speaking;
  void Function()? onSpeakingChanged;

  // Server voice (POST /v1/speech): the young "marin" voice chosen for the app, one voice for the
  // whole message, English read by a native speaker. Audio already fetched is kept as a file.
  AudioPlayer? _player;
  final Map<String, String> _files = {};
  bool _serverOff = false; // daily server reads used up: the device voice until the app restarts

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
    await _tts.setSpeechRate(0.5); // the voice's own pace: slower sounds choppy, like a robot
    await _tts.awaitSpeakCompletion(true);
    try {
      final all = (await _tts.getVoices as List).map(
        (v) => Map<String, String>.from((v as Map).map((k, val) => MapEntry('$k', '$val'))),
      );
      for (final lang in ['vi', 'en']) {
        final pick = bestVoice(all.toList(), lang);
        if (pick != null) _voices[lang] = pick;
      }
    } catch (_) {} // no voice list: the system default for the language is used
  }

  Future<void> _useLanguage(String lang) async {
    await _tts.setLanguage(lang == 'en' ? 'en-US' : 'vi-VN');
    final v = _voices[lang];
    if (v != null) await _tts.setVoice({'name': v['name']!, 'locale': v['locale']!});
  }

  /// Reads a message aloud; reading the same message again stops it.
  /// Reads a message aloud; reading it again stops it. With [fetch] (ApiClient.speech) the server
  /// voice is tried first; the device voice reads when it is not available.
  Future<void> toggleSpeak(
    String message, {
    Future<Uint8List> Function(List<(String, String)>)? fetch,
  }) async {
    await _initTts();
    if (speaking == message) return stopSpeaking();
    final run = ++_run;
    await _tts.stop();
    await _player?.stop();
    speaking = message;
    onSpeakingChanged?.call();
    final parts = speechParts(speakableText(message));
    if (fetch != null && parts.isNotEmpty && await _playServer(run, parts, fetch)) return;
    for (final (lang, part) in parts) {
      if (run != _run) return;
      await _useLanguage(lang);
      if (run != _run) return;
      await _tts.speak(part);
    }
    _finished(run);
  }

  void _finished(int run) {
    if (run == _run) {
      speaking = null;
      onSpeakingChanged?.call();
    }
  }

  /// True when the server voice is playing it (or the read was stopped meanwhile).
  Future<bool> _playServer(
    int run,
    List<(String, String)> parts,
    Future<Uint8List> Function(List<(String, String)>) fetch,
  ) async {
    final key = parts.map((p) => '${p.$1}:${p.$2}').join('|');
    var path = _files[key];
    if (path == null) {
      if (_serverOff) return false;
      try {
        final bytes = await fetch(parts);
        final file = File('${Directory.systemTemp.path}/hoccung_voice_${key.hashCode.toUnsigned(32)}.mp3');
        await file.writeAsBytes(bytes, flush: true);
        path = _files[key] = file.path;
      } catch (e) {
        if ('$e'.contains('out_of_speech_reads')) _serverOff = true;
        debugPrint('server voice: $e');
        return run != _run;
      }
    }
    if (run != _run) return true;
    try {
      final p = _player ??= AudioPlayer()..setReleaseMode(ReleaseMode.stop);
      await p.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.gain, respectSilence: false).build(),
      );
      final done = p.onPlayerComplete.first;
      await p.play(DeviceFileSource(path, mimeType: 'audio/mpeg'));
      unawaited(done.then((_) => _finished(run)));
      return true;
    } catch (e) {
      debugPrint('server voice play: $e');
      return run != _run;
    }
  }

  Future<void> stopSpeaking() async {
    if (!_ttsReady) return;
    _run++;
    await _player?.stop();
    await _tts.stop();
    speaking = null;
    onSpeakingChanged?.call();
  }
}

/// The most natural installed voice for 'vi' or 'en': iOS premium, then enhanced, then any
/// (for English, a US one first).
Map<String, String>? bestVoice(List<Map<String, String>> voices, String lang) {
  int rank(Map<String, String> v) {
    final q = (v['quality'] ?? '').toLowerCase();
    var r = q.contains('premium') ? 0 : (q.contains('enhanced') ? 2 : 4);
    if (lang == 'en' && !(v['locale'] ?? '').toLowerCase().replaceAll('_', '-').startsWith('en-us')) r++;
    return r;
  }

  final mine = voices.where((v) => (v['locale'] ?? '').toLowerCase().startsWith(lang)).toList();
  if (mine.isEmpty) return null;
  mine.sort((a, b) => rank(a).compareTo(rank(b)));
  return mine.first;
}

final _viMarks = RegExp(
  r'[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]',
  caseSensitive: false,
);
final _viSyllable = RegExp(
  r'^(ngh|ng|nh|ch|gh|gi|kh|ph|qu|th|tr|[bcdghklmnpqrstvx])?[aeiouy]{1,3}(ch|ng|nh|[cmnpt])?$',
);
// Small English words that are not also plain Vietnamese words ("to", "do", "in", "con" are).
const _enSmall = {
  'the',
  'a',
  'is',
  'are',
  'am',
  'was',
  'it',
  'he',
  'she',
  'we',
  'you',
  'i',
  'my',
  'his',
  'her',
  'this',
  'that',
  'and',
  'of',
  'on',
  'at',
  'be',
  'go',
  'yes',
  'not',
};

/// Splits text into ('vi' | 'en', text) parts so each is read by a voice of its language.
/// Words with Vietnamese marks are Vietnamese. In a stretch of unmarked words, English starts at
/// the first word that cannot be a Vietnamese syllable ("grass", "green") or is a small English
/// word ("the"), and runs to the last such word, plus unmarked words after it up to a
/// punctuation mark ("The cat is on the mat" is all English; "xem green." keeps "xem").
List<(String, String)> speechParts(String text) {
  final tokens = RegExp(r"[A-Za-zÀ-ỹđĐ']+|[^A-Za-zÀ-ỹđĐ']+").allMatches(text).map((m) => m[0]!).toList();
  bool isWord(String t) => RegExp(r"[A-Za-zÀ-ỹđĐ]").hasMatch(t);
  String kind(String w) {
    final l = w.toLowerCase();
    if (_viMarks.hasMatch(l)) return 'vi';
    if (_enSmall.contains(l) || !_viSyllable.hasMatch(l.replaceAll("'", ''))) return 'en';
    return '?'; // could be either ("xem", "cat"): goes with the English around it
  }

  final kinds = [for (final t in tokens) isWord(t) ? kind(t) : ''];
  final english = List<bool>.filled(tokens.length, false);
  var i = 0;
  while (i < tokens.length) {
    if (kinds[i] != 'en') {
      i++;
      continue;
    }
    var end = i; // the last English word of this stretch
    for (var j = i + 1; j < tokens.length && kinds[j] != 'vi'; j++) {
      if (kinds[j] == 'en') end = j;
    }
    for (var j = end + 1; j < tokens.length && kinds[j] != 'vi'; j++) {
      if (kinds[j] == '' && RegExp(r'[.,;:!?\n]').hasMatch(tokens[j])) break;
      if (kinds[j] == '?') end = j;
    }
    for (var k = i; k <= end; k++) {
      english[k] = true;
    }
    i = end + 1;
  }

  final parts = <(String, String)>[];
  for (var k = 0; k < tokens.length; k++) {
    // what sits between two words goes with the one before it
    final lang = kinds[k] == '' ? (parts.isEmpty ? 'vi' : parts.last.$1) : (english[k] ? 'en' : 'vi');
    if (parts.isNotEmpty && parts.last.$1 == lang) {
      parts[parts.length - 1] = (lang, parts.last.$2 + tokens[k]);
    } else {
      parts.add((lang, tokens[k]));
    }
  }
  return [
    for (final p in parts)
      if (RegExp(r"[A-Za-zÀ-ỹđĐ0-9]").hasMatch(p.$2)) (p.$1, p.$2.trim()),
  ];
}

final _emoji = RegExp(
  r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{2190}-\u{21FF}\u{2300}-\u{23FF}'
  r'\u{25A0}-\u{25FF}\u{FE0E}\u{FE0F}\u{200D}\u{20E3}\u{E0020}-\u{E007F}]',
  unicode: true,
);

/// A tutor message as it should sound: no drawing specs, Markdown marks or LaTeX commands.
String speakableText(String md) {
  var t = md.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
  // Emoji are for the eyes: a voice would read ⭐ as "ngôi sao".
  t = t.replaceAll(_emoji, '');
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
