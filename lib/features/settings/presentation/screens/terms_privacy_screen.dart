import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class TermsPrivacyScreen extends StatefulWidget {
  const TermsPrivacyScreen({super.key});

  @override
  State<TermsPrivacyScreen> createState() => _TermsPrivacyScreenState();
}

class _TermsPrivacyScreenState extends State<TermsPrivacyScreen>
    with TickerProviderStateMixin {
  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;

  late final AnimationController _bodyController;
  late final Animation<double> _bodyOpacity;
  late final Animation<Offset> _bodySlide;

  late final TabController _tabController;

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 2, vsync: this);

    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );

    _bodyController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _bodyOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _bodyController, curve: Curves.easeOut),
    );
    _bodySlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(
      CurvedAnimation(parent: _bodyController, curve: Curves.easeOutCubic),
    );

    _startEntrance();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _headerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    _bodyController.forward();
  }

  @override
  void dispose() {
    _headerController.dispose();
    _bodyController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: SafeArea(
          child: Column(
            children: [
              // ====== Header ======
              FadeTransition(
                opacity: _headerOpacity,
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(px, h * 0.015, px, 0),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.navy, AppColors.purple],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.of(context).maybePop(),
                            child: Container(
                              padding: EdgeInsets.all(h * 0.01),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius:
                                    BorderRadius.circular(h * 0.012),
                              ),
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                color: Colors.white,
                                size: h * 0.022,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            Icons.privacy_tip_outlined,
                            color: Colors.white.withValues(alpha: 0.8),
                            size: h * 0.026,
                          ),
                        ],
                      ),
                      SizedBox(height: h * 0.02),
                      Text(
                        'الخصوصية والشروط',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: h * 0.005),
                      Text(
                        'اطّلع على الشروط وسياسة الخصوصية',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      SizedBox(height: h * 0.015),
                      TabBar(
                        controller: _tabController,
                        indicatorColor: AppColors.teal,
                        indicatorWeight: 3,
                        labelColor: Colors.white,
                        unselectedLabelColor: Colors.white.withValues(alpha: 0.5),
                        labelStyle: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        unselectedLabelStyle:
                            theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                        dividerHeight: 0,
                        tabs: const [
                          Tab(text: 'الشروط والأحكام'),
                          Tab(text: 'سياسة الخصوصية'),
                        ],
                        onTap: (_) => HapticFeedback.selectionClick(),
                      ),
                    ],
                  ),
                ),
              ),

              // ====== Body ======
              Expanded(
                child: SlideTransition(
                  position: _bodySlide,
                  child: FadeTransition(
                    opacity: _bodyOpacity,
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _LegalContent(
                          sections: _termsContent,
                        ),
                        _LegalContent(
                          sections: _privacyContent,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================

class _LegalContent extends StatelessWidget {
  final List<_LegalSection> sections;
  const _LegalContent({required this.sections});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(px, h * 0.02, px, h * 0.03),
      itemCount: sections.length,
      itemBuilder: (context, index) {
        final section = sections[index];
        return Container(
          margin: EdgeInsets.only(bottom: h * 0.015),
          padding: EdgeInsets.all(w * 0.04),
          decoration: BoxDecoration(
            color: isLight
                ? theme.cardColor
                : cs.surfaceContainerHighest.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(h * 0.018),
            border: Border.all(color: cs.outline.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(h * 0.008),
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(h * 0.01),
                    ),
                    child: Icon(
                      section.icon,
                      size: h * 0.02,
                      color: AppColors.teal,
                    ),
                  ),
                  SizedBox(width: w * 0.03),
                  Expanded(
                    child: Text(
                      section.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: h * 0.012),
              Text(
                section.body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.7,
                  color: cs.onSurface.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LegalSection {
  final IconData icon;
  final String title;
  final String body;
  const _LegalSection({
    required this.icon,
    required this.title,
    required this.body,
  });
}

// ================================================================
// Content
// ================================================================

const _termsContent = <_LegalSection>[
  _LegalSection(
    icon: Icons.description_outlined,
    title: 'مقدمة',
    body:
        'مرحبا بك في تطبيق Shoofha. باستخدامك لهذا التطبيق فإنك توافق على الالتزام بهذه الشروط والأحكام. يرجى قراءتها بعناية قبل استخدام التطبيق. في حال عدم موافقتك على أي من هذه الشروط، يرجى عدم استخدام التطبيق.',
  ),
  _LegalSection(
    icon: Icons.account_circle_outlined,
    title: 'حساب المستخدم',
    body:
        'يجب أن يكون عمرك 16 عاما على الأقل لاستخدام التطبيق. أنت مسؤول عن الحفاظ على سرية معلومات حسابك وكلمة المرور الخاصة بك. يحق لنا تعليق أو إلغاء حسابك في حال انتهاك هذه الشروط أو استخدام التطبيق بطريقة غير مشروعة.',
  ),
  _LegalSection(
    icon: Icons.store_outlined,
    title: 'خدمات المتاجر',
    body:
        'يوفر التطبيق منصة تربط بين المتاجر والعملاء. لا تتحمل Shoofha مسؤولية جودة المنتجات أو الخدمات المقدمة من المتاجر. جميع المعاملات التجارية تتم بين العميل والمتجر مباشرة. نحن نعمل كوسيط تقني فقط لتسهيل عملية التواصل والشراء.',
  ),
  _LegalSection(
    icon: Icons.payment_outlined,
    title: 'المدفوعات والإرجاع',
    body:
        'جميع الأسعار المعروضة بالدينار الأردني وتشمل الضرائب المطبقة. يتم معالجة المدفوعات عبر بوابات دفع آمنة ومعتمدة. سياسة الإرجاع والاستبدال تخضع لشروط كل متجر على حدة. في حال وجود نزاع، سنعمل على تسهيل التواصل بين الأطراف.',
  ),
  _LegalSection(
    icon: Icons.gavel_outlined,
    title: 'حدود المسؤولية',
    body:
        'يتم تقديم التطبيق "كما هو" دون أي ضمانات صريحة أو ضمنية. لا نتحمل المسؤولية عن أي أضرار مباشرة أو غير مباشرة ناتجة عن استخدام التطبيق. نحتفظ بالحق في تعديل هذه الشروط في أي وقت مع إشعار المستخدمين بالتغييرات الجوهرية.',
  ),
  _LegalSection(
    icon: Icons.copyright_outlined,
    title: 'الملكية الفكرية',
    body:
        'جميع المحتويات والتصاميم والعلامات التجارية في التطبيق هي ملك لشركة Shoofha أو مرخصة لها. يحظر نسخ أو توزيع أو تعديل أي محتوى من التطبيق دون إذن كتابي مسبق. المحتوى المنشور من قبل المتاجر يبقى ملكا لأصحابه.',
  ),
];

const _privacyContent = <_LegalSection>[
  _LegalSection(
    icon: Icons.info_outline,
    title: 'المعلومات التي نجمعها',
    body:
        'نقوم بجمع المعلومات التي تقدمها لنا مباشرة عند إنشاء حسابك مثل الاسم ورقم الهاتف والبريد الإلكتروني. كما نجمع معلومات الاستخدام تلقائيا مثل نوع الجهاز ونظام التشغيل وسجل التصفح داخل التطبيق لتحسين تجربة الاستخدام.',
  ),
  _LegalSection(
    icon: Icons.location_on_outlined,
    title: 'بيانات الموقع',
    body:
        'نستخدم بيانات موقعك الجغرافي لعرض المتاجر القريبة منك وتقديم عروض مخصصة بناء على منطقتك. يمكنك تعطيل خدمات الموقع من إعدادات جهازك في أي وقت، مع العلم أن بعض ميزات التطبيق قد لا تعمل بشكل كامل بدون هذه الخدمة.',
  ),
  _LegalSection(
    icon: Icons.security_outlined,
    title: 'حماية البيانات',
    body:
        'نستخدم تقنيات تشفير متقدمة لحماية بياناتك الشخصية والمالية. يتم تخزين جميع البيانات على خوادم آمنة ومحمية. لا نشارك معلوماتك الشخصية مع أطراف ثالثة إلا في الحالات المنصوص عليها في هذه السياسة أو بموافقتك الصريحة.',
  ),
  _LegalSection(
    icon: Icons.share_outlined,
    title: 'مشاركة البيانات',
    body:
        'قد نشارك بعض معلوماتك مع المتاجر التي تتعامل معها لإتمام الطلبات وتوصيلها. نشارك البيانات مع مزودي الخدمات الموثوقين الذين يساعدوننا في تشغيل التطبيق مثل خدمات الدفع والتحليلات. لن نبيع بياناتك الشخصية لأي جهة تسويقية.',
  ),
  _LegalSection(
    icon: Icons.cookie_outlined,
    title: 'ملفات الارتباط والتتبع',
    body:
        'نستخدم ملفات الارتباط والتقنيات المشابهة لتحسين أداء التطبيق وتخصيص المحتوى المعروض لك. تساعدنا هذه التقنيات في فهم كيفية استخدامك للتطبيق لتقديم تجربة أفضل. يمكنك التحكم في إعدادات ملفات الارتباط من خلال إعدادات متصفحك.',
  ),
  _LegalSection(
    icon: Icons.edit_outlined,
    title: 'حقوقك',
    body:
        'يحق لك الوصول إلى بياناتك الشخصية وتعديلها أو حذفها في أي وقت من خلال إعدادات حسابك. يمكنك طلب نسخة من جميع البيانات التي نحتفظ بها عنك. كما يحق لك الاعتراض على معالجة بياناتك لأغراض التسويق المباشر عبر التواصل مع فريق الدعم.',
  ),
];
