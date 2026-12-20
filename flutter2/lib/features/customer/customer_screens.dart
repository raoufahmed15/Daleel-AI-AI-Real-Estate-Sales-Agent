import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/auth.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/widgets.dart';

final marketPropertiesProvider =
    FutureProvider.autoDispose.family<PageResult<Property>, String>(
  (ref, market) => ref.watch(repoProvider).properties({
    'market': market,
    'availability': 'available',
    'sort': 'id',
  }),
);

typedef CatalogFilters = ({
  String market,
  String query,
  String? location,
  String? propertyType,
  int? minPrice,
  int? maxPrice,
  int? minBedrooms,
  String sort,
  int offset,
});

const _catalogPageSize = 24;

final catalogPropertiesProvider =
    FutureProvider.autoDispose.family<PageResult<Property>, CatalogFilters>(
  (ref, filters) => ref.watch(repoProvider).properties({
    'market': filters.market,
    'availability': 'available',
    'q': filters.query,
    'location': filters.location,
    'property_type': filters.propertyType,
    'min_price': filters.minPrice,
    'max_price': filters.maxPrice,
    'min_bedrooms': filters.minBedrooms,
    'sort': filters.sort,
    'limit': _catalogPageSize,
    'offset': filters.offset,
  }),
);

final customerPropertyProvider =
    FutureProvider.autoDispose.family<Property, int>(
  (ref, id) => ref.watch(repoProvider).property(id),
);

final customerFavoriteStateProvider =
    FutureProvider.autoDispose.family<bool, int>((ref, id) async {
  final favorites = await ref.watch(repoProvider).myFavorites();
  return favorites.any((property) => property.id == id);
});

final customerFavoritesProvider = FutureProvider.autoDispose<List<Property>>(
  (ref) => ref.watch(repoProvider).myFavorites(),
);

final customerViewingsProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(repoProvider).myViewings(),
);

final customerRequestsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(repoProvider).myRequests(),
);

final customerSupportProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(repoProvider).mySupport(),
);

