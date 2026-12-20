import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/auth.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';

class CustomerChatScreen extends ConsumerStatefulWidget {
  const CustomerChatScreen({super.key});

  @override
  ConsumerState<CustomerChatScreen> createState() => _CustomerChatScreenState();
}

class _CustomerChatScreenState extends ConsumerState<CustomerChatScreen> {
  final _message = TextEditingController();
  final _scroll = ScrollController();
  Conversation? _conversation;
  bool _loading = false;
  bool _sending = false;
  bool _guestMessageUsed = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(accountProvider)?.role == 'customer') {
      _loadCustomerConversation();
    }
  }

  @override
  void dispose() {
    _message.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadCustomerConversation() async {
    setState(() => _loading = true);
    try {
      final conversations = await ref.read(repoProvider).myConversations();
      if (conversations.isNotEmpty && mounted) {
        setState(() => _conversation = conversations.last);
      }
    } on ApiException catch (error) {
      if (mounted) snack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.isEmpty || _sending) return;
    final customer = ref.read(accountProvider)?.role == 'customer';
    if (!customer && _guestMessageUsed) {
      _showSignUpRequired();
      return;
    }
    setState(() => _sending = true);
    _message.clear();
    try {
      if (customer) {
        var conversation = _conversation;
        conversation ??= await ref.read(repoProvider).openMyConversation();
        conversation = await ref
            .read(repoProvider)
            .myConversationMessage(conversation.id, text);
        if (mounted) setState(() => _conversation = conversation);
      } else {
        final response = await ref.read(repoProvider).sendGuestMessage(
              text,
              ref.read(guestTokenProvider),
            );
        final token = response['guest_token'] as String;
        await saveGuestToken(ref, token);
        final conversation = Conversation.fromJson(
          response['conversation'] as Map<String, dynamic>,
        );
        if (mounted) {
          setState(() {
            _conversation = conversation;
            _guestMessageUsed = true;
          });
        }
      }
      _scrollToEnd();
    } on ApiException catch (error) {
      if (mounted) {
        if (error.code == 'sign_up_required' ||
            error.code == 'guest_session_expired') {
          setState(() => _guestMessageUsed = true);
          _showSignUpRequired();
        } else {
          snack(context, error.message, error: true);
        }
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showSignUpRequired() {
    snack(context, context.tr('guest_message_limit'));
    ref.read(publicSectionProvider.notifier).state = 'login';
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isCustomer = ref.watch(accountProvider)?.role == 'customer';
    final messages = _conversation?.messages ?? const <ChatMessage>[];
    return Column(
      children: [
        PageHeader(context.tr('nav_chat')),
        if (!isCustomer)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(context.tr('guest_chat_notice'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : messages.isEmpty
                  ? Center(child: Text(context.tr('chat_welcome')))
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(8),
                      itemCount: messages.length,
                      itemBuilder: (_, index) {
                        final item = messages[index];
                        final fromUser = item.role == 'user';
                        return Align(
                          alignment: fromUser
                              ? AlignmentDirectional.centerEnd
                              : AlignmentDirectional.centerStart,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 720),
                            child: Card(
                              color: fromUser
                                  ? Theme.of(context)
                                      .colorScheme
                                      .primaryContainer
                                  : null,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.text),
                                    for (final citation in item.citations)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Text(
                                          '${context.tr('chat_citations')}: ${citation.source}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ),
                                    for (final gap in item.moduleGaps)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Text(
                                          '${context.tr('chat_module_gaps')}: ${context.tr(gap)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
        if (!isCustomer && _guestMessageUsed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(context.tr('guest_message_limit')),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _message,
                enabled: isCustomer || !_guestMessageUsed,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  labelText: context.tr('message_hint'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed:
                  _sending || (!isCustomer && _guestMessageUsed) ? null : _send,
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
}
