import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _account;
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _support = [];
  final _message = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(repoProvider);
      final account = await repo.catalogAccount();
      final customerId = account['customer_id'] as String?;
      final support = customerId == null
          ? <Map<String, dynamic>>[]
          : await repo.catalogSupport(customerId);
      final requests = await repo.catalogRequests();
      if (!mounted) return;
      setState(() {
        _account = account;
        _support = support;
        _requests = requests;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _sendMessage() async {
    final text = _message.text.trim();
    final customerId = _account?['customer_id'] as String?;
    if (text.isEmpty || customerId == null) return;
    await ref.read(repoProvider).sendCatalogSupportMessage(customerId, text);
    _message.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ListView(
        children: [
          SectionCard(
            title: 'تعذر تحميل الحساب',
            child: Text(_error!),
          ),
        ],
      );
    }
    final favorites = (_account?['favorites'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final viewings = (_account?['viewings'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final customerId = _account?['customer_id'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader('حسابي'),
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'حجوزاتي'),
            Tab(text: 'المفضلة'),
            Tab(text: 'طلباتي'),
            Tab(text: 'الدعم'),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _ViewingsTab(viewings: viewings),
              _FavoritesTab(favorites: favorites),
              _RequestsTab(requests: _requests),
              _SupportTab(
                support: _support,
                customerId: customerId,
                message: _message,
                onSend: _sendMessage,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ViewingsTab extends StatelessWidget {
  const _ViewingsTab({required this.viewings});
  final List<Map<String, dynamic>> viewings;

  @override
  Widget build(BuildContext context) {
    if (viewings.isEmpty) {
      return const Center(child: Text('لا توجد حجوزات معاينة'));
    }
    return ListView.separated(
      itemCount: viewings.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final item = viewings[index];
        return SectionCard(
          title: '${item['code']}',
          trailing: StatusChip('${item['status']}'),
          child: Column(
            children: [
              InfoRow('الوحدة', '${item['unit_code'] ?? '-'}'),
              InfoRow('المشروع', '${item['project_name'] ?? '-'}'),
              InfoRow('الموعد', '${item['starts_at'] ?? '-'}'),
            ],
          ),
        );
      },
    );
  }
}

class _FavoritesTab extends StatelessWidget {
  const _FavoritesTab({required this.favorites});
  final List<Map<String, dynamic>> favorites;

  @override
  Widget build(BuildContext context) {
    if (favorites.isEmpty) {
      return const Center(child: Text('لا توجد وحدات مفضلة'));
    }
    return ListView.separated(
      itemCount: favorites.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final item = favorites[index];
        return SectionCard(
          title: '${item['code']}',
          trailing: const Icon(Icons.favorite, size: 18),
          child: Column(
            children: [
              InfoRow('المشروع', '${item['project_name'] ?? '-'}'),
              InfoRow('أضيفت في', '${item['created_at'] ?? '-'}'),
            ],
          ),
        );
      },
    );
  }
}

class _RequestsTab extends StatelessWidget {
  const _RequestsTab({required this.requests});
  final List<Map<String, dynamic>> requests;

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) {
      return const Center(child: Text('لا توجد طلبات أسعار'));
    }
    return ListView.separated(
      itemCount: requests.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final item = requests[index];
        return SectionCard(
          title: '${item['code']}',
          trailing: StatusChip('${item['status']}'),
          child: Column(
            children: [
              InfoRow('السبب', '${item['reason']}'),
              InfoRow(
                'الوحدات',
                '${item['unit_count'] ?? 0}',
              ),
              InfoRow('الحالة', '${item['status']}'),
              if (item['decision_note'] != null)
                InfoRow('قرار الفريق', '${item['decision_note']}'),
            ],
          ),
        );
      },
    );
  }
}

class _SupportTab extends StatelessWidget {
  const _SupportTab({
    required this.support,
    required this.customerId,
    required this.message,
    required this.onSend,
  });
  final List<Map<String, dynamic>> support;
  final String? customerId;
  final TextEditingController message;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    final messages = <Map<String, dynamic>>[];
    for (final thread in support) {
      messages.addAll(
        (thread['messages'] as List? ?? const []).cast<Map<String, dynamic>>(),
      );
    }
    return Column(
      children: [
        Expanded(
          child: messages.isEmpty
              ? const Center(child: Text('لا توجد محادثات دعم'))
              : ListView.builder(
                  itemCount: messages.length,
                  itemBuilder: (_, index) {
                    final item = messages[index];
                    final isCustomer = item['author'] == 'customer';
                    return Align(
                      alignment: isCustomer
                          ? AlignmentDirectional.centerEnd
                          : AlignmentDirectional.centerStart,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isCustomer ? 'أنت' : 'فريق الدعم',
                                  style:
                                      Theme.of(context).textTheme.labelMedium,
                                ),
                                const SizedBox(height: 4),
                                Text('${item['body']}'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: message,
                enabled: customerId != null,
                maxLines: 3,
                decoration:
                    const InputDecoration(hintText: 'اكتب رسالتك للدعم'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: customerId == null ? null : onSend,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ],
    );
  }
}
