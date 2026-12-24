import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

class BahiSaathiVoiceClient {
  final Uri workerUrl;
  final AudioPlayer _player = AudioPlayer();
  final FlutterTts _tts = FlutterTts();

  BahiSaathiVoiceClient({required this.workerUrl});

  Future<String> askAndSpeak({
    required String userRole,
    required String question,
    required Map<String, dynamic> readOnlyLoanSummary,
  }) async {
    if (userRole != 'customer') {
      return 'Voice assistant sirf customer mode ke liye hai.';
    }

    final user = FirebaseAuth.instance.currentUser;
    final idToken = await user?.getIdToken();
    if (idToken == null) {
      return 'Pehle login karein.';
    }

    final res = await http.post(
      workerUrl,
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'question': question,
        'loanSummary': readOnlyLoanSummary,
      }),
    );

    if (res.statusCode != 200) {
      const err = 'Abhi voice jawab nahi mil paaya, kripya thodi der baad try karein.';
      await _speakFallback(err);
      return err;
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final replyText = (data['replyText'] ?? '').toString().trim();
    final audioBase64 = data['audioBase64'] as String?;

    if (audioBase64 != null && audioBase64.isNotEmpty) {
      try {
        final bytes = base64Decode(audioBase64);
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/bahisaathi_voice_reply.mp3');
        await file.writeAsBytes(bytes, flush: true);
        await _player.setFilePath(file.path);
        await _player.play();
        return replyText;
      } catch (_) {
        // Audio decode/play fail ho to TTS fallback chalega
      }
    }

    if (replyText.isNotEmpty) {
      await _speakFallback(replyText);
    }
    return replyText;
  }

  Future<void> _speakFallback(String text) async {
    await _tts.setLanguage('hi-IN');
    await _tts.setSpeechRate(0.95);
    await _tts.speak(text);
  }

  Future<void> dispose() async {
    await _player.dispose();
    await _tts.stop();
  }
}
