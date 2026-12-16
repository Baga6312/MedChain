import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/shared/network/api_client.dart';

class AssistantMessage {
  const AssistantMessage({required this.role, required this.text});

  final String role;
  final String text;

  factory AssistantMessage.fromJson(Map<String, dynamic> json) {
    return AssistantMessage(
      role: json['role'] as String? ?? 'assistant',
      text: json['text'] as String? ?? '',
    );
  }
}

final assistantMessagesProvider =
    FutureProvider.autoDispose<List<AssistantMessage>>((ref) async {
  final response = await ref
      .watch(apiClientProvider)
      .get<List<dynamic>>('/assistant/messages/');
  return (response.data ?? const [])
      .whereType<Map<String, dynamic>>()
      .map(AssistantMessage.fromJson)
      .toList();
});

class AiAssistantPage extends ConsumerStatefulWidget {
  const AiAssistantPage({super.key});

  @override
  ConsumerState<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _AiAssistantPageState extends ConsumerState<AiAssistantPage> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final labels = AppLocalizations.of(context)!;
    final question = _controller.text.trim();
    if (question.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      // The key stays in the backend; only the question and locale are sent.
      await ref.read(apiClientProvider).post(
            '/assistant/availability/',
            data: {
              'question': question,
              'locale': Localizations.localeOf(context).languageCode,
            },
          );
      _controller.clear();
      ref.invalidate(assistantMessagesProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(labels.assistantError)),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    final messages = ref.watch(assistantMessagesProvider);
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(labels.assistant),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: messages.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => Center(child: Text(labels.assistantError)),
                data: (items) {
                  if (items.isEmpty) {
                    return Center(child: Text(labels.empty));
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final isUser = item.role == 'user';
                      return Align(
                        alignment: isUser
                            ? (isRtl ? Alignment.centerLeft : Alignment.centerRight)
                            : (isRtl ? Alignment.centerRight : Alignment.centerLeft),
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(12),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.8,
                          ),
                          decoration: BoxDecoration(
                            color: isUser
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            item.text,
                            style: TextStyle(
                              color: isUser
                                  ? Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer
                                  : Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            if (_sending)
              const LinearProgressIndicator(minHeight: 2),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !_sending,
                      maxLines: 3,
                      minLines: 1,
                      decoration: InputDecoration(
                        hintText: labels.assistantHint,
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: labels.assistantSend,
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
