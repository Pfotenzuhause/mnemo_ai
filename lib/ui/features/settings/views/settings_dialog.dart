import 'package:flutter/material.dart';

import '../../../../data/repositories/api_key_pool_repository.dart';
import '../../../../data/services/gemini_client.dart';
import '../../../../domain/models/api_key_entry.dart';
import '../../../core/theme/mnemo_theme.dart';

/// Settings modal for managing up to 10 rotating Gemini API keys & token-saver options.
class SettingsDialog extends StatefulWidget {
  const SettingsDialog({
    super.key,
    required this.keyPool,
    required this.geminiClient,
  });

  final ApiKeyPoolRepository keyPool;
  final GeminiClient geminiClient;

  static Future<void> show(
    BuildContext context, {
    required ApiKeyPoolRepository keyPool,
    required GeminiClient geminiClient,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => SettingsDialog(
        keyPool: keyPool,
        geminiClient: geminiClient,
      ),
    );
  }

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _labelController = TextEditingController();
  bool _obscureKey = true;
  String? _verifyingId;
  String? _feedback;

  @override
  void dispose() {
    _keyController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _addSingleKey() async {
    final err = await widget.keyPool.addKey(
      _keyController.text,
      label: _labelController.text,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _feedback = err);
    } else {
      _keyController.clear();
      _labelController.clear();
      setState(() => _feedback = 'API key added to rotation pool.');
    }
  }

