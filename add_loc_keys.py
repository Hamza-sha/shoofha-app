import re

with open('lib/core/localization/app_localizations.dart', 'r', encoding='utf-8') as f:
    code = f.read()

en_keys = '''      // Cart Screen
      'cart_empty': 'Your cart is empty',
      'cart_empty_subtitle': 'Start exploring stores and products, then add what you love to your cart.',
      'start_shopping': 'Start Shopping',
      'explore_reels': 'Explore Reels',
      'checkout_cta': 'Complete Purchase',
      'undo': 'Undo',
      'item_removed': 'Removed',
      'currency': 'JD',
      'currency_per_unit': 'JD per item',
      'items_in_cart': 'items in cart',

      // Profile Screen
      'shoofha_user': 'Shoofha User',
      'login_to_access_features': 'Log in to access all features',
      'commerce_section': 'Shopping & Commerce',
      'my_orders': 'My Orders',
      'favorites': 'Favorites',
      'manage_my_store': 'Manage My Store',
      'view_my_store_as_customer': 'View My Store as Customer',
      'store_open_error': 'Could not open your store right now',
      'open_store_on_shoofha': 'Open Your Store on Shoofha',
      'store_pending_review': 'My Store — Under Review',
      'store_needs_review': 'My Store — Needs Review',
      'store_complete_verification': 'My Store — Complete Verification',
      'communication_settings': 'Communication & Settings',
      'notifications': 'Notifications',
      'settings': 'Settings',
      'about_shoofha': 'About Shoofha',
      'help_center': 'Help Center',
      'privacy_terms': 'Privacy & Terms',
      'logout_confirm': 'Are you sure you want to log out?',
      'login_or_signup': 'Log In / Create Account',
      'guest_browse_prompt': 'You are browsing as a guest. Log in to save orders and favorites!',

      // Merchant Dashboard
      'my_store': 'My Store',
      'followers': 'Followers',
      'edit_profile': 'Edit Profile',
      'add_product': 'Add Product',
      'create_reel': 'Create Reel',
      'reports': 'Reports',
      'no_products_yet': 'No products yet',
      'add_first_product': 'Add your first product and start selling',
      'no_reels_yet': 'No reels yet',
      'add_first_reel': 'Create your first reel to attract customers',

      // Complaints & Settings
      'complaints': 'Support & Complaints',
      'language': 'Language',
      'dark_mode': 'Dark Mode',
'''

ar_keys = '''      // Cart Screen
      'cart_empty': 'سلتك فاضية حالياً',
      'cart_empty_subtitle': 'ابدأ باستكشاف المتاجر والمنتجات وأضف ما يعجبك إلى السلة.',
      'start_shopping': 'ابدأ التسوق',
      'explore_reels': 'استكشاف الريلز',
      'checkout_cta': 'إتمام الشراء',
      'undo': 'تراجع',
      'item_removed': 'تم حذف',
      'currency': 'د.أ',
      'currency_per_unit': 'د.أ للقطعة',
      'items_in_cart': 'عنصر في السلة',

      // Profile Screen
      'shoofha_user': 'مستخدم Shoofha',
      'login_to_access_features': 'سجّل دخولك للوصول لكل المزايا',
      'commerce_section': 'العمليات والتجارة',
      'my_orders': 'طلباتي',
      'favorites': 'المفضلة',
      'manage_my_store': 'إدارة متجري',
      'view_my_store_as_customer': 'عرض متجري كزبون',
      'store_open_error': 'تعذّر فتح متجرك حالياً',
      'open_store_on_shoofha': 'افتح متجرك على شوفها',
      'store_pending_review': 'متجري — قيد المراجعة',
      'store_needs_review': 'متجري — يحتاج مراجعة',
      'store_complete_verification': 'متجري — أكمل التوثيق',
      'communication_settings': 'التواصل والإعدادات',
      'notifications': 'الإشعارات',
      'settings': 'الإعدادات',
      'about_shoofha': 'عن شوفها',
      'help_center': 'مركز المساعدة',
      'privacy_terms': 'الخصوصية والشروط',
      'logout_confirm': 'متأكد إنك بدك تسجل خروج؟',
      'login_or_signup': 'تسجيل الدخول / إنشاء حساب',
      'guest_browse_prompt': 'أنت تتصفح كزائر. سجّل الدخول لحفظ طلباتك ومفضلتك!',

      // Merchant Dashboard
      'my_store': 'متجري',
      'followers': 'متابعين',
      'edit_profile': 'تعديل الملف الشخصي',
      'add_product': 'أضف منتج',
      'create_reel': 'أنشئ ريل',
      'reports': 'التقارير',
      'no_products_yet': 'لا توجد منتجات بعد',
      'add_first_product': 'أضف منتجك الأول وابدأ البيع',
      'no_reels_yet': 'لا يوجد ريلز بعد',
      'add_first_reel': 'أنشئ أول ريل لجذب الزبائن',

      // Complaints & Settings
      'complaints': 'الدعم والشكاوى',
      'language': 'اللغة',
      'dark_mode': 'الوضع الداكن',
'''

code = code.replace('''    'en': {''', f'''    'en': {{\n{en_keys}''', 1)
code = code.replace('''    'ar': {''', f'''    'ar': {{\n{ar_keys}''', 1)

with open('lib/core/localization/app_localizations.dart', 'w', encoding='utf-8') as f:
    f.write(code)

print('app_localizations updated with all new keys!')
