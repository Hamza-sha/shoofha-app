// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/feed/application/feed_controller.dart';
import 'package:shoofha/features/explore/presentation/widgets/smart_search_engine.dart';

enum ExploreFilter { all, near, topRated, newest, recommended }

class ExploreSearchHistoryController extends StateNotifier<List<String>> {
  ExploreSearchHistoryController() : super(const []) {
    _load();
  }
  static const _prefsKey = 'explore_search_history_v1';
  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = p.getStringList(_prefsKey) ?? const [];
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_prefsKey, state);
    } catch (_) {}
  }

  void add(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    state = <String>[
      q,
      ...state.where((e) => e.toLowerCase() != q.toLowerCase()),
    ].take(12).toList();
    _save();
  }

  void remove(String q) {
    state = state.where((e) => e.toLowerCase() != q.toLowerCase()).toList();
    _save();
  }

  void clear() {
    state = const [];
    _save();
  }
}

final exploreSearchHistoryProvider =
    StateNotifierProvider<ExploreSearchHistoryController, List<String>>(
      (ref) => ExploreSearchHistoryController(),
    );

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});
  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen>
    with TickerProviderStateMixin {
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  ExploreFilter _filter = ExploreFilter.all;
  bool _showPanel = false;
  Timer? _debounce;
  String _query = '';
  List<String> _tokens = const [];

  late final AnimationController _bgController;
  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;
  late final Animation<Offset> _headerSlide;
  late final AnimationController _searchBarController;
  late final Animation<double> _searchBarOpacity;
  late final AnimationController _contentController;
  late final Animation<double> _contentOpacity;
  late final Animation<Offset> _contentSlide;

  static const _collections = [
    _CollectionItem('موضة وأزياء', Icons.checkroom_outlined),
    _CollectionItem('مطاعم وكافيهات', Icons.restaurant_menu),
    _CollectionItem('إلكترونيات', Icons.devices_other),
    _CollectionItem('جمال وعناية', Icons.brush_outlined),
    _CollectionItem('أثاث ومفروشات', Icons.chair_outlined),
    _CollectionItem('هدايا', Icons.card_giftcard_outlined),
  ];
  static const _stores = [
    _StoreItem('Coffee Mood', 'كافيه قهوة', 1.2, 4.7),
    _StoreItem('FitZone Gym', 'نادي رياضي', 3.5, 4.5),
    _StoreItem('Tech Corner', 'إلكترونيات', 5.4, 4.3),
    _StoreItem('Rose Home', 'أثاث ديكور', 2.1, 4.8),
    _StoreItem('Beauty House', 'عطور مكياج', 2.9, 4.6),
    _StoreItem('Perfume Lab', 'عطور', 4.1, 4.4),
    _StoreItem('Pizza House', 'مطعم بيتزا', 1.0, 4.2),
    _StoreItem('Furniture Plus', 'أثاث مفروشات', 3.2, 4.9),
    _StoreItem('Shoe Palace', 'أحذية', 1.8, 4.3),
    _StoreItem('Style Hub', 'ملابس موضة', 2.5, 4.7),
    _StoreItem('Sweet Touch', 'حلويات', 1.5, 4.8),
    _StoreItem('Burger Hub', 'مطعم برجر', 0.8, 4.1),
    _StoreItem('Gift World', 'هدايا', 3.0, 4.5),
  ];
  static const _reels = [
    _ReelItem('Coffee Mood', 'خصم على المشروبات الباردة', AppColors.navy),
    _ReelItem('FitZone', 'اشتراك + شهر مجاناً', AppColors.purple),
    _ReelItem('Tech Corner', 'عروض سماعات وباور بانك', AppColors.teal),
    _ReelItem('Rose Home', 'كنب وديكورات جديدة', Color(0xFFB23A48)),
    _ReelItem('Gifts Box', 'هدايا لكل مناسبة', Color(0xFF3D155F)),
    _ReelItem('Burger Hub', 'برجر مع عرض مميز', Color(0xFFBF360C)),
    _ReelItem('Perfume Lab', 'عطور الشتاء بخصم', Color(0xFF7B1FA2)),
    _ReelItem('Pizza House', 'عرض العائلة', Color(0xFFD32F2F)),
    _ReelItem('Furniture+', 'كنب تركي وصوفا عصرية', Color(0xFF5D4037)),
    _ReelItem('Shoe Palace', 'أحذية رياضية', Color(0xFF1565C0)),
    _ReelItem('Style Hub', 'فساتين سهرة', Color(0xFF880E4F)),
    _ReelItem('Sweet Touch', 'حلويات وكيك', Color(0xFFE65100)),
  ];

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (!mounted) return;
      setState(() => _showPanel = _searchFocus.hasFocus);
    });
    _searchCtrl.addListener(() {
      if (!mounted) return;
      if (_searchFocus.hasFocus && !_showPanel)
        setState(() => _showPanel = true);
      _scheduleRecompute();
    });

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);

    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );
    _headerSlide =
        Tween<Offset>(begin: const Offset(-0.04, 0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _headerController,
            curve: Curves.easeOutCubic,
          ),
        );

    _searchBarController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _searchBarOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _searchBarController, curve: Curves.easeOut),
    );

    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _contentOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _contentController, curve: Curves.easeOut),
    );
    _contentSlide =
        Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _contentController,
            curve: Curves.easeOutCubic,
          ),
        );

    _startEntrance();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _headerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _searchBarController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _contentController.forward();
  }

  void _scheduleRecompute() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q == _query) return;
      setState(() {
        _query = q;
        _tokens = q.isEmpty ? const [] : SmartSearchEngine.expandQuery(q);
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _bgController.dispose();
    _headerController.dispose();
    _searchBarController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _closePanel() {
    _searchFocus.unfocus();
    setState(() => _showPanel = false);
  }

  void _submit({String? override}) {
    final q = (override ?? _searchCtrl.text).trim();
    if (q.isEmpty) return;
    if (override != null) {
      _searchCtrl.text = q;
      _searchCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: q.length),
      );
    }
    ref.read(exploreSearchHistoryProvider.notifier).add(q);
    final expanded = SmartSearchEngine.expandQuery(q);
    ref.read(feedControllerProvider.notifier).registerSearchSignal(q);
    for (final t
        in expanded.where((e) => e.toLowerCase() != q.toLowerCase()).take(2))
      ref.read(feedControllerProvider.notifier).registerSearchSignal(t);
    _closePanel();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;
    final history = ref.watch(exploreSearchHistoryProvider);

    var filteredStores = _stores
        .where(
          (s) =>
              SmartSearchEngine.smartMatch('${s.name} ${s.category}', _tokens),
        )
        .toList();
    var filteredReels = _reels
        .where(
          (r) => SmartSearchEngine.smartMatch('${r.store} ${r.title}', _tokens),
        )
        .toList();
    final filteredCollections = _collections
        .where((c) => SmartSearchEngine.smartMatch(c.title, _tokens))
        .toList();

    switch (_filter) {
      case ExploreFilter.all:
        break;
      case ExploreFilter.near:
        filteredStores = filteredStores
          ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
        break;
      case ExploreFilter.topRated:
        filteredStores = filteredStores
          ..sort((a, b) => b.rating.compareTo(a.rating));
        break;
      case ExploreFilter.newest:
        filteredReels = filteredReels.reversed.toList();
        break;
      case ExploreFilter.recommended:
        if (filteredStores.length > 3)
          filteredStores = filteredStores.take(3).toList();
        break;
    }
    final hasResults =
        filteredCollections.isNotEmpty ||
        filteredReels.isNotEmpty ||
        filteredStores.isNotEmpty;
    final suggestions = _query.isEmpty
        ? SmartSearchEngine.defaultSuggestions
        : _buildSuggestions();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: Stack(
          children: [
            // خلفية ديناميكية خفيفة
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgController,
                builder: (_, __) => CustomPaint(
                  painter: _ExploreBgPainter(
                    progress: _bgController.value,
                    brightness: theme.brightness,
                  ),
                ),
              ),
            ),

            SafeArea(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_showPanel) _closePanel();
                },
                child: Column(
                  children: [
                    // الهيدر
                    Padding(
                      padding: EdgeInsets.fromLTRB(px, h * 0.02, px, 0),
                      child: SlideTransition(
                        position: _headerSlide,
                        child: FadeTransition(
                          opacity: _headerOpacity,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'استكشاف',
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -0.3,
                                          ),
                                    ),
                                    SizedBox(height: h * 0.004),
                                    Text(
                                      'اكتشف متاجر ومنتجات وعروض تناسبك',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: cs.onSurface.withOpacity(
                                              0.5,
                                            ),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: _openFiltersSheet,
                                child: Container(
                                  padding: EdgeInsets.all(h * 0.012),
                                  decoration: BoxDecoration(
                                    color: cs.surfaceContainerHighest
                                        .withOpacity(isLight ? 0.5 : 0.12),
                                    borderRadius: BorderRadius.circular(
                                      h * 0.016,
                                    ),
                                    border: Border.all(
                                      color: cs.outline.withOpacity(0.1),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.tune_rounded,
                                    size: h * 0.022,
                                    color: cs.onSurface.withOpacity(0.6),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    SizedBox(height: h * 0.015),

                    // البحث
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: px),
                      child: FadeTransition(
                        opacity: _searchBarOpacity,
                        child: Container(
                          height: h * 0.055,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(h * 0.028),
                            color: isLight
                                ? cs.surfaceContainerHighest.withOpacity(0.4)
                                : cs.surfaceContainerHighest.withOpacity(0.12),
                            border: Border.all(
                              color: _searchFocus.hasFocus
                                  ? AppColors.teal.withOpacity(0.4)
                                  : cs.outline.withOpacity(0.08),
                              width: _searchFocus.hasFocus ? 1.5 : 1,
                            ),
                            boxShadow: _searchFocus.hasFocus
                                ? [
                                    BoxShadow(
                                      color: AppColors.teal.withOpacity(0.06),
                                      blurRadius: h * 0.02,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                          padding: EdgeInsets.symmetric(horizontal: w * 0.04),
                          child: Row(
                            children: [
                              Icon(
                                Icons.search_rounded,
                                size: h * 0.024,
                                color: cs.onSurface.withOpacity(0.4),
                              ),
                              SizedBox(width: w * 0.02),
                              Expanded(
                                child: TextField(
                                  controller: _searchCtrl,
                                  focusNode: _searchFocus,
                                  onSubmitted: (_) => _submit(),
                                  textInputAction: TextInputAction.search,
                                  style: theme.textTheme.bodyMedium,
                                  decoration: InputDecoration(
                                    isCollapsed: true,
                                    border: InputBorder.none,
                                    hintText: 'ابحث عن كنب، عطور، ملابس...',
                                    hintStyle: theme.textTheme.bodyMedium
                                        ?.copyWith(
                                          color: cs.onSurface.withOpacity(0.3),
                                        ),
                                  ),
                                ),
                              ),
                              if (_searchCtrl.text.trim().isNotEmpty)
                                GestureDetector(
                                  onTap: () {
                                    _searchCtrl.clear();
                                    _debounce?.cancel();
                                    setState(() {
                                      _query = '';
                                      _tokens = const [];
                                    });
                                  },
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: h * 0.02,
                                    color: cs.onSurface.withOpacity(0.45),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // البانل
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: !_showPanel
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: EdgeInsets.fromLTRB(px, h * 0.01, px, 0),
                              child: _SearchPanel(
                                query: _query,
                                history: history,
                                suggestions: suggestions,
                                onPick: (v) => _submit(override: v),
                                onClearAll: () => ref
                                    .read(exploreSearchHistoryProvider.notifier)
                                    .clear(),
                                onRemoveHistory: (q) => ref
                                    .read(exploreSearchHistoryProvider.notifier)
                                    .remove(q),
                              ),
                            ),
                    ),

                    SizedBox(height: h * 0.01),

                    // الفلاتر
                    SizedBox(
                      height: h * 0.042,
                      child: FadeTransition(
                        opacity: _searchBarOpacity,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: EdgeInsets.symmetric(horizontal: px),
                          children: [
                            for (final f in [
                              (ExploreFilter.all, 'الكل'),
                              (ExploreFilter.near, 'قريب'),
                              (ExploreFilter.topRated, 'الأعلى تقييماً'),
                              (ExploreFilter.newest, 'جديد'),
                              (ExploreFilter.recommended, 'مقترح'),
                            ])
                              Padding(
                                padding: EdgeInsetsDirectional.only(
                                  end: w * 0.02,
                                ),
                                child: _Chip(
                                  label: f.$2,
                                  selected: _filter == f.$1,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _filter = f.$1);
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: h * 0.008),

                    // المحتوى
                    Expanded(
                      child: SlideTransition(
                        position: _contentSlide,
                        child: FadeTransition(
                          opacity: _contentOpacity,
                          child: !hasResults
                              ? _EmptyState(query: _searchCtrl.text.trim())
                              : ListView(
                                  padding: EdgeInsets.fromLTRB(
                                    px,
                                    h * 0.005,
                                    px,
                                    h * 0.03,
                                  ),
                                  physics: _showPanel
                                      ? const NeverScrollableScrollPhysics()
                                      : null,
                                  children: [
                                    if (filteredCollections.isNotEmpty) ...[
                                      Text(
                                        'تصنيفات',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      SizedBox(height: h * 0.01),
                                      SizedBox(
                                        height: h * 0.11,
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: filteredCollections.length,
                                          separatorBuilder: (_, __) =>
                                              SizedBox(width: w * 0.025),
                                          itemBuilder: (_, i) =>
                                              _CollectionCard(
                                                item: filteredCollections[i],
                                                index: i,
                                              ),
                                        ),
                                      ),
                                      SizedBox(height: h * 0.025),
                                    ],

                                    if (filteredReels.isNotEmpty) ...[
                                      Text(
                                        'ريلز تستاهل تشوفها',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      SizedBox(height: h * 0.01),
                                      SizedBox(
                                        height: h * 0.22,
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: filteredReels.length,
                                          separatorBuilder: (_, __) =>
                                              SizedBox(width: w * 0.025),
                                          itemBuilder: (_, i) => _ReelCard(
                                            item: filteredReels[i],
                                            width: w * 0.35,
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: h * 0.025),
                                    ],

                                    if (filteredStores.isNotEmpty) ...[
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'متاجر',
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                            ),
                                          ),
                                          Text(
                                            '${filteredStores.length} نتيجة',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: cs.onSurface
                                                      .withOpacity(0.4),
                                                ),
                                          ),
                                        ],
                                      ),
                                      SizedBox(height: h * 0.01),
                                      ...filteredStores.map(
                                        (s) => Padding(
                                          padding: EdgeInsets.only(
                                            bottom: h * 0.01,
                                          ),
                                          child: _StoreTile(item: s),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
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

  List<String> _buildSuggestions() {
    final out = <String>{_query};
    if (!_query.endsWith('ات') && _query.length >= 2) out.add('${_query}ات');
    if (_query.length >= 2) {
      out.add('$_query عروض');
      out.add('$_query قريب');
    }
    out.addAll(
      _stores
          .where(
            (s) => SmartSearchEngine.smartMatch(
              '${s.name} ${s.category}',
              _tokens,
            ),
          )
          .map((s) => s.name),
    );
    out.addAll(_tokens.take(4));
    return out.where((e) => e.trim().isNotEmpty).take(8).toList();
  }

  void _openFiltersSheet() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: EdgeInsets.fromLTRB(
          w * 0.06,
          h * 0.015,
          w * 0.06,
          h * 0.02 + MediaQuery.of(context).viewPadding.bottom,
        ),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(h * 0.03)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: w * 0.12,
              height: h * 0.005,
              decoration: BoxDecoration(
                color: cs.onSurface.withOpacity(0.15),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            SizedBox(height: h * 0.02),
            Text(
              'فلاتر متقدمة',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: h * 0.01),
            Text(
              'قريباً — تصنيف، سعر، تقييم، مسافة.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurface.withOpacity(0.6),
              ),
            ),
            SizedBox(height: h * 0.025),
            SizedBox(
              width: double.infinity,
              height: h * 0.055,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('تمام'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ================================================================
//  WIDGETS
// ================================================================

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.04,
          vertical: h * 0.008,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(h * 0.02),
          color: selected ? AppColors.teal : Colors.transparent,
          border: Border.all(
            color: selected ? AppColors.teal : cs.outline.withOpacity(0.15),
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: selected ? Colors.white : cs.onSurface.withOpacity(0.6),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _CollectionCard extends StatelessWidget {
  final _CollectionItem item;
  final int index;
  const _CollectionCard({required this.item, required this.index});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final gradients = [
      const [AppColors.navy, AppColors.purple],
      [AppColors.teal, AppColors.purple.withOpacity(0.8)],
      const [Color(0xFFB23A48), Color(0xFF3D155F)],
      [AppColors.navy, AppColors.teal],
      const [Color(0xFF5D4037), Color(0xFFBF360C)],
      const [AppColors.purple, Color(0xFF880E4F)],
    ];
    final colors = gradients[index % gradients.length];
    return Container(
      width: w * 0.28,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(h * 0.018),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors[0], colors[1]],
        ),
      ),
      padding: EdgeInsets.all(w * 0.03),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(
            item.icon,
            color: Colors.white.withOpacity(0.9),
            size: h * 0.026,
          ),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReelCard extends StatefulWidget {
  final _ReelItem item;
  final double width;
  const _ReelCard({required this.item, required this.width});
  @override
  State<_ReelCard> createState() => _ReelCardState();
}

class _ReelCardState extends State<_ReelCard> {
  double _scale = 1.0;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.96),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: () => HapticFeedback.selectionClick(),
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: widget.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h * 0.02),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                widget.item.color.withOpacity(0.9),
                widget.item.color.withOpacity(0.5),
              ],
            ),
          ),
          padding: EdgeInsets.all(widget.width * 0.1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.play_circle_fill_rounded,
                    color: Colors.white.withOpacity(0.8),
                    size: h * 0.02,
                  ),
                  SizedBox(width: widget.width * 0.06),
                  Text(
                    'ريل',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withOpacity(0.75),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                widget.item.store,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(height: h * 0.004),
              Text(
                widget.item.title,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.white.withOpacity(0.85),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoreTile extends StatefulWidget {
  final _StoreItem item;
  const _StoreTile({required this.item});
  @override
  State<_StoreTile> createState() => _StoreTileState();
}

class _StoreTileState extends State<_StoreTile> {
  double _scale = 1.0;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.98),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: () => HapticFeedback.selectionClick(),
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: Container(
          padding: EdgeInsets.all(w * 0.035),
          decoration: BoxDecoration(
            color: isLight
                ? theme.cardColor
                : cs.surfaceContainerHighest.withOpacity(0.1),
            borderRadius: BorderRadius.circular(h * 0.018),
            border: Border.all(color: cs.outline.withOpacity(0.08)),
          ),
          child: Row(
            children: [
              Container(
                width: h * 0.055,
                height: h * 0.055,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(h * 0.014),
                  gradient: const LinearGradient(
                    colors: [AppColors.navy, AppColors.purple],
                  ),
                ),
                child: Center(
                  child: Text(
                    widget.item.name.isNotEmpty ? widget.item.name[0] : 'S',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              SizedBox(width: w * 0.03),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.item.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: h * 0.003),
                    Row(
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: h * 0.016,
                          color: Colors.amber,
                        ),
                        SizedBox(width: w * 0.01),
                        Text(
                          widget.item.rating.toStringAsFixed(1),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(width: w * 0.025),
                        Icon(
                          Icons.location_on_outlined,
                          size: h * 0.016,
                          color: AppColors.teal,
                        ),
                        SizedBox(width: w * 0.005),
                        Text(
                          '${widget.item.distanceKm.toStringAsFixed(1)} كم',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurface.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_left,
                size: h * 0.022,
                color: cs.onSurface.withOpacity(0.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchPanel extends StatelessWidget {
  final String query;
  final List<String> history, suggestions;
  final ValueChanged<String> onPick;
  final VoidCallback onClearAll;
  final ValueChanged<String> onRemoveHistory;
  const _SearchPanel({
    required this.query,
    required this.history,
    required this.suggestions,
    required this.onPick,
    required this.onClearAll,
    required this.onRemoveHistory,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Container(
        constraints: BoxConstraints(maxHeight: (h * 0.35).clamp(180.0, 320.0)),
        padding: EdgeInsets.all(w * 0.035),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(h * 0.018),
          border: Border.all(color: cs.outline.withOpacity(0.08)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isLight ? 0.06 : 0.4),
              blurRadius: h * 0.02,
              offset: Offset(0, h * 0.008),
            ),
          ],
        ),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            if (history.isNotEmpty) ...[
              Row(
                children: [
                  Text(
                    'آخر عمليات البحث',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: onClearAll,
                    child: Text(
                      'مسح',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.error.withOpacity(0.7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: h * 0.008),
              Wrap(
                spacing: w * 0.02,
                runSpacing: h * 0.006,
                children: history
                    .take(6)
                    .map(
                      (q) => GestureDetector(
                        onTap: () => onPick(q),
                        child: Chip(
                          label: Text(q),
                          deleteIcon: Icon(Icons.close, size: h * 0.016),
                          onDeleted: () => onRemoveHistory(q),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    )
                    .toList(),
              ),
              SizedBox(height: h * 0.012),
              Divider(color: cs.outline.withOpacity(0.08), height: 1),
              SizedBox(height: h * 0.01),
            ],
            Text(
              'اقتراحات',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: h * 0.008),
            ...suggestions.map(
              (s) => InkWell(
                borderRadius: BorderRadius.circular(h * 0.01),
                onTap: () => onPick(s),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: h * 0.008),
                  child: Row(
                    children: [
                      Icon(
                        SmartSearchEngine.iconForQuery(s),
                        size: h * 0.02,
                        color: cs.onSurface.withOpacity(0.5),
                      ),
                      SizedBox(width: w * 0.025),
                      Expanded(
                        child: Text(
                          s,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.north_west_rounded,
                        size: h * 0.016,
                        color: cs.onSurface.withOpacity(0.3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String query;
  const _EmptyState({required this.query});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: w * 0.1),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: h * 0.06,
              color: cs.onSurface.withOpacity(0.2),
            ),
            SizedBox(height: h * 0.015),
            Text(
              query.isEmpty ? 'ابحث عن شي يعجبك' : 'ما لقينا نتائج لـ "$query"',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface.withOpacity(0.5),
              ),
            ),
            if (query.isNotEmpty) ...[
              SizedBox(height: h * 0.008),
              Text(
                'جرب كلمة ثانية',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurface.withOpacity(0.35),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CollectionItem {
  final String title;
  final IconData icon;
  const _CollectionItem(this.title, this.icon);
}

class _ReelItem {
  final String store, title;
  final Color color;
  const _ReelItem(this.store, this.title, this.color);
}

class _StoreItem {
  final String name, category;
  final double distanceKm, rating;
  const _StoreItem(this.name, this.category, this.distanceKm, this.rating);
}

class _ExploreBgPainter extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _ExploreBgPainter({required this.progress, required this.brightness});
  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.85 + sin(progress * pi) * 0.06);
    final by = h * (0.04 + sin(progress * pi * 0.7) * 0.03);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.35,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.navy.withOpacity(isLight ? 0.04 : 0.08),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.35),
            ),
    );
    final b2x = w * (0.1 + cos(progress * pi * 0.5) * 0.04);
    final b2y = h * (0.6 + sin(progress * pi * 0.3) * 0.03);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.3,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withOpacity(isLight ? 0.03 : 0.05),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.3),
            ),
    );
    final dp = Paint()
      ..color = AppColors.teal.withOpacity(isLight ? 0.04 : 0.03);
    final rng = Random(42);
    for (int i = 0; i < 5; i++)
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.3),
        w * (0.003 + rng.nextDouble() * 0.005),
        dp,
      );
  }

  @override
  bool shouldRepaint(covariant _ExploreBgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}