class CustomerHomeScreen extends ConsumerWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final properties = ref.watch(marketPropertiesProvider('sale'));
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(context.tr('home_title'),
            style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text(context.tr('home_subtitle')),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MarketCard(
              title: context.tr('market_sale'),
              icon: Icons.sell_outlined,
              onTap: () =>
                  ref.read(publicSectionProvider.notifier).state = 'sale',
            ),
            _MarketCard(
              title: context.tr('market_rent'),
              icon: Icons.key_outlined,
              onTap: () =>
                  ref.read(publicSectionProvider.notifier).state = 'rent',
            ),
            _MarketCard(
              title: context.tr('market_land'),
              icon: Icons.landscape_outlined,
              onTap: () =>
                  ref.read(publicSectionProvider.notifier).state = 'land',
            ),
            _MarketCard(
              title: context.tr('nav_projects'),
              icon: Icons.location_city_outlined,
              onTap: () =>
                  ref.read(publicSectionProvider.notifier).state = 'projects',
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text(context.tr('featured_properties'),
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        SizedBox(
          height: 330,
          child: AsyncBody<PageResult<Property>>(
            value: properties,
            onRetry: () => ref.invalidate(marketPropertiesProvider('sale')),
            builder: (page) => page.items.isEmpty
                ? Center(child: Text(context.tr('empty_catalog')))
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: page.items.length > 8 ? 8 : page.items.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, index) => SizedBox(
                      width: 280,
                      child: _PropertyCard(
                        property: page.items[index],
                        onTap: () => _openProperty(ref, page.items[index].id),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _MarketCard extends StatelessWidget {
  const _MarketCard({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 190,
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(title)),
                const Icon(Icons.arrow_forward_ios, size: 14),
              ]),
            ),
          ),
        ),
      );
}

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key, required this.market});

  final String market;

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final _search = TextEditingController();
  final _location = TextEditingController();
  final _minPrice = TextEditingController();
  final _maxPrice = TextEditingController();
  final _minBedrooms = TextEditingController();
  String? _propertyType;
  String _sort = 'id';
  late CatalogFilters _filters;

  @override
  void initState() {
    super.initState();
    _filters = _currentFilters();
  }

  CatalogFilters _currentFilters() => (
        market: widget.market,
        query: _search.text.trim(),
        location: _location.text.trim().isEmpty ? null : _location.text.trim(),
        propertyType: _propertyType,
        minPrice: parseInt(_minPrice.text),
        maxPrice: parseInt(_maxPrice.text),
        minBedrooms: parseInt(_minBedrooms.text),
        sort: _sort,
        offset: 0,
      );

  void _applyFilters() {
    setState(() {
      _filters = _currentFilters();
    });
  }

  void _setPageOffset(int offset) {
    setState(() {
      _filters = (
        market: _filters.market,
        query: _filters.query,
        location: _filters.location,
        propertyType: _filters.propertyType,
        minPrice: _filters.minPrice,
        maxPrice: _filters.maxPrice,
        minBedrooms: _filters.minBedrooms,
        sort: _filters.sort,
        offset: offset,
      );
    });
  }

  void _removeFilter(String key) {
    final current = _filters;
    final next = (
      market: current.market,
      query: key == 'query' ? '' : current.query,
      location: key == 'location' ? null : current.location,
      propertyType: key == 'property_type' ? null : current.propertyType,
      minPrice: key == 'min_price' ? null : current.minPrice,
      maxPrice: key == 'max_price' ? null : current.maxPrice,
      minBedrooms: key == 'min_bedrooms' ? null : current.minBedrooms,
      sort: key == 'sort' ? 'id' : current.sort,
      offset: 0,
    );
    _search.text = next.query;
    _location.text = next.location ?? '';
    _propertyType = next.propertyType;
    _minPrice.text = next.minPrice?.toString() ?? '';
    _maxPrice.text = next.maxPrice?.toString() ?? '';
    _minBedrooms.text = next.minBedrooms?.toString() ?? '';
    _sort = next.sort;
    setState(() => _filters = next);
  }

  @override
  void dispose() {
    for (final controller in [
      _search,
      _location,
      _minPrice,
      _maxPrice,
      _minBedrooms,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(catalogPropertiesProvider(_filters));
    final total = value.valueOrNull?.total ?? 0;
    final filterChips = <Widget>[
      if (_filters.query.isNotEmpty)
        InputChip(
          label: Text('${context.tr('search')}: ${_filters.query}'),
          onDeleted: () => _removeFilter('query'),
        ),
      if (_filters.location != null)
        InputChip(
          label: Text('${context.tr('location')}: ${_filters.location}'),
          onDeleted: () => _removeFilter('location'),
        ),
      if (_filters.propertyType != null)
        InputChip(
          label: Text(
              '${context.tr('property_type')}: ${context.tr(_filters.propertyType!)}'),
          onDeleted: () => _removeFilter('property_type'),
        ),
      if (_filters.minPrice != null)
        InputChip(
          label: Text('${context.tr('min_price')}: ${_filters.minPrice}'),
          onDeleted: () => _removeFilter('min_price'),
        ),
      if (_filters.maxPrice != null)
        InputChip(
          label: Text('${context.tr('max_price')}: ${_filters.maxPrice}'),
          onDeleted: () => _removeFilter('max_price'),
        ),
      if (_filters.minBedrooms != null)
        InputChip(
          label: Text('${context.tr('min_bedrooms')}: ${_filters.minBedrooms}'),
          onDeleted: () => _removeFilter('min_bedrooms'),
        ),
      if (_filters.sort != 'id')
        InputChip(
          label: Text('${context.tr('sort')}: ${context.tr(_filters.sort)}'),
          onDeleted: () => _removeFilter('sort'),
        ),
    ];
    final title = switch (widget.market) {
      'rent' => context.tr('market_rent'),
      'land' => context.tr('market_land'),
      _ => context.tr('market_sale'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(title),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(context.tr('filters')),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 240,
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      labelText: context.tr('search'),
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _applyFilters(),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: TextField(
                    controller: _location,
                    decoration:
                        InputDecoration(labelText: context.tr('location')),
                    onSubmitted: (_) => _applyFilters(),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: NullableDropdown(
                    label: context.tr('property_type'),
                    value: _propertyType,
                    options: kPropertyTypes,
                    onChanged: (value) => setState(() => _propertyType = value),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: _minPrice,
                    keyboardType: TextInputType.number,
                    decoration:
                        InputDecoration(labelText: context.tr('min_price')),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: _maxPrice,
                    keyboardType: TextInputType.number,
                    decoration:
                        InputDecoration(labelText: context.tr('max_price')),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: _minBedrooms,
                    keyboardType: TextInputType.number,
                    decoration:
                        InputDecoration(labelText: context.tr('min_bedrooms')),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: NullableDropdown(
                    label: context.tr('sort'),
                    value: _sort,
                    options: const [
                      'id',
                      'price_asc',
                      'price_desc',
                      'area_desc'
                    ],
                    allowNull: false,
                    onChanged: (value) => setState(() => _sort = value!),
                  ),
                ),
                FilledButton(
                  onPressed: _applyFilters,
                  child: Text(context.tr('apply')),
                ),
                TextButton(
                  onPressed: () {
                    for (final controller in [
                      _search,
                      _location,
                      _minPrice,
                      _maxPrice,
                      _minBedrooms,
                    ]) {
                      controller.clear();
                    }
                    setState(() {
                      _propertyType = null;
                      _sort = 'id';
                      _filters = _currentFilters();
                    });
                  },
                  child: Text(context.tr('clear')),
                ),
              ],
            ),
          ],
        ),
        if (filterChips.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 8, runSpacing: 4, children: filterChips),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: AsyncBody<PageResult<Property>>(
            value: value,
            onRetry: () => ref.invalidate(catalogPropertiesProvider(_filters)),
            builder: (page) {
              if (page.items.isEmpty) {
                return Center(child: Text(context.tr('empty_catalog')));
              }
              return ListView.separated(
                itemCount: page.items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, index) => _PropertyCard(
                  property: page.items[index],
                  onTap: () => _openProperty(ref, page.items[index].id),
                ),
              );
            },
          ),
        ),
        if (total > _catalogPageSize)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: context.tr('previous'),
                onPressed: _filters.offset == 0
                    ? null
                    : () => _setPageOffset(
                          (_filters.offset - _catalogPageSize)
                              .clamp(0, total)
                              .toInt(),
                        ),
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                '${_filters.offset ~/ _catalogPageSize + 1} / ${(total / _catalogPageSize).ceil()}',
              ),
              IconButton(
                tooltip: context.tr('next'),
                onPressed: _filters.offset + _catalogPageSize >= total
                    ? null
                    : () => _setPageOffset(_filters.offset + _catalogPageSize),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}

