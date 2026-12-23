import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../domain/models/study_note.dart';
import '../../../core/theme/mnemo_theme.dart';
import '../view_models/notes_view_model.dart';

class NotesPanelView extends StatelessWidget {
  const NotesPanelView({super.key, required this.viewModel});

  final NotesViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final notes = viewModel.filteredNotes;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: viewModel.setSearchQuery,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: 'Filter notes or terms...',
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Copy all as Markdown',
                    onPressed: viewModel.allNotes.isEmpty
                        ? null
                        : () async {
                            final md = viewModel.exportAllAsMarkdown();
                            await Clipboard.setData(ClipboardData(text: md));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Notes copied as Markdown'),
                                ),
                              );
                            }
                          },
                    icon: const Icon(Icons.copy_all_rounded, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Add note manually',
                    onPressed: () => _showAddNoteDialog(context),
                    icon: const Icon(
                      Icons.note_add_outlined,
                      size: 19,
                      color: MnemoColors.cyan,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: notes.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Structured lesson notes appear here automatically as Mnemo teaches.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: MnemoColors.textMuted,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      itemCount: notes.length,
                      itemBuilder: (context, index) {
                        final note = notes[index];
                        final isHighlighted =
                            note.id == viewModel.highlightedNoteId;
                        return _NoteCard(
                          note: note,
                          isHighlighted: isHighlighted,
                          onDelete: () => viewModel.deleteNote(note.id),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showAddNoteDialog(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final summaryCtrl = TextEditingController();
    final bulletsCtrl = TextEditingController();
    final termsCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MnemoColors.midnightBlue,
        title: const Text('New Study Note'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: summaryCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Summary'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: bulletsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Key points (one per line)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: termsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Key terms (comma-separated)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true && titleCtrl.text.trim().isNotEmpty) {
      viewModel.upsertNote(
        title: titleCtrl.text,
        summary: summaryCtrl.text,
        bulletPoints: bulletsCtrl.text
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        keyTerms: termsCtrl.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        createdByAi: false,
      );
    }
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.note,
    required this.isHighlighted,
    required this.onDelete,
  });

  final StudyNote note;
  final bool isHighlighted;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isHighlighted
            ? MnemoColors.amber.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.045),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isHighlighted
              ? MnemoColors.amber
              : MnemoColors.glassBorder,
          width: isHighlighted ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                note.createdByAi ? Icons.auto_awesome : Icons.edit_note_rounded,
                size: 15,
                color: note.createdByAi ? MnemoColors.amber : MnemoColors.cyan,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  note.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: MnemoColors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Delete note',
                onPressed: onDelete,
                icon: const Icon(Icons.close_rounded, size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                color: MnemoColors.textMuted,
              ),
            ],
          ),
          if (note.summary.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              note.summary,
              style: const TextStyle(
                fontSize: 12.5,
                color: MnemoColors.textSecondary,
              ),
            ),
          ],
          if (note.bulletPoints.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final point in note.bulletPoints)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '• ',
                      style: TextStyle(
                        color: MnemoColors.cyan,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        point,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: MnemoColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (note.keyTerms.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: note.keyTerms
                  .map(
                    (term) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: MnemoColors.purple.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: MnemoColors.purple.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        term,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFD8B4FE),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}
