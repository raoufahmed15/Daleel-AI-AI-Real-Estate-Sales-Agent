import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
import 'property_detail_screen.dart';
import 'property_form_screen.dart';

final propertyFiltersProvider = StateProvider<Map<String, dynamic>>((ref) => {});

final propertiesProvider = FutureProvider.autoDispose<PageResult<Property>>(
    (ref) => ref.watch(repoProvider).properties(ref.watch(propertyFiltersProvider)));

class PropertiesScreen extends ConsumerStatefulWidget {
  const PropertiesScreen({super.key});
  @override
  ConsumerState<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends ConsumerState<PropertiesScreen> {
  final q = TextEditingController();
  final location = TextEditingController();
  final minPrice = TextEditingController();
  final maxPrice = TextEditingController();
  final minBeds = TextEditingController();
  String? type;
  String? availability;
  String sort = 'id';

  @override
  void initState() {
    super.initState();
    final filters = ref.read(propertyFiltersProvider);
    q.text = filters['q'] as String? ?? '';
    location.text = filters['location'] as String? ?? '';
    minPrice.text = filters['min_price']?.toString() ?? '';
    maxPrice.text = filters['max_price']?.toString() ?? '';
    minBeds.text = filters['min_bedrooms']?.toString() ?? '';
    type = filters['property_type'] as String?;
    availability = filters['availability'] as String?;
    sort = filters['sort'] as String? ?? 'id';
  }

  @override
  void dispose() {
    for (final c in [q, location, minPrice, maxPrice, minBeds]) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply() {
    ref.read(propertyFiltersProvider.notifier).state = {
      'q': q.text.trim(),
      'location': location.text.trim(),
      'min_price': parseInt(minPrice.text),
      'max_price': parseInt(maxPrice.text),
      'min_bedrooms': parseInt(minBeds.text),
      'property_type': type,
      'availability': availability,
      'sort': sort,
    };
  }

  void _clear() {
    for (final c in [q, location, minPrice, maxPrice, minBeds]) {
      c.clear();
    }
    setState(() {
      type = null;
      availability = null;
      sort = 'id';
    });
    ref.read(propertyFiltersProvider.notifier).state = {};
  }

  @override
  Widget build(BuildContext context) {
    final props = ref.watch(propertiesProvider);
    Widget box(Widget w, [double width = 190]) => SizedBox(width: width, child: w);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageHeader(context.tr('nav_properties'), actions: [
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: Text(context.tr('new_property')),
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const PropertyFormScreen()));
            ref.invalidate(propertiesProvider);
          },
        ),
      ]),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: true,
        title: Text(context.tr('filters')),
        children: [
          Wrap(spacing: 12, runSpacing: 12, children: [
            box(TextField(controller: q, decoration: InputDecoration(labelText: context.tr('search'), prefixIcon: const Icon(Icons.search)), onSubmitted: (_) => _apply()), 240),
            box(TextField(controller: location, decoration: InputDecoration(labelText: context.tr('location')), onSubmitted: (_) => _apply())),
            box(NullableDropdown(label: context.tr('property_type'), value: type, options: kPropertyTypes, onChanged: (v) => setState(() => type = v))),
            box(NullableDropdown(label: context.tr('availability'), value: availability, options: kAvailability, onChanged: (v) => setState(() => availability = v))),
            box(TextField(controller: minPrice, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: context.tr('min_price')))),
            box(TextField(controller: maxPrice, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: context.tr('max_price')))),
            box(TextField(controller: minBeds, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: context.tr('min_bedrooms')))),
            box(NullableDropdown(label: context.tr('sort'), value: sort, options: const ['id', 'price_asc', 'price_desc', 'area_desc'], allowNull: false, onChanged: (v) => setState(() => sort = v!))),
            FilledButton(onPressed: _apply, child: Text(context.tr('apply'))),
            TextButton(onPressed: _clear, child: Text(context.tr('clear'))),
          ]),
          const SizedBox(height: 8),
        ],
      ),
      Expanded(
        child: AsyncBody<PageResult<Property>>(
          value: props,
          onRetry: () => ref.invalidate(propertiesProvider),
          builder: (page) {
            if (page.items.isEmpty) return Center(child: Text(context.tr('no_results')));
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${page.total} ${context.tr('results')}', style: Theme.of(context).textTheme.bodySmall),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 1100
                        ? 3
                        : constraints.maxWidth >= 760
                            ? 2
                            : 1;
                    return GridView.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: columns == 1 ? 1.25 : 1.05,
                      ),
                      itemCount: page.items.length,
                      itemBuilder: (_, i) {
                        final p = page.items[i];
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      PropertyDetailScreen(propertyId: p.id),
                                ),
                              );
                              ref.invalidate(propertiesProvider);
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 4,
                                  child: Container(
                                    width: double.infinity,
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF5A4530),
                                          Color(0xFF30271F),
                                          Color(0xFF1C1916),
                                        ],
                                      ),
                                    ),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        const Icon(
                                          Icons.apartment_rounded,
                                          size: 72,
                                          color: Color(0x66E1C49F),
                                        ),
                                        Positioned(
                                          top: 10,
                                          left: 10,
                                          child: StatusChip(p.availability),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        14, 10, 14, 10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${p.title} · ${p.code}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall,
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          [
                                            p.location,
                                            p.areaSqm == null
                                                ? context.tr('not_provided')
                                                : '${p.areaSqm!.toStringAsFixed(0)} ${context.tr('sqm')}',
                                            p.bedrooms == null
                                                ? context.tr('not_provided')
                                                : '${p.bedrooms} ${context.tr('bedrooms')}',
                                          ].join(' · '),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          fmtMoney(context, p.price),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ]);
          },
        ),
      ),
    ]);
  }
}
