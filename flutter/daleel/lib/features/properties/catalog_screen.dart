import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _search = TextEditingController();
  String? _projectId;
  String? _unitType;
  String? _phase;
  bool _ready = false;
  String? _finishing;
  String? _view;
  String? _furnishing;
  String? _landUse;
  String? _utilities;
  String? _governorate;
  int? _minPrice;
  int? _maxPrice;
  double? _minArea;
  double? _maxArea;
  int? _floorMin;
  int? _floorMax;
  String _sort = 'price_asc';
  bool _loading = true;
  String? _error;
  List<CatalogUnit> _units = [];
  List<CatalogProject> _projects = [];
  Map<String, dynamic> _filters = {};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _tabs.addListener(_onMarketChanged);
    _load();
  }

  @override
  void dispose() {
    _tabs.removeListener(_onMarketChanged);
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  String get _market => const ['sale', 'rent', 'land'][_tabs.index];

  void _onMarketChanged() {
    if (_tabs.indexIsChanging) return;
    _projectId = null;
    _unitType = null;
    _phase = null;
    _ready = false;
    _finishing = null;
    _view = null;
    _furnishing = null;
    _landUse = null;
    _utilities = null;
    _governorate = null;
    _minPrice = null;
    _maxPrice = null;
    _minArea = null;
    _maxArea = null;
    _floorMin = null;
    _floorMax = null;
    _sort = 'price_asc';
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(repoProvider);
      final market = _market;
      final results = await Future.wait([
        repo.catalogProjects(market: market),
        repo.catalogUnitPage(
          market: market,
          q: _search.text.trim().isEmpty ? null : _search.text.trim(),
          projectId: _projectId,
          unitType: _unitType,
          phase: _phase,
          ready: _ready,
          finishing: _finishing,
          view: _view,
          furnishing: _furnishing,
          landUse: _landUse,
          utilities: _utilities,
          governorate: _governorate,
          minPrice: _minPrice,
          maxPrice: _maxPrice,
          minArea: _minArea,
          maxArea: _maxArea,
          floorMin: _floorMin,
          floorMax: _floorMax,
          sort: _sort,
          limit: 200,
        ),
        repo.catalogFilters(market),
      ]);
      if (!mounted) return;
      setState(() {
        _projects = results[0] as List<CatalogProject>;
        final page = results[1] as Map<String, dynamic>;
        _units = page['items'] as List<CatalogUnit>;
        _filters = results[2] as Map<String, dynamic>;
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

  int get _activeFilterCount =>
      (_governorate != null ? 1 : 0) +
      (_projectId != null ? 1 : 0) +
      (_unitType != null ? 1 : 0) +
      (_phase != null ? 1 : 0) +
      (_finishing != null ? 1 : 0) +
      (_view != null ? 1 : 0) +
      (_furnishing != null ? 1 : 0) +
      (_landUse != null ? 1 : 0) +
      (_utilities != null ? 1 : 0) +
      (_ready ? 1 : 0) +
      (_minPrice != null || _maxPrice != null ? 1 : 0) +
      (_minArea != null || _maxArea != null ? 1 : 0) +
      (_floorMin != null || _floorMax != null ? 1 : 0);

  void _openFilters() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final projects =
              (_filters['projects'] as List? ?? const []).cast<Map>();
          final types = (_filters['types'] as List? ?? const []).cast<Map>();
          final phases = (_filters['phases'] as List? ?? const []).cast<Map>();
          final finishings =
              (_filters['finishings'] as List? ?? const []).cast<Map>();
          final views = (_filters['views'] as List? ?? const []).cast<Map>();
          final governorates =
              (_filters['governorates'] as List? ?? const []).cast<Map>();
          final landUses =
              (_filters['land_uses'] as List? ?? const []).cast<Map>();
          final utilities =
              (_filters['utilities'] as List? ?? const []).cast<Map>();
          final furnishings =
              (_filters['furnishings'] as List? ?? const []).cast<Map>();
          final market = _market;

          Widget chipGroup(
            String title,
            List<Map> options,
            String valueKey,
            String? selected,
            ValueChanged<String?> onSelected,
          ) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(sheetContext).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in options)
                      ChoiceChip(
                        label: Text('${option['label']}'),
                        selected: selected == '${option[valueKey]}',
                        onSelected: (chosen) {
                          onSelected(chosen ? '${option[valueKey]}' : null);
                        },
                      ),
                  ],
                ),
              ],
            );
          }

          return SafeArea(
            child: DraggableScrollableSheet(
              initialChildSize: .88,
              minChildSize: .55,
              maxChildSize: .95,
              expand: false,
              builder: (_, controller) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                    child: Row(
                      children: [
                        Text(
                          'الفلاتر',
                          style: Theme.of(sheetContext).textTheme.titleLarge,
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _projectId = null;
                              _unitType = null;
                              _phase = null;
                              _ready = false;
                              _finishing = null;
                              _view = null;
                              _furnishing = null;
                              _landUse = null;
                              _utilities = null;
                              _governorate = null;
                              _minPrice = null;
                              _maxPrice = null;
                              _minArea = null;
                              _maxArea = null;
                              _floorMin = null;
                              _floorMax = null;
                            });
                            setSheetState(() {});
                            _load();
                          },
                          child: const Text('امسح الكل'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      controller: controller,
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (governorates.length > 1)
                          chipGroup(
                            'المحافظة',
                            governorates,
                            'value',
                            _governorate,
                            (value) => setSheetState(
                              () => setState(() => _governorate = value),
                            ),
                          ),
                        if (projects.length > 1) ...[
                          const SizedBox(height: 16),
                          chipGroup(
                            'المشروع',
                            [
                              for (final project in projects)
                                {
                                  'value': project['id'],
                                  'label': project['name_ar'],
                                }
                            ],
                            'value',
                            _projectId,
                            (value) => setSheetState(
                              () => setState(() => _projectId = value),
                            ),
                          ),
                        ],
                        if (market == 'land') ...[
                          if (landUses.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            chipGroup(
                              'الاستخدام',
                              landUses,
                              'value',
                              _landUse,
                              (value) => setSheetState(
                                () => setState(() => _landUse = value),
                              ),
                            ),
                          ],
                          if (utilities.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            chipGroup(
                              'المرافق',
                              utilities,
                              'value',
                              _utilities,
                              (value) => setSheetState(
                                () => setState(() => _utilities = value),
                              ),
                            ),
                          ],
                        ] else ...[
                          if (types.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            chipGroup(
                              'نوع الوحدة',
                              [
                                for (final type in types)
                                  {
                                    'value': type['code'],
                                    'label': type['name_ar'],
                                  }
                              ],
                              'value',
                              _unitType,
                              (value) => setSheetState(
                                () => setState(() => _unitType = value),
                              ),
                            ),
                          ],
                          if (market == 'rent' && furnishings.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            chipGroup(
                              'الفرش',
                              furnishings,
                              'value',
                              _furnishing,
                              (value) => setSheetState(
                                () => setState(() => _furnishing = value),
                              ),
                            ),
                          ],
                          if (market == 'sale' && phases.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            chipGroup(
                              'المرحلة',
                              phases,
                              'code',
                              _phase,
                              (value) => setSheetState(
                                () => setState(() => _phase = value),
                              ),
                            ),
                          ],
                          if (finishings.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            chipGroup(
                              'التشطيب',
                              finishings,
                              'value',
                              _finishing,
                              (value) => setSheetState(
                                () => setState(() => _finishing = value),
                              ),
                            ),
                          ],
                          if (views.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            chipGroup(
                              'الإطلالة',
                              views,
                              'value',
                              _view,
                              (value) => setSheetState(
                                () => setState(() => _view = value),
                              ),
                            ),
                          ],
                          if (market == 'sale') ...[
                            const SizedBox(height: 16),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('جاهزة للاستلام'),
                              value: _ready,
                              onChanged: (value) => setSheetState(
                                () => setState(() => _ready = value ?? false),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _load();
                        },
                        child: const Text('اعرض النتائج'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          _market == 'sale'
              ? 'الوحدات'
              : _market == 'rent'
                  ? 'الإيجار'
                  : 'الأراضي',
        ),
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'للبيع'),
            Tab(text: 'للإيجار'),
            Tab(text: 'أراضي'),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                onSubmitted: (_) => _load(),
                decoration: const InputDecoration(
                  hintText: 'ابحث بالكود أو اسم المشروع',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _openFilters,
              icon: const Icon(Icons.tune),
              label: Text(_activeFilterCount == 0
                  ? 'الفلاتر'
                  : 'الفلاتر · $_activeFilterCount'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: DropdownButtonFormField<String>(
            initialValue: _sort,
            isDense: true,
            decoration: const InputDecoration(
              labelText: 'ترتيب حسب',
              isDense: true,
              constraints: BoxConstraints(maxWidth: 220),
            ),
            items: const [
              DropdownMenuItem(value: 'price_asc', child: Text('الأرخص أولًا')),
              DropdownMenuItem(
                  value: 'price_desc', child: Text('الأغلى أولًا')),
              DropdownMenuItem(value: 'area_desc', child: Text('الأكبر مساحة')),
              DropdownMenuItem(
                  value: 'delivery_asc', child: Text('الأقرب تسليمًا')),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _sort = value);
              _load();
            },
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? ListView(
                        children: [
                          SectionCard(
                            title: context.tr('system_error'),
                            child: Text(_error!),
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          if (_projects.isNotEmpty) ...[
                            Text(
                              _market == 'land' ? 'مشاريع الأراضي' : 'المشاريع',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 180,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: _projects.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 12),
                                itemBuilder: (_, index) =>
                                    _ProjectCard(project: _projects[index]),
                              ),
                            ),
                            const SizedBox(height: 24),
                          ],
                          Text(
                            _market == 'land'
                                ? 'الأراضي المتاحة'
                                : _market == 'rent'
                                    ? 'شقق للإيجار'
                                    : 'الوحدات المتاحة',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 10),
                          if (_units.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 40),
                              child: Center(
                                child: Text('لا توجد نتائج مطابقة للفلاتر'),
                              ),
                            )
                          else
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final columns = constraints.maxWidth >= 1100
                                    ? 3
                                    : constraints.maxWidth >= 720
                                        ? 2
                                        : 1;
                                return GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    childAspectRatio:
                                        columns == 1 ? 1.25 : 1.05,
                                  ),
                                  itemCount: _units.length,
                                  itemBuilder: (_, index) => _CatalogUnitCard(
                                    unit: _units[index],
                                    market: _market,
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
          ),
        ),
      ],
    );
  }
}

