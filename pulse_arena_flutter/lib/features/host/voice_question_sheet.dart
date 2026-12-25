import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../../core/audio/voice_recorder.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../providers/host_controller.dart';
import 'round_editor.dart';

/// Records the host's question, sends it to Gnani speech-to-text through the
/// server, then opens the editor with the result so the host can check it.
Future<void> showVoiceQuestionSheet(BuildContext context) async {
  final draft = await showModalBottomSheet<VoiceDraft>(
    context: context,
    backgroundColor: AppColors.surface,
    isDismissible: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => const _VoiceRecorderSheet(),
  );
  if (draft == null || !context.mounted) return;

  final result = await showRoundEditor(
    context,
    transcript: draft.transcript,
    liveRoom: true,
    initial: RoundDraft(
      kind: draft.kind,
      prompt: draft.prompt,
      options: draft.options,
      correctIndex: draft.correctIndex,
      timeLimitSeconds: 20,
    ),
  );
  if (result == null || !context.mounted) return;

  final container = ProviderScope.containerOf(context, listen: false);
  final ok = await container
      .read(hostProvider.notifier)
      .addRound(result.round, playNext: result.playNext);
  if (!context.mounted) return;
  showMessage(
    context,
    ok
        ? (result.playNext ? 'Added. It plays next!' : 'Added to the end of the game.')
        : (container.read(hostProvider).error ?? 'Could not add the round.'),
    error: !ok,
  );
}

class _VoiceRecorderSheet extends ConsumerStatefulWidget {
  const _VoiceRecorderSheet();

  @override
  ConsumerState<_VoiceRecorderSheet> createState() => _VoiceRecorderSheetState();
}

enum _Step { ready, recording, thinking }

class _VoiceRecorderSheetState extends ConsumerState<_VoiceRecorderSheet> {
  static const _maxSeconds = 9;

  final _recorder = VoiceRecorder();
  _Step _step = _Step.ready;
  String? _error;
  Timer? _timer;
  int _elapsed = 0;

  @override
  void dispose() {
    _timer?.cancel();
    if (_step == _Step.recording) _recorder.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    if (!await _recorder.hasPermission()) {
      setState(() => _error = 'Microphone access is needed to speak a question. '
          'Allow it in your browser or phone settings.');
      return;
    }
    try {
      await _recorder.start();
    } catch (e) {
      setState(() => _error = 'Could not start the microphone.');
      return;
    }
    setState(() {
      _step = _Step.recording;
      _elapsed = 0;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _elapsed++);
      if (_elapsed >= _maxSeconds) _stop();
    });
  }

  Future<void> _stop() async {
    if (_step != _Step.recording) return;
    _timer?.cancel();
    setState(() => _step = _Step.thinking);
    final audio = await _recorder.stop();
    if (audio == null || audio.isEmpty) {
      setState(() {
        _step = _Step.ready;
        _error = 'Nothing was recorded. Try again.';
      });
      return;
    }
    final draft = await ref.read(hostProvider.notifier).draftFromVoice(audio);
    if (!mounted) return;
    if (draft == null) {
      setState(() {
        _step = _Step.ready;
        _error = ref.read(hostProvider).error ?? 'Could not understand that.';
      });
      return;
    }
    Navigator.of(context).pop(draft);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final recording = _step == _Step.recording;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Ask the room by voice', style: textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
              'Speak in English, Hindi, Punjabi or another Indian language. For example:\n'
              '"What is the capital of Punjab? Options: Chandigarh, Amritsar or Ludhiana. '
              'The answer is Chandigarh."',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textDim),
            ),
            const SizedBox(height: 24),
            Semantics(
              button: true,
              label: recording ? 'Stop recording' : 'Start recording',
              child: GestureDetector(
                onTap: switch (_step) {
                  _Step.ready => _start,
                  _Step.recording => _stop,
                  _Step.thinking => null,
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: recording ? AppColors.danger : AppColors.accent,
                    boxShadow: [
                      BoxShadow(
                        color: (recording ? AppColors.danger : AppColors.accent).withValues(alpha: 0.6),
                        blurRadius: recording ? 40 : 20,
                        spreadRadius: recording ? 8 : 2,
                      ),
                    ],
                  ),
                  child: _step == _Step.thinking
                      ? const Padding(
                          padding: EdgeInsets.all(36),
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 4),
                        )
                      : Icon(recording ? Icons.stop_rounded : Icons.mic, size: 56, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              switch (_step) {
                _Step.ready => 'Tap to speak',
                _Step.recording => 'Listening… ${_maxSeconds - _elapsed}s left. Tap to finish.',
                _Step.thinking => 'Understanding with Gnani…',
              },
              style: textTheme.titleMedium,
            ),
            if (recording) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _elapsed / _maxSeconds),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger)),
            ],
          ],
        ),
      ),
    );
  }
}
