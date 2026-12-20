import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/widgets.dart';

final staffSupportInboxProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(repoProvider).supportInbox(),
);

class StaffSupportScreen extends ConsumerStatefulWidget {
  const StaffSupportScreen({super.key});

  @override
  ConsumerState<StaffSupportScreen> createState() => _StaffSupportScreenState();
}

class _StaffSupportScreenState extends ConsumerState<StaffSupportScreen> {
  final _reply = TextEditingController();
  int? _selectedThreadId;
  bool _sending = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send(int threadId) async {
    if (_reply.text.trim().isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(repoProvider).replyToSupport(threadId, _reply.text.trim());
      _reply.clear();
      ref.invalidate(staffSupportInboxProvider);
    } on ApiException catch (error) {
      if (mounted) snack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inbox = ref.watch(staffSupportInboxProvider);
    return Column(
      children: [
        PageHeader(context.tr('support_inbox')),
        Expanded(
          child: AsyncBody<List<Json>>(
            value: inbox,
            onRetry: () => ref.invalidate(staffSupportInboxProvider),
            builder: (threads) {
              if (threads.isEmpty) {
                return Center(child: Text(context.tr('support_no_threads')));
              }
              final selected = threads.where(
                (thread) => thread['id'] == _selectedThreadId,
              );
              final thread = selected.isEmpty ? threads.first : selected.first;
              if (_selectedThreadId != thread['id']) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    setState(() => _selectedThreadId = thread['id'] as int);
                  }
                });
              }
              final messages = (thread['messages'] as List).cast<Json>();
              final width = MediaQuery.of(context).size.width;
              final threadList = _threadList(threads, thread['id'] as int);
              final conversation = _conversation(thread, messages);
              if (width < 700) {
                return Column(
                  children: [
                    SizedBox(height: 180, child: threadList),
                    const Divider(height: 1),
                    Expanded(child: conversation),
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(width: 300, child: threadList),
                  const VerticalDivider(width: 1),
                  Expanded(child: conversation),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _threadList(List<Json> threads, int selectedId) => ListView.builder(
        itemCount: threads.length,
        itemBuilder: (_, index) {
          final thread = threads[index];
          final id = thread['id'] as int;
          final messages = (thread['messages'] as List).cast<Json>();
          final lastMessage = messages.isEmpty
              ? context.tr('support_empty')
              : messages.last['text'] as String;
          return ListTile(
            selected: id == selectedId,
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text('${context.tr('customer')} #${thread['account_id']}'),
            subtitle:
                Text(lastMessage, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => setState(() => _selectedThreadId = id),
          );
        },
      );

  Widget _conversation(Json thread, List<Json> messages) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                '${context.tr('customer')} #${thread['account_id']}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: messages.length,
              itemBuilder: (_, index) {
                final message = messages[index];
                final mine = message['sender_role'] == 'staff';
                return Align(
                  alignment: mine
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: Card(
                    color: mine
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(message['text'] as String),
                    ),
                  ),
                );
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _reply,
                  minLines: 1,
                  maxLines: 4,
                  decoration:
                      InputDecoration(labelText: context.tr('message_hint')),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : () => _send(thread['id'] as int),
                icon: _sending
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
              ),
            ],
          ),
        ],
      );
}
