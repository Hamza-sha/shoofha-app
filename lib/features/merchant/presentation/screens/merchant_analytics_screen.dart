import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';
import 'package:shoofha/core/services/deep_link_service.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class MerchantAnalyticsScreen extends StatefulWidget {
  const MerchantAnalyticsScreen({super.key});

  @override
  State<MerchantAnalyticsScreen> createState() => _MerchantAnalyticsScreenState();
}

class _MerchantAnalyticsScreenState extends State<MerchantAnalyticsScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  // Friendly error message — null when there's no error to show.
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    if (mounted) setState(() { _loading = true; _errorMessage = null; });
    try {
      final res = await StoreApi.getAnalytics();
      if (mounted) {
        setState(() {
          _data = res;
          _loading = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = e.toString().contains('SocketException') ||
                  e.toString().contains('TimeoutException')
              ? 'تعذّر الاتصال بالإنترنت — حاول ثانية'
              : 'تعذّر تحميل التقارير حالياً';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final h = size.height;
    final w = size.width;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: _loading
            // Skeleton: header band + 4 stat tiles, matches the loaded
            // layout shape so the page doesn't lurch when data arrives.
            ? _AnalyticsSkeleton(h: h, w: w)
            : _data == null
                ? _AnalyticsErrorState(
                    message: _errorMessage ?? 'تعذّر تحميل التقارير',
                    onRetry: _loadAnalytics,
                  )
                : CustomScrollView(
                    slivers: [
                      SliverAppBar(
                        expandedHeight: h * 0.16,
                        pinned: true,
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                        flexibleSpace: FlexibleSpaceBar(
                          background: Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [AppColors.navy, AppColors.purple],
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                              ),
                            ),
                            child: SafeArea(
                              child: Padding(
                                padding: EdgeInsets.symmetric(horizontal: w * 0.06),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'تقارير المتجر',
                                      style: theme.textTheme.titleLarge?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: h * 0.005),
                                    Text(
                                      _data!['store_name'] ?? '',
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        color: Colors.white.withValues(alpha: 0.8),
                                      ),
                                    ),
                                    SizedBox(height: h * 0.015),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.all(w * 0.05),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate([
                            // Revenue & Orders row
                            Row(
                              children: [
                                Expanded(
                                  child: _BigCard(
                                    title: 'الإيرادات',
                                    value: '${(_data!['total_revenue'] ?? 0).toStringAsFixed(2)} د.أ',
                                    icon: Icons.monetization_on_outlined,
                                    color: AppColors.teal,
                                    h: h, w: w,
                                  ),
                                ),
                                SizedBox(width: w * 0.03),
                                Expanded(
                                  child: _BigCard(
                                    title: 'الطلبات',
                                    value: '${_data!['total_orders'] ?? 0}',
                                    icon: Icons.receipt_long_outlined,
                                    color: AppColors.navy,
                                    h: h, w: w,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: h * 0.02),

                            // Stats grid
                            Text(
                              'الإحصائيات',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: h * 0.015),

                            GridView.count(
                              crossAxisCount: 3,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisSpacing: w * 0.03,
                              mainAxisSpacing: h * 0.015,
                              childAspectRatio: 1.1,
                              children: [
                                _StatTile(
                                  label: 'المنتجات',
                                  value: '${_data!['products_count'] ?? 0}',
                                  icon: Icons.inventory_2_outlined,
                                  color: AppColors.purple,
                                ),
                                _StatTile(
                                  label: 'المتابعين',
                                  value: '${_data!['followers_count'] ?? 0}',
                                  icon: Icons.people_outline,
                                  color: AppColors.teal,
                                ),
                                _StatTile(
                                  label: 'الريلز',
                                  value: '${_data!['reels_count'] ?? 0}',
                                  icon: Icons.video_library_outlined,
                                  color: AppColors.orange,
                                ),
                                _StatTile(
                                  label: 'المشاهدات',
                                  value: '${_data!['total_views'] ?? 0}',
                                  icon: Icons.visibility_outlined,
                                  color: Colors.blue,
                                ),
                                _StatTile(
                                  label: 'التقييمات',
                                  value: '${_data!['reviews_count'] ?? 0}',
                                  icon: Icons.star_outline,
                                  color: Colors.amber.shade700,
                                ),
                                _StatTile(
                                  label: 'التقييم',
                                  value: '${(_data!['rating'] ?? 0).toStringAsFixed(1)}',
                                  icon: Icons.star_rounded,
                                  color: Colors.amber,
                                ),
                              ],
                            ),
                            SizedBox(height: h * 0.025),

                            // Orders breakdown
                            Text(
                              'حالة الطلبات',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: h * 0.015),

                            _OrderStatusRow(
                              label: 'بانتظار التأكيد',
                              count: _data!['pending_orders'] ?? 0,
                              total: _data!['total_orders'] ?? 1,
                              color: Colors.orange,
                              h: h, w: w,
                            ),
                            SizedBox(height: h * 0.01),
                            _OrderStatusRow(
                              label: 'تم التوصيل',
                              count: _data!['delivered_orders'] ?? 0,
                              total: _data!['total_orders'] ?? 1,
                              color: AppColors.teal,
                              h: h, w: w,
                            ),
                            SizedBox(height: h * 0.035),
                            _buildReelsAnalytics(context, _data!, h, w),
                            SizedBox(height: h * 0.035),
                            _buildSalesBoosterInsights(context, _data!, h, w),
                            SizedBox(height: h * 0.05),
                          ]),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildSalesBoosterInsights(BuildContext context, Map<String, dynamic> data, double h, double w) {
    final theme = Theme.of(context);
    final reelsCount = data['reels_count'] ?? 0;
    final followersCount = data['followers_count'] ?? 0;
    final rating = (data['rating'] ?? 0.0) as num;
    final reviewsCount = data['reviews_count'] ?? 0;

    final List<Map<String, dynamic>> insights = [];

    // 1. Reels Action Advice
    if (reelsCount == 0) {
      insights.add({
        'icon': Icons.video_library_rounded,
        'title': 'ضاعف تفاعلك بنشر أول ريلز لمتجرك 🎥',
        'desc': 'المتاجر التي تنشر ريلز واحد على الأقل تحصل على تفاعل أكبر بـ 4 أضعاف وتزيد مبيعاتها بنسبة 35%! انشر فيديو تعريفي اليوم.',
        'cta': 'انشر ريلز الآن',
        'color': AppColors.orange,
        'action': () => context.push('/merchant/add-reel'),
      });
    } else {
      insights.add({
        'icon': Icons.auto_awesome_rounded,
        'title': 'حافظ على نشاط متجرك بالفيديو ✨',
        'desc': 'نصيحة ذكية: استهدف نشر ريلز جديد كل يومين للظهور بشكل متكرر في صفحة الاستكشاف وجذب المزيد من الزوار.',
        'cta': 'انشر ريلز جديد',
        'color': AppColors.purple,
        'action': () => context.push('/merchant/add-reel'),
      });
    }

    // 2. Followers Action Advice
    if (followersCount < 10) {
      insights.add({
        'icon': Icons.share_rounded,
        'title': 'احصل على متابعين وباشر النمو 📢',
        'desc': 'قم بمشاركة رابط متجرك على واتساب أو إنستغرام لدعوة زبائنك الحاليين لمتابعتك على شوفها والحصول على شارة التوثيق.',
        'cta': 'مشاركة المتجر للزبائن',
        'color': AppColors.teal,
        'action': () {
          final storeId = data['store_id']?.toString() ?? '';
          final storeName = data['store_name']?.toString() ?? 'متجري';
          DeepLinkService.shareStore(storeId: storeId, storeName: storeName);
        },
      });
    }

    // 3. Customer Satisfaction / Rating Advice
    if (rating < 4.5 && reviewsCount > 0) {
      insights.add({
        'icon': Icons.star_border_purple500_rounded,
        'title': 'ارفع تقييم متجرك لزيادة الثقة ⭐',
        'desc': 'الزبائن يثقون بالمتاجر ذات التقييمات الأعلى من 4.5. حاول الاستجابة للطلبات بسرعة لرفع تقييمك العام.',
        'cta': 'إدارة الطلبات',
        'color': Colors.amber.shade700,
        'action': () => context.push('/merchant/orders'),
      });
    }

    // 4. Golden Hours
    insights.add({
      'icon': Icons.schedule_rounded,
      'title': 'أوقات النشر الذهبية لعملائك ⏰',
      'desc': 'يتواجد أغلب مستخدمي التطبيق بين الساعة 6 مساءً و 9 مساءً. هذا هو الوقت الأمثل لنشر فيديوهاتك لتحصل على أكبر قدر من المشاهدات.',
      'cta': null,
      'color': Colors.blue,
      'action': null,
    });

    // 5. Store Customizations
    insights.add({
      'icon': Icons.tune_rounded,
      'title': 'حدث خدمات ومميزات المتجر ⚙️',
      'desc': 'الزبائن يفضلون البحث عن متاجر توفر خدمات محددة مثل (توصيل متوفر، دفع إلكتروني، واي فاي مجاني). حدّث ميزاتك الآن لتظهر في الفلاتر.',
      'cta': 'تحديث ميزات متجري',
      'color': Colors.pink,
      'action': () => context.push('/merchant/store-profile'),
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.teal.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.bolt_rounded,
                color: AppColors.teal,
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'مستشار المبيعات والنمو الذكي',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.navy,
                fontSize: 16,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...insights.map((ins) => _buildInsightCard(context, ins, h, w)),
      ],
    );
  }

  Widget _buildInsightCard(BuildContext context, Map<String, dynamic> insight, double h, double w) {
    final theme = Theme.of(context);
    final Color color = insight['color'] as Color;
    final IconData icon = insight['icon'] as IconData;
    final String title = insight['title'] as String;
    final String desc = insight['desc'] as String;
    final String? cta = insight['cta'] as String?;
    final VoidCallback? action = insight['action'] as VoidCallback?;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      desc,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.hintColor,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (cta != null && action != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: ElevatedButton(
                onPressed: action,
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      cta,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_back_ios_rounded, size: 10, color: Colors.white),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReelsAnalytics(BuildContext context, Map<String, dynamic> data, double h, double w) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final List<dynamic> reelsList = data['reels_details'] ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.purple.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.video_library_rounded,
                color: AppColors.purple,
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'تحليلات أداء الفيديوهات (Reels Analytics)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.navy,
                fontSize: 16,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (reelsList.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            width: double.infinity,
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
            ),
            child: Column(
              children: [
                Icon(Icons.video_collection_outlined, size: 40, color: cs.onSurface.withValues(alpha: 0.3)),
                const SizedBox(height: 10),
                Text(
                  'لا توجد فيديوهات نشطة حالياً لقياس أدائها.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => context.push('/merchant/add-reel'),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('انشر أول فيديو ريلز'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.purple,
                    side: const BorderSide(color: AppColors.purple),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: reelsList.length,
            itemBuilder: (context, index) {
              final r = reelsList[index] as Map<String, dynamic>;
              final title = r['title']?.toString() ?? 'ريلز بدون عنوان';
              final thumb = r['thumbnail_url']?.toString() ?? '';
              final views = (r['views_count'] as num?)?.toInt() ?? 0;
              final likes = (r['likes_count'] as num?)?.toInt() ?? 0;
              final saves = (r['saves_count'] as num?)?.toInt() ?? 0;
              final clicks = (r['clicks_count'] as num?)?.toInt() ?? 0;
              final completions = (r['completions_count'] as num?)?.toInt() ?? 0;
              final sales = (r['sales_count'] as num?)?.toInt() ?? 0;
              final revenue = (r['revenue'] as num?)?.toDouble() ?? 0.0;

              // KPI Calculations
              final double completionRate = views > 0 ? (completions / views) * 100 : 0.0;
              final double ctr = views > 0 ? (clicks / views) * 100 : 0.0;

              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Section: Thumbnail, Title, Views
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 60,
                            height: 80,
                            color: Colors.grey.shade900,
                            child: thumb.isNotEmpty
                                ? Image.network(
                                    UploadApi.fullUrl(thumb),
                                    fit: BoxFit.cover,
                                    errorBuilder: (c, e, s) => const Center(
                                      child: Icon(Icons.movie_creation_outlined, color: Colors.white30),
                                    ),
                                  )
                                : const Center(
                                    child: Icon(Icons.movie_creation_outlined, color: Colors.white30),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.navy,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 8),
                              // Sub stats (Views, Likes, Saves)
                              Row(
                                children: [
                                  _buildSubStat(Icons.visibility_outlined, '$views', Colors.grey),
                                  const SizedBox(width: 12),
                                  _buildSubStat(Icons.favorite_border_rounded, '$likes', Colors.redAccent),
                                  const SizedBox(width: 12),
                                  _buildSubStat(Icons.bookmark_border_rounded, '$saves', Colors.amber),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24, thickness: 0.5),
                    
                    // KPIs Section (Completion Rate, CTR)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildCircularKPI(
                          title: 'معدل الإتمام',
                          percent: completionRate,
                          color: AppColors.purple,
                          context: context,
                        ),
                        _buildCircularKPI(
                          title: 'CTR وسم المنتج',
                          percent: ctr,
                          color: AppColors.orange,
                          context: context,
                        ),
                      ],
                    ),
                    const Divider(height: 24, thickness: 0.5),

                    // Conversion/Sales attribution Section
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                            decoration: BoxDecoration(
                              color: AppColors.teal.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.shopping_bag_outlined, color: AppColors.teal, size: 20),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'المبيعات الناتجة',
                                      style: TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'Cairo'),
                                    ),
                                    Text(
                                      '$sales قطع',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.teal,
                                        fontFamily: 'Cairo',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.monetization_on_outlined, color: Colors.green, size: 20),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'الأرباح المباشرة',
                                      style: TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'Cairo'),
                                    ),
                                    Text(
                                      '${revenue.toStringAsFixed(2)} د.أ',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green,
                                        fontFamily: 'Cairo',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildSubStat(IconData icon, String value, Color color) {
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          value,
          style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
        ),
      ],
    );
  }

  Widget _buildCircularKPI({
    required String title,
    required double percent,
    required Color color,
    required BuildContext context,
  }) {
    final theme = Theme.of(context);
    return Column(
      children: [
        SizedBox(
          width: 50,
          height: 50,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: percent / 100,
                backgroundColor: color.withValues(alpha: 0.1),
                color: color,
                strokeWidth: 4.5,
              ),
              Text(
                '${percent.toStringAsFixed(0)}%',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 11,
            color: theme.hintColor,
          ),
        ),
      ],
    );
  }
}

class _BigCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  final Color color;
  final double h, w;

  const _BigCard({
    required this.title, required this.value,
    required this.icon, required this.color,
    required this.h, required this.w,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: h * 0.03),
          SizedBox(height: h * 0.01),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          SizedBox(height: h * 0.004),
          Text(title, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;

  const _StatTile({
    required this.label, required this.value,
    required this.icon, required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.hintColor,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderStatusRow extends StatelessWidget {
  final String label;
  final int count, total;
  final Color color;
  final double h, w;

  const _OrderStatusRow({
    required this.label, required this.count, required this.total,
    required this.color, required this.h, required this.w,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = total > 0 ? count / total : 0.0;

    return Container(
      padding: EdgeInsets.all(w * 0.035),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: theme.textTheme.bodyMedium),
              Text(
                '$count',
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          SizedBox(height: h * 0.008),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              backgroundColor: color.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: h * 0.006,
            ),
          ),
        ],
      ),
    );
  }
}

// Skeleton placeholder for the analytics screen — mirrors the real layout
// (gradient header + stat tiles grid) so first-load feels instant. Replaced
// the bare `CircularProgressIndicator` which left users staring at a blank
// gray screen for 1-2 seconds — the slowest screen in the app got the
// weakest perceived-perf treatment.
class _AnalyticsSkeleton extends StatelessWidget {
  final double h, w;
  const _AnalyticsSkeleton({required this.h, required this.w});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header band
        Container(
          height: h * 0.18,
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.navy, AppColors.purple],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
          ),
        ),
        SizedBox(height: h * 0.02),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: w * 0.05),
          child: GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.5,
            children: List.generate(
              4,
              (_) => ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ShimmerBox(width: double.infinity, height: h * 0.12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Error state: icon + Arabic message + retry CTA. The previous version
// was just `Text("تعذر تحميل البيانات")` centered with no recovery path.
class _AnalyticsErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _AnalyticsErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.purple.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.bar_chart_rounded,
                size: 36,
                color: AppColors.purple,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text("إعادة المحاولة"),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.purple,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22, vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