class _ProjectCard extends ConsumerWidget {
  const _ProjectCard({required this.project});
  final CatalogProject project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: 300,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            final detail =
                await ref.read(repoProvider).catalogProject(project.id);
            if (!context.mounted) return;
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => DraggableScrollableSheet(
                initialChildSize: .75,
                minChildSize: .45,
                maxChildSize: .95,
                expand: false,
                builder: (_, controller) => ListView(
                  controller: controller,
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      project.nameAr,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    SectionCard(
                      title: 'بيانات المشروع',
                      child: Column(
                        children: [
                          InfoRow('المطور', project.developerAr),
                          InfoRow('المدينة', project.cityAr),
                          InfoRow('المنطقة', project.districtAr),
                          InfoRow(
                            'السوق',
                            project.market == 'rent'
                                ? 'إيجار'
                                : project.market == 'land'
                                    ? 'أراضي'
                                    : 'تمليك',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (detail['masterplan'] != null)
                      SectionCard(
                        title: 'المستر بلان',
                        child: Text(
                          'الإصدار ${detail['masterplan']['version']} متاح في بيانات المشروع.',
                        ),
                      ),
                    if (detail['live_model'] != null) ...[
                      const SizedBox(height: 12),
                      SectionCard(
                        title: 'الموديل ثلاثي الأبعاد',
                        child: Text(
                          'الإصدار ${detail['live_model']['version']} مسجل في الداتا.',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withValues(alpha: .28),
                      Theme.of(context).colorScheme.surface,
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusChip(project.market),
                    const Spacer(),
                    Text(
                      project.nameAr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${project.cityAr} · ${project.districtAr}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      project.market == 'land'
                          ? '${project.landCount} قطعة متاحة'
                          : '${project.unitCount} وحدة متاحة',
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatalogUnitCard extends StatelessWidget {
  const _CatalogUnitCard({required this.unit, required this.market});
  final CatalogUnit unit;
  final String market;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final price = unit.priceEgp == null
        ? 'السعر غير متاح'
        : '${unit.priceEgp} ${context.tr('egp')}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showDetails(context),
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
                  children: [
                    const Center(
                      child: Icon(
                        Icons.apartment_rounded,
                        size: 72,
                        color: Color(0x66E1C49F),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: StatusChip(unit.status),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${unit.projectName} · ${unit.code}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      market == 'land'
                          ? '${unit.areaM2?.toStringAsFixed(0) ?? '-'} م²'
                              '${unit.landUse == null ? '' : ' · ${unit.landUse}'}'
                          : '${unit.unitTypeName}'
                              '${unit.areaM2 == null ? '' : ' · ${unit.areaM2!.toStringAsFixed(0)} م²'}'
                              '${unit.bathrooms == null ? '' : ' · ${unit.bathrooms} حمام'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: color.onSurfaceVariant,
                          ),
                    ),
                    const Spacer(),
                    Text(
                      price,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: color.primary,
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
  }

  void _showDetails(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: .75,
        minChildSize: .45,
        maxChildSize: .95,
        expand: false,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              '${unit.projectName} · ${unit.code}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'تفاصيل الوحدة',
              child: Column(
                children: [
                  InfoRow('المشروع', unit.projectName),
                  InfoRow('المرحلة', unit.phaseName),
                  InfoRow('المبنى', unit.buildingCode),
                  InfoRow('النوع', unit.unitTypeName),
                  if (unit.areaM2 != null)
                    InfoRow('المساحة', '${unit.areaM2!.toStringAsFixed(0)} م²'),
                  if (unit.bathrooms != null)
                    InfoRow('الحمامات', '${unit.bathrooms}'),
                  if (unit.deliveryDate != null)
                    InfoRow('التسليم', unit.deliveryDate!),
                  if (unit.finishing.isNotEmpty)
                    InfoRow('التشطيب', unit.finishing),
                  if (unit.view.isNotEmpty) InfoRow('الإطلالة', unit.view),
                  if (unit.landUse != null) InfoRow('الاستخدام', unit.landUse!),
                  if (unit.frontageM != null)
                    InfoRow('واجهة الأرض',
                        '${unit.frontageM!.toStringAsFixed(0)} م'),
                  if (unit.streetWidthM != null)
                    InfoRow('عرض الشارع',
                        '${unit.streetWidthM!.toStringAsFixed(0)} م'),
                  if (unit.depositEgp != null)
                    InfoRow('التأمين', '${unit.depositEgp} ج.م'),
                  if (unit.minMonths != null)
                    InfoRow('الحد الأدنى للإيجار', '${unit.minMonths} شهر'),
                  if (unit.furnishing != null)
                    InfoRow('التأثيث', unit.furnishing!),
                  if (unit.priceEgp != null)
                    InfoRow('السعر', '${unit.priceEgp} ج.م'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
