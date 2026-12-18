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
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SizedBox(
              width: 280,
              child: TextField(
                controller: _search,
                onSubmitted: (_) => _load(),
                decoration: const InputDecoration(
                  hintText: 'ابحث بالكود أو اسم المشروع',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            _FilterDropdown(
              label: 'المشروع',
              value: _projectId,
              options: [
                for (final item in (_filters['projects'] as List? ?? const []))
                  (item['id'] as String, item['name_ar'] as String)
              ],
              onChanged: (value) {
                setState(() => _projectId = value);
                _load();
              },
            ),
            _FilterDropdown(
              label: 'النوع',
              value: _unitType,
              options: [
                for (final item in (_filters['types'] as List? ?? const []))
                  (item['code'] as String, item['name_ar'] as String)
              ],
              onChanged: (value) {
                setState(() => _unitType = value);
                _load();
              },
            ),
            FilterChip(
              label: const Text('جاهز للاستلام'),
              selected: _ready,
              onSelected: (value) {
                setState(() => _ready = value);
                _load();
              },
            ),
          ],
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

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<(String, String)> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      child: DropdownButtonFormField<String>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem<String>(
            value: null,
            child: Text('الكل'),
          ),
          for (final option in options)
            DropdownMenuItem<String>(
              value: option.$1,
              child: Text(
                option.$2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: onChanged,
      ),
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
