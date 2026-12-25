import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../../core/constants.dart';
import '../../core/ui.dart';

/// What the editor returns: the round, and whether to play it next.
class RoundEditResult {
  const RoundEditResult(this.round, {this.playNext = false});

  final RoundDraft round;
  final bool playNext;
}

/// Opens the round editor as a bottom sheet.
///
/// With [liveRoom] the sheet offers "Play next" and "Add to end" instead of
/// a single "Save".
Future<RoundEditResult?> showRoundEditor(
  BuildContext context, {
  RoundDraft? initial,
  String? transcript,
  bool liveRoom = false,
}) {
  return showModalBottomSheet<RoundEditResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: RoundEditor(initial: initial, transcript: transcript, liveRoom: liveRoom),
    ),
  );
}

class RoundEditor extends StatefulWidget {
  const RoundEditor({super.key, this.initial, this.transcript, this.liveRoom = false});

  final RoundDraft? initial;
  final String? transcript;
  final bool liveRoom;

  @override
  State<RoundEditor> createState() => _RoundEditorState();
}

class _RoundEditorState extends State<RoundEditor> {
  late RoundKind _kind = widget.initial?.kind ?? RoundKind.quiz;
  late final _prompt = TextEditingController(text: widget.initial?.prompt ?? '');
  late final List<TextEditingController> _options = [
    for (var i = 0; i < 4; i++)
      TextEditingController(
        text: (widget.initial?.options.length ?? 0) > i ? widget.initial!.options[i] : '',
      ),
  ];
  late int? _correct = widget.initial?.correctIndex;
  late double _seconds = (widget.initial?.timeLimitSeconds ?? 20).clamp(5, 60).toDouble();
  String? _error;

  @override
  void dispose() {
    _prompt.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  /// Same rules as the server, checked here first for instant feedback.
  RoundDraft? _build() {
    if (_kind == RoundKind.tug) {
      return RoundDraft(
        kind: RoundKind.tug,
        prompt: _prompt.text.trim().isEmpty
            ? 'Tug of war! Tap as fast as you can!'
            : _prompt.text.trim(),
        options: ['Team Red', 'Team Blue'],
        timeLimitSeconds: 15,
      );
    }
    final prompt = _prompt.text.trim();
    if (prompt.isEmpty) {
      setState(() => _error = 'Write a question.');
      return null;
    }
    final filled = <int>[];
    for (var i = 0; i < 4; i++) {
      if (_options[i].text.trim().isNotEmpty) filled.add(i);
    }
    if (filled.length < 2) {
      setState(() => _error = 'Add at least 2 options.');
      return null;
    }
    int? correct;
    if (_kind == RoundKind.quiz) {
      if (_correct == null || !filled.contains(_correct)) {
        setState(() => _error = 'Tap the circle next to the correct answer.');
        return null;
      }
      correct = filled.indexOf(_correct!);
    }
    return RoundDraft(
      kind: _kind,
      prompt: prompt,
      options: [for (final i in filled) _options[i].text.trim()],
      correctIndex: correct,
      timeLimitSeconds: _seconds.round(),
    );
  }

  void _save({bool playNext = false}) {
    final round = _build();
    if (round != null) Navigator.of(context).pop(RoundEditResult(round, playNext: playNext));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (widget.transcript != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('🎙️', style: TextStyle(fontSize: 20)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '"${widget.transcript}"',
                        style: const TextStyle(color: AppColors.textDim, fontStyle: FontStyle.italic),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            SegmentedButton<RoundKind>(
              segments: const [
                ButtonSegment(value: RoundKind.quiz, label: Text('Quiz'), icon: Icon(Icons.quiz)),
                ButtonSegment(value: RoundKind.poll, label: Text('Poll'), icon: Icon(Icons.bar_chart)),
                ButtonSegment(value: RoundKind.tug, label: Text('Tug of war'), icon: Icon(Icons.sports_kabaddi)),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() {
                _kind = s.first;
                _error = null;
              }),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _prompt,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              style: textTheme.titleMedium,
              decoration: InputDecoration(
                labelText: _kind == RoundKind.tug ? 'Instruction (optional)' : 'Question',
              ),
            ),
            if (_kind != RoundKind.tug) ...[
              const SizedBox(height: 8),
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.options[i],
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          kOptionLetters[i],
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _options[i],
                          maxLength: 60,
                          decoration: InputDecoration(
                            hintText: i < 2 ? 'Option ${kOptionLetters[i]}' : 'Option ${kOptionLetters[i]} (optional)',
                            counterText: '',
                          ),
                        ),
                      ),
                      if (_kind == RoundKind.quiz)
                        IconButton(
                          tooltip: 'Mark as correct',
                          onPressed: () => setState(() => _correct = i),
                          icon: Icon(
                            _correct == i ? Icons.check_circle : Icons.radio_button_unchecked,
                            color: _correct == i ? AppColors.success : AppColors.textDim,
                          ),
                        ),
                    ],
                  ),
                ),
              Row(
                children: [
                  const Icon(Icons.timer_outlined, color: AppColors.textDim),
                  Expanded(
                    child: Slider(
                      value: _seconds,
                      min: 5,
                      max: 60,
                      divisions: 11,
                      label: '${_seconds.round()} s',
                      onChanged: (v) => setState(() => _seconds = v),
                    ),
                  ),
                  Text('${_seconds.round()} s'),
                ],
              ),
            ] else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Players are split into Team Red and Team Blue. After a 3-second '
                  'countdown they tap for 15 seconds. The winning team gets 400 points each.',
                  style: TextStyle(color: AppColors.textDim),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
            const SizedBox(height: 16),
            if (widget.liveRoom)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _save(),
                      child: const Text('Add to end'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _save(playNext: true),
                      child: const Text('Play next'),
                    ),
                  ),
                ],
              )
            else
              FilledButton(onPressed: () => _save(), child: const Text('Save round')),
          ],
        ),
      ),
    );
  }
}
