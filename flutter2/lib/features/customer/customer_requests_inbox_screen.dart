import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/widgets.dart';

const _requestStatuses = ['open', 'in_review', 'resolved', 'dismissed'];

final staffCustomerRequestsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(repoProvider).customerRequestInbox(),
);

class CustomerRequestsInboxScreen extends ConsumerStatefulWidget {
  const CustomerRequestsInboxScreen({super.key});

  @override
  ConsumerState<CustomerRequestsInboxScreen> createState() =>
      _CustomerRequestsInboxScreenState();
}

class _CustomerRequestsInboxScreenState
    extends ConsumerState<CustomerRequestsInboxScreen> {
  final _search = TextEditingController();
  String _query = '';
  String? _status;
  final Set<int> _updating = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _updateStatus(int id, String status) async {
    setState(() => _updating.add(id));
    try {
      await ref.read(repoProvider).updateCustomerRequestStatus(id, status);
      ref.invalidate(staffCustomerRequestsProvider);
      if (mounted) snack(context, context.tr('saved'));
    } on ApiException catch (error) {
      if (mounted) snack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _updating.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          PageHeader(context.tr('nav_customer_requests'), actions: [
            IconButton(
              tooltip: context.tr('retry'),
              onPressed: () => ref.invalidate(staffCustomerRequestsProvider),
              icon: const Icon(Icons.refresh),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: 280,
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      labelText: context.tr('search'),
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _status,
                    isExpanded: true,
                    decoration:
                        InputDecoration(labelText: context.tr('status')),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(context.tr('all')),
                      ),
                      for (final status in _requestStatuses)
                        DropdownMenuItem<String?>(
                          value: status,
                          child: Text(context.tr(status)),
                        ),
                    ],
                    onChanged: (value) => setState(() => _status = value),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: AsyncBody<List<Json>>(
              value: ref.watch(staffCustomerRequestsProvider),
              onRetry: () => ref.invalidate(staffCustomerRequestsProvider),
              builder: (requests) {
                final filtered = requests.where((request) {
                  final status = request['status'] as String;
                  final searchable = [
                    request['message'],
                    request['customer_name'],
                    request['customer_email'],
                    request['account_id'],
                  ].whereType<Object>().join(' ').toLowerCase();
                  final matchesStatus = _status == null || status == _status;
                  final matchesText =
                      _query.isEmpty || searchable.contains(_query);
                  return matchesStatus && matchesText;
                }).toList();
                if (filtered.isEmpty) {
                  return Center(
                      child: Text(context.tr('no_matching_requests')));
                }
                return ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final request = filtered[index];
                    final id = request['id'] as int;
                    final status = request['status'] as String;
                    final propertyId = request['property_id'] as int?;
                    final customerName = request['customer_name'] as String? ??
                        '${context.tr('customer')} #${request['account_id']}';
                    return Card(
                      child: ListTile(
                        isThreeLine: true,
                        title: Text(
                          [
                            customerName,
                            if (propertyId != null)
                              '${context.tr('property')} #$propertyId',
                          ].join(' · '),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(request['message'] as String),
                              if (request['customer_email'] is String)
                                Text(
                                  request['customer_email'] as String,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              const SizedBox(height: 4),
                              Text(
                                request['created_at']?.toString() ?? '',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        trailing: SizedBox(
                          width: 150,
                          child: _updating.contains(id)
                              ? const Center(
                                  child: SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  ),
                                )
                              : DropdownButton<String>(
                                  value: status,
                                  isExpanded: true,
                                  items: [
                                    for (final value in _requestStatuses)
                                      DropdownMenuItem(
                                        value: value,
                                        child: Text(context.tr(value)),
                                      ),
                                  ],
                                  onChanged: (value) {
                                    if (value != null && value != status) {
                                      _updateStatus(id, value);
                                    }
                                  },
                                ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      );
}
