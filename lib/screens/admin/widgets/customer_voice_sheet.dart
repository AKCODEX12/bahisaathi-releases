import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../../services/customer_voice_service.dart';


class CustomerVoiceSheet extends StatefulWidget {
  final String userRole;
  final Map<String, dynamic> readOnlyLoanSummary;
  final BahiSaathiVoiceClient voiceClient;

  const CustomerVoiceSheet({
    super.key,
    required this.userRole,
    required this.readOnlyLoanSummary,
    required this.voiceClient,
  });

  @override
  State<CustomerVoiceSheet> createState() => _CustomerVoiceSheetState();
}

class _CustomerVoiceSheetState extends State<CustomerVoiceSheet> {
  final SpeechToText _stt = SpeechToText();
  bool _listening = false;
  bool _loading = false;
  String _question = '';
  String _reply = 'Mic dabayein aur apna khata/byaaj ka sawal poochein.';

  Future<void> _toggleListen() async {
    if (widget.userRole != 'customer' || _loading) return;

    if (_listening) {
      await _stt.stop();
      setState(() => _listening = false);
      return;
    }

    final available = await _stt.initialize();
    if (!available) {
      setState(() => _reply = 'Mic permission ya speech service available nahi hai.');
      return;
    }

    setState(() {
      _listening = true;
      _question = '';
    });

    await _stt.listen(
      listenFor: const Duration(seconds: 10),
      pauseFor: const Duration(seconds: 3),
      onResult: (result) async {
        setState(() => _question = result.recognizedWords);
        if (result.finalResult && _question.trim().isNotEmpty) {
          setState(() {
            _listening = false;
            _loading = true;
          });

          final answer = await widget.voiceClient.askAndSpeak(
            userRole: widget.userRole,
            question: _question.trim(),
            readOnlyLoanSummary: widget.readOnlyLoanSummary,
          );

          if (!mounted) return;
          setState(() {
            _loading = false;
            _reply = answer.isEmpty ? 'Jawab nahi mil paaya.' : answer;
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _stt.stop();
    widget.voiceClient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'BahiSaathi Voice (Read-Only)',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            if (_question.isNotEmpty)
              Text(
                'Aapne poocha: "$_question"',
                style: const TextStyle(color: Colors.black54),
              ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF7EE),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(_reply, style: const TextStyle(fontSize: 15)),
            ),
            const SizedBox(height: 18),
            Center(
              child: FloatingActionButton.extended(
                backgroundColor: const Color(0xFF128C7E),
                foregroundColor: Colors.white,
                onPressed: _loading ? null : _toggleListen,
                icon: Icon(
                  _loading ? Icons.hourglass_top : (_listening ? Icons.stop : Icons.mic),
                ),
                label: Text(
                  _loading ? 'Sun rahe hain...' : (_listening ? 'Rokein' : 'Bolkar Poochein'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