class _PropertyCard extends StatelessWidget {
  const _PropertyCard({required this.property, required this.onTap});

  final Property property;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 150,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Icon(
                  Icons.home_work_outlined,
                  size: 52,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(property.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(property.location,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(fmtMoney(context, property.price),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            )),
                        if (property.areaSqm != null)
                          Text(
                              '${property.areaSqm!.toStringAsFixed(0)} ${context.tr('sqm')}'),
                        if (property.bedrooms != null)
                          Text(
                              '${property.bedrooms} ${context.tr('bedrooms')}'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

void _openProperty(WidgetRef ref, int propertyId) {
  ref.read(selectedPropertyProvider.notifier).state = propertyId;
  ref.read(publicSectionProvider.notifier).state = 'unit';
}

class CustomerPropertyScreen extends ConsumerWidget {
  const CustomerPropertyScreen({super.key, required this.propertyId});

  final int propertyId;

  Future<void> _book(BuildContext context, WidgetRef ref) async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 180)),
      initialDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 11, minute: 0),
    );
    if (time == null || !context.mounted) return;
    final start =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    final success = await runAction(
      context,
      () => ref.read(repoProvider).bookViewing(propertyId, start),
      ok: context.tr('viewing_requested'),
    );
    if (success) ref.invalidate(customerViewingsProvider);
  }

  Future<void> _requestDetails(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('request_details')),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: InputDecoration(labelText: context.tr('message_hint')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(context.tr('send_message')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (message == null || message.isEmpty || !context.mounted) return;
    await runAction(
      context,
      () => ref
          .read(repoProvider)
          .createMyRequest(message, propertyId: propertyId),
      ok: context.tr('request_sent'),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final property = ref.watch(customerPropertyProvider(propertyId));
    final isCustomer = ref.watch(accountProvider)?.role == 'customer';
    final isFavorite = isCustomer
        ? ref.watch(customerFavoriteStateProvider(propertyId))
        : const AsyncData(false);
    return AsyncBody<Property>(
      value: property,
      onRetry: () => ref.invalidate(customerPropertyProvider(propertyId)),
      builder: (item) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            height: 240,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.home_work_outlined,
                size: 72, color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(height: 20),
          Text(item.title, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text(item.location),
          const SizedBox(height: 12),
          Text(fmtMoney(context, item.price),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  )),
          const SizedBox(height: 16),
          SectionCard(
            title: context.tr('details'),
            child: Column(children: [
              InfoRow(
                  context.tr('property_type'), context.tr(item.propertyType)),
              InfoRow(
                  context.tr('market'), context.tr('market_${item.market}')),
              InfoRow(
                  context.tr('area'),
                  item.areaSqm == null
                      ? context.tr('not_provided')
                      : '${item.areaSqm!.toStringAsFixed(0)} ${context.tr('sqm')}'),
              InfoRow(context.tr('bedrooms'),
                  item.bedrooms?.toString() ?? context.tr('not_provided')),
              InfoRow(
                  context.tr('availability'), context.tr(item.availability)),
              InfoRow(context.tr('delivery_date'),
                  item.deliveryDate ?? context.tr('not_provided')),
              InfoRow(context.tr('payment_plan'),
                  item.paymentPlan ?? context.tr('not_provided')),
              if (item.description != null)
                InfoRow(context.tr('description'), item.description!),
            ]),
          ),
          const SizedBox(height: 12),
          if (isCustomer) ...[
            isFavorite.when(
              data: (saved) => OutlinedButton.icon(
                onPressed: () async {
                  final success = await runAction(
                    context,
                    () => saved
                        ? ref.read(repoProvider).removeFavorite(propertyId)
                        : ref.read(repoProvider).addFavorite(propertyId),
                    ok: context
                        .tr(saved ? 'favorite_removed' : 'favorite_saved'),
                  );
                  if (success) {
                    ref.invalidate(customerFavoriteStateProvider(propertyId));
                    ref.invalidate(customerFavoritesProvider);
                  }
                },
                icon: Icon(saved ? Icons.favorite : Icons.favorite_border),
                label: Text(
                    context.tr(saved ? 'remove_favorite' : 'add_favorite')),
              ),
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => _book(context, ref),
              icon: const Icon(Icons.calendar_month),
              label: Text(context.tr('book_viewing')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _requestDetails(context, ref),
              icon: const Icon(Icons.mark_email_unread_outlined),
              label: Text(context.tr('request_details')),
            ),
          ] else
            FilledButton.icon(
              onPressed: () {
                ref.read(pendingPropertyProvider.notifier).state = propertyId;
                ref.read(publicSectionProvider.notifier).state = 'login';
              },
              icon: const Icon(Icons.login),
              label: Text(context.tr('nav_login')),
            ),
          const SizedBox(height: 12),
          Text(context.tr('no_fabrication_note'),
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class CustomerAccountScreen extends ConsumerStatefulWidget {
  const CustomerAccountScreen({super.key});

  @override
  ConsumerState<CustomerAccountScreen> createState() =>
      _CustomerAccountScreenState();
}

class _CustomerAccountScreenState extends ConsumerState<CustomerAccountScreen> {
  late final TextEditingController _name;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: ref.read(accountProvider)?.fullName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final result =
          await ref.read(repoProvider).updateMyAccount(_name.text.trim());
      final current = ref.read(accountProvider);
      if (current != null) {
        ref.read(accountProvider.notifier).state = AccountSession(
          id: current.id,
          email: current.email,
          fullName: result['full_name'] as String,
          role: current.role,
        );
      }
      if (mounted) snack(context, context.tr('saved'));
    } on ApiException catch (error) {
      if (mounted) snack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(context.tr('nav_account'),
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        SectionCard(
          title: context.tr('personal_info'),
          child: Column(children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: context.tr('full_name')),
            ),
            const SizedBox(height: 12),
            InfoRow(context.tr('email'), account?.email ?? ''),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(context.tr('save')),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        _AccountLink(
          icon: Icons.favorite_border,
          label: context.tr('nav_favorites'),
          onTap: () =>
              ref.read(publicSectionProvider.notifier).state = 'favorites',
        ),
        _AccountLink(
          icon: Icons.calendar_month_outlined,
          label: context.tr('nav_viewings'),
          onTap: () =>
              ref.read(publicSectionProvider.notifier).state = 'viewings',
        ),
        _AccountLink(
          icon: Icons.request_quote_outlined,
          label: context.tr('nav_requests'),
          onTap: () =>
              ref.read(publicSectionProvider.notifier).state = 'requests',
        ),
        _AccountLink(
          icon: Icons.support_agent,
          label: context.tr('nav_support'),
          onTap: () =>
              ref.read(publicSectionProvider.notifier).state = 'support',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await signOut(ref);
            } on ApiException catch (error) {
              if (context.mounted) snack(context, error.message, error: true);
            }
          },
          icon: const Icon(Icons.logout),
          label: Text(context.tr('sign_out')),
        ),
      ],
    );
  }
}

class _AccountLink extends StatelessWidget {
  const _AccountLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(label),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      );
}

class CustomerFavoritesScreen extends ConsumerWidget {
  const CustomerFavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        children: [
          PageHeader(context.tr('nav_favorites')),
          Expanded(
            child: AsyncBody<List<Property>>(
              value: ref.watch(customerFavoritesProvider),
              onRetry: () => ref.invalidate(customerFavoritesProvider),
              builder: (items) => items.isEmpty
                  ? Center(child: Text(context.tr('empty_favorites')))
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, index) => _PropertyCard(
                        property: items[index],
                        onTap: () => _openProperty(ref, items[index].id),
                      ),
                    ),
            ),
          ),
        ],
      );
}