  Future<void> _showBulkPasteDialog() async {
    final bulkCtrl = TextEditingController();
    final pasted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MnemoColors.midnightBlue,
        title: const Text('Bulk Add Gemini Keys (Up to 10)'),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: bulkCtrl,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: 'Paste up to 10 Gemini API keys (one per line or comma-separated)',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, bulkCtrl.text),
            child: const Text('Import Keys'),
          ),
        ],
      ),
    );

    if (pasted != null && pasted.trim().isNotEmpty) {
      final parts = pasted.split(RegExp(r'[\s,;]+'));
      final added = await widget.keyPool.addKeysBulk(parts);
      if (mounted) {
        setState(() => _feedback = 'Imported $added new Gemini API key(s).');
      }
    }
  }

  Future<void> _verifyKey(ApiKeyEntry entry) async {
    setState(() {
      _verifyingId = entry.id;
      _feedback = null;
    });
    try {
      await widget.geminiClient.verifyApiKey(entry.apiKey);
      await widget.keyPool.resetKeyHealth(entry.id);
      if (mounted) {
        setState(() => _feedback = '${entry.label} verified and ready.');
      }
    } on GeminiApiException catch (e) {
      await widget.keyPool.recordFailure(
        keyId: entry.id,
        status: e.toKeyStatus(),
        errorMessage: e.message,
      );
      if (mounted) {
        setState(() => _feedback = '${entry.label}: ${e.message}');
      }
    } finally {
      if (mounted) {
        setState(() => _verifyingId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: MnemoColors.midnightBlue,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: MnemoColors.glassBorder),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 720),
        child: ListenableBuilder(
          listenable: widget.keyPool,
          builder: (context, _) {
            final keys = widget.keyPool.keys;
            final stats = widget.keyPool.tokenStats;

            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.tune_rounded, color: MnemoColors.cyan),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Gemini Key Pool & Token Efficiency',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildTokenTelemetry(stats),
                          const SizedBox(height: 14),
                          _buildModelAndSaverSection(),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Text(
                                'API Key Rotation Pool (${keys.length}/${ApiKeyPoolRepository.maxKeys})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: widget.keyPool.canAddMore
                                    ? _showBulkPasteDialog
                                    : null,
                                icon: const Icon(Icons.playlist_add, size: 17),
                                label: const Text('Bulk Paste'),
                              ),
                              if (keys.isNotEmpty)
                                TextButton(
                                  onPressed: widget.keyPool.resetAllHealth,
                                  child: const Text('Reset Health'),
                                ),
                            ],
                          ),
                          const Text(
                            'If any key hits rate limits or quota exhaustion, Mnemo automatically rotates to the next healthy key.',
                            style: TextStyle(
                              fontSize: 12,
                              color: MnemoColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (widget.keyPool.canAddMore) _buildAddKeyRow(),
                          if (_feedback != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _feedback!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: MnemoColors.cyan,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          if (keys.isEmpty)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.04),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: MnemoColors.glassBorder),
                              ),
                              child: const Text(
                                'No Gemini API keys saved yet. Paste your first key above to start.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: MnemoColors.textSecondary,
                                ),
                              ),
                            )
                          else
                            for (final entry in keys) _buildKeyTile(entry),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTokenTelemetry(TokenUsageStats stats) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: [
            MnemoColors.cyan.withValues(alpha: 0.12),
            MnemoColors.purple.withValues(alpha: 0.12),
          ],
        ),
        border: Border.all(color: MnemoColors.glassBorder),
      ),
      child: Wrap(
        spacing: 18,
        runSpacing: 8,
        children: [
          _metric('Prompt Tokens', '${stats.promptTokens}', MnemoColors.cyan),
          _metric('Output Tokens', '${stats.outputTokens}', MnemoColors.purple),
          _metric('Cache Hits', '${stats.cachedHits}', MnemoColors.turquoise),
          _metric(
            'Est. Tokens Saved',
            '${stats.estimatedSavedTokens}',
            MnemoColors.emerald,
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: MnemoColors.textSecondary),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildModelAndSaverSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MnemoColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: widget.keyPool.tokenSaverEnabled,
            onChanged: widget.keyPool.setTokenSaverEnabled,
            title: const Text(
              'Token-Saver Mode (Recommended)',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Compacts chat history to 4 turns, disables hidden thinking tokens on Flash, and caches repeated queries.',
              style: TextStyle(fontSize: 11.5, color: MnemoColors.textSecondary),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Gemini Model Tier',
            style: TextStyle(fontSize: 12, color: MnemoColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: GeminiModelTier.values.map((tier) {
              final selected = widget.keyPool.modelTier == tier;
              return ChoiceChip(
                label: Text('${tier.displayName} (${tier.id})'),
                selected: selected,
                onSelected: (_) => widget.keyPool.setModelTier(tier),
                selectedColor: MnemoColors.cyan.withValues(alpha: 0.22),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildAddKeyRow() {
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: TextField(
            controller: _labelController,
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(hintText: 'Label'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _keyController,
            obscureText: _obscureKey,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'AIzaSy... (Gemini API Key)',
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
                icon: Icon(
                  _obscureKey ? Icons.visibility_off : Icons.visibility,
                  size: 18,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _addSingleKey,
          child: const Text('Add'),
        ),
      ],
    );
  }

  Widget _buildKeyTile(ApiKeyEntry entry) {
    final badgeColor = switch (entry.status) {
      ApiKeyStatus.ready => MnemoColors.emerald,
      ApiKeyStatus.rateLimited => MnemoColors.amber,
      ApiKeyStatus.quotaExhausted => MnemoColors.rose,
      ApiKeyStatus.invalid => MnemoColors.rose,
      ApiKeyStatus.disabled => MnemoColors.textMuted,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.045),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MnemoColors.glassBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      entry.label,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        entry.status.label,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${entry.maskedKey} • ${entry.requestsCount} reqs • ${entry.tokensUsed} tokens',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: MnemoColors.textSecondary,
                  ),
                ),
                if (entry.lastError != null && entry.lastError!.isNotEmpty)
                  Text(
                    entry.lastError!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: MnemoColors.rose),
                  ),
              ],
            ),
          ),
          if (_verifyingId == entry.id)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            IconButton(
              tooltip: 'Verify key (0 tokens)',
              onPressed: () => _verifyKey(entry),
              icon: const Icon(Icons.verified_outlined, size: 18),
            ),
          IconButton(
            tooltip: entry.status == ApiKeyStatus.disabled
                ? 'Enable key'
                : 'Disable key',
            onPressed: () => widget.keyPool.toggleDisabled(entry.id),
            icon: Icon(
              entry.status == ApiKeyStatus.disabled
                  ? Icons.play_circle_outline
                  : Icons.pause_circle_outline,
              size: 18,
            ),
          ),
          IconButton(
            tooltip: 'Remove key',
            onPressed: () => widget.keyPool.removeKey(entry.id),
            icon: const Icon(Icons.delete_outline, size: 18),
            color: MnemoColors.rose,
          ),
        ],
      ),
    );
  }
}
