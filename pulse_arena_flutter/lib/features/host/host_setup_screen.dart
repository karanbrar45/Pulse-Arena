import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../providers/host_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/pulse_background.dart';
import 'host_stage_screen.dart';
import 'round_editor.dart';

/// Pick a ready-made deck or build your own, then open the stage.
class HostSetupScreen extends ConsumerStatefulWidget {
  const HostSetupScreen({super.key});

  @override
  ConsumerState<HostSetupScreen> createState() => _HostSetupScreenState();
}

class _HostSetupScreenState extends ConsumerState<HostSetupScreen> {
  final _title = TextEditingController(text: 'PulseArena Live');
  String _language = 'en-IN';
  final _rounds = <RoundDraft>[];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _openStage(Future<bool> Function() create) async {
    final ok = await create();
    if (!mounted) return;
    if (!ok) {
      showMessage(context, ref.read(hostProvider).error ?? 'Could not create the room.', error: true);
      return;
    }
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const HostStageScreen()),
    );
  }

  Future<void> _addRound([int? editIndex]) async {
    final result = await showRoundEditor(
      context,
      initial: editIndex == null ? null : _rounds[editIndex],
    );
    if (result == null) return;
    setState(() {
      if (editIndex == null) {
        _rounds.add(result.round);
      } else {
        _rounds[editIndex] = result.round;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(hostProvider);
    final notifier = ref.read(hostProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, title: const Text('Host a game')),
      extendBodyBehindAppBar: true,
      body: PulseBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _title,
                          maxLength: 60,
                          decoration: const InputDecoration(labelText: 'Game title', counterText: ''),
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: _language,
                          decoration: const InputDecoration(labelText: 'Narration language (Gnani voice)'),
                          items: [
                            for (final entry in kLanguages.entries)
                              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                          ],
                          onChanged: (v) => setState(() => _language = v ?? 'en-IN'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Start in one tap', style: textTheme.titleLarge),
                  const SizedBox(height: 10),
                  _DeckCard(
                    emoji: '🚀',
                    title: 'Live demo deck',
                    subtitle: '7 rounds: warm-up poll, quizzes on Serverpod, India and cricket, '
                        'a tug of war, and a final vote.',
                    busy: host.busy,
                    onTap: () => _openStage(() => notifier.createFromDeck('demo', _language)),
                  ),
                  const SizedBox(height: 10),
                  _DeckCard(
                    emoji: '🎓',
                    title: 'Classroom check-in',
                    subtitle: 'A confidence poll, two quick quiz questions and a brain-break tug of war.',
                    busy: host.busy,
                    onTap: () => _openStage(() => notifier.createFromDeck('classroom', _language)),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(child: Text('Or build your own', style: textTheme.titleLarge)),
                      TextButton.icon(
                        onPressed: _rounds.length >= 30 ? null : () => _addRound(),
                        icon: const Icon(Icons.add),
                        label: const Text('Add round'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_rounds.isEmpty)
                    const Panel(
                      child: Text(
                        'No rounds yet. Add quizzes, polls and tug-of-war rounds here, or start '
                        'with an empty room and add questions by voice from the stage.',
                        style: TextStyle(color: AppColors.textDim),
                      ),
                    )
                  else
                    ReorderableListView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: true,
                      onReorder: (oldIndex, newIndex) => setState(() {
                        if (newIndex > oldIndex) newIndex--;
                        _rounds.insert(newIndex, _rounds.removeAt(oldIndex));
                      }),
                      children: [
                        for (var i = 0; i < _rounds.length; i++)
                          Card(
                            key: ObjectKey(_rounds[i]),
                            color: AppColors.surface,
                            child: ListTile(
                              leading: Text(
                                switch (_rounds[i].kind) {
                                  RoundKind.quiz => '❓',
                                  RoundKind.poll => '📊',
                                  RoundKind.tug => '🪢',
                                },
                                style: const TextStyle(fontSize: 26),
                              ),
                              title: Text(_rounds[i].prompt, maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                _rounds[i].kind == RoundKind.tug
                                    ? 'Tug of war · 15 s'
                                    : '${_rounds[i].options.length} options · ${_rounds[i].timeLimitSeconds} s',
                              ),
                              onTap: () => _addRound(i),
                              trailing: IconButton(
                                tooltip: 'Delete round',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => setState(() => _rounds.removeAt(i)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: host.busy
                        ? null
                        : () => _openStage(
                              () => notifier.createCustom(_title.text, _language, List.of(_rounds)),
                            ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(_rounds.isEmpty ? 'Open an empty room' : 'Open room with ${_rounds.length} rounds'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeckCard extends StatelessWidget {
  const _DeckCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.busy,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.outline),
          ),
          child: Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 40)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: AppColors.textDim)),
                  ],
                ),
              ),
              busy
                  ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3))
                  : const Icon(Icons.arrow_forward_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