class CustomerViewingsScreen extends ConsumerWidget {
  const CustomerViewingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewings = ref.watch(customerViewingsProvider);
    return Column(
      children: [
        PageHeader(context.tr('nav_viewings')),
        Expanded(
          child: AsyncBody<Json>(
            value: viewings,
            onRetry: () => ref.invalidate(customerViewingsProvider),
            builder: (result) {
              final items = [
                ...((result['upcoming'] as List).cast<Json>()),
                ...((result['past'] as List).cast<Json>()),
              ];
              if (items.isEmpty) {
                return Center(child: Text(context.tr('empty_viewings')));
              }
              return ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, index) {
                  final booking = Booking.fromJson(items[index]);
                  return Card(
                    child: ListTile(
                      title: Text(booking.propertyTitle),
                      subtitle: Text(
                          '${fmtDate(booking.start)} · ${context.tr(booking.status)}'),
                      trailing: booking.status == 'scheduled' &&
                              booking.start.isAfter(DateTime.now())
                          ? IconButton(
                              tooltip: context.tr('cancel'),
                              icon: const Icon(Icons.cancel_outlined),
                              onPressed: () async {
                                final success = await runAction(
                                  context,
                                  () => ref
                                      .read(repoProvider)
                                      .cancelMyViewing(booking.id),
                                  ok: context.tr('cancelled'),
                                );
                                if (success) {
                                  ref.invalidate(customerViewingsProvider);
                                }
                              },
                            )
                          : null,
                    ),
                  );
                },
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(context.tr('simulated_banner'),
              style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

class CustomerRequestsScreen extends ConsumerWidget {
  const CustomerRequestsScreen({super.key});

  Future<void> _newRequest(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('new_request')),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: InputDecoration(labelText: context.tr('message_hint')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(context.tr('send_message')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text == null || text.isEmpty || !context.mounted) return;
    final success = await runAction(
      context,
      () => ref.read(repoProvider).createMyRequest(text),
      ok: context.tr('request_sent'),
    );
    if (success) ref.invalidate(customerRequestsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        children: [
          PageHeader(context.tr('nav_requests'), actions: [
            FilledButton.icon(
              onPressed: () => _newRequest(context, ref),
              icon: const Icon(Icons.add),
              label: Text(context.tr('new_request')),
            ),
          ]),
          Expanded(
            child: AsyncBody<List<Json>>(
              value: ref.watch(customerRequestsProvider),
              onRetry: () => ref.invalidate(customerRequestsProvider),
              builder: (items) => items.isEmpty
                  ? Center(child: Text(context.tr('empty_requests')))
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (_, index) {
                        final item = items[index];
                        return ListTile(
                          title: Text(item['message'] as String),
                          subtitle: Text(
                              '${context.tr('status')}: ${context.tr(item['status'] as String)}'),
                        );
                      },
                    ),
            ),
          ),
        ],
      );
}

class CustomerSupportScreen extends ConsumerStatefulWidget {
  const CustomerSupportScreen({super.key});

  @override
  ConsumerState<CustomerSupportScreen> createState() =>
      _CustomerSupportScreenState();
}

class _CustomerSupportScreenState extends ConsumerState<CustomerSupportScreen> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_text.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(repoProvider).sendSupportMessage(_text.text.trim());
      _text.clear();
      ref.invalidate(customerSupportProvider);
    } on ApiException catch (error) {
      if (mounted) snack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          PageHeader(context.tr('nav_support')),
          Expanded(
            child: AsyncBody<Json>(
              value: ref.watch(customerSupportProvider),
              onRetry: () => ref.invalidate(customerSupportProvider),
              builder: (thread) {
                final messages = (thread['messages'] as List).cast<Json>();
                if (messages.isEmpty) {
                  return Center(child: Text(context.tr('support_empty')));
                }
                return ListView.builder(
                  itemCount: messages.length,
                  itemBuilder: (_, index) {
                    final message = messages[index];
                    final mine = message['sender_role'] == 'customer';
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
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: Text(message['text'] as String),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 4,
                decoration:
                    InputDecoration(labelText: context.tr('message_hint')),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send),
            ),
          ]),
        ],
      );
}

class ProjectsUnavailableScreen extends StatelessWidget {
  const ProjectsUnavailableScreen({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_city_outlined, size: 52),
              const SizedBox(height: 16),
              Text(context.tr('projects_unavailable'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(context.tr('no_fabrication_note'),
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}
