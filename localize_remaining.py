import re

def localize_file(filepath, string_map, also_directionality=True):
    with open(filepath, 'r', encoding='utf-8') as f:
        code = f.read()

    # Add import if missing
    if 'app_localizations.dart' not in code:
        # find last shoofha import
        lines = code.split('\n')
        last_import_idx = 0
        for i, line in enumerate(lines):
            if line.startswith('import '):
                last_import_idx = i
        lines.insert(last_import_idx + 1, "import 'package:shoofha/core/localization/app_localizations.dart';")
        code = '\n'.join(lines)

    # Replace Arabic string literals with key references
    for ar, key in string_map.items():
        # const Text('ar') -> Text(AppLocalizations.of(context).tr('key'))
        code = code.replace(f"const Text('{ar}')", f"Text(AppLocalizations.of(context).tr('{key}'))")
        code = code.replace(f"const Text(\"{ar}\")", f"Text(AppLocalizations.of(context).tr('{key}'))")
        # Text('ar') -> Text(AppLocalizations.of(context).tr('key'))
        code = code.replace(f"Text('{ar}')", f"Text(AppLocalizations.of(context).tr('{key}'))")
        # child: const Text('ar') -> child: Text(AppLocalizations.of(context).tr('key'))
        code = code.replace(f"child: const Text('{ar}')", f"child: Text(AppLocalizations.of(context).tr('{key}'))")
        code = code.replace(f"child: Text('{ar}')", f"child: Text(AppLocalizations.of(context).tr('{key}'))")
        # title: 'ar' -> title: AppLocalizations.of(context).tr('key')
        code = code.replace(f"title: '{ar}'", f"title: AppLocalizations.of(context).tr('{key}')")
        # subtitle: 'ar' -> subtitle: AppLocalizations.of(context).tr('key')
        code = code.replace(f"subtitle: '{ar}'", f"subtitle: AppLocalizations.of(context).tr('{key}')")
        # hintText: 'ar' -> hintText: AppLocalizations.of(context).tr('key')  
        code = code.replace(f"hintText: '{ar}'", f"hintText: AppLocalizations.of(context).tr('{key}')")
        # label: 'ar' -> label: AppLocalizations.of(context).tr('key')
        code = code.replace(f"label: '{ar}'", f"label: AppLocalizations.of(context).tr('{key}')")
        # labelText: 'ar'
        code = code.replace(f"labelText: '{ar}'", f"labelText: AppLocalizations.of(context).tr('{key}')")
        # bare string in return/assignment (error messages etc.)
        code = code.replace(f"return '{ar}';", f"return '{key}';")

    # Fix directionality
    if also_directionality:
        code = code.replace(
            'textDirection: TextDirection.rtl,',
            'textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,'
        )

    with open(filepath, 'w', encoding='utf-8') as f:
        f.write(code)
    print(f'DONE: {filepath} localized!')


# ══════════════════════════════════════════════════════════════
# 1. CHECKOUT SCREEN
# ══════════════════════════════════════════════════════════════
checkout_map = {
    'الرجاء تحديد عنوان التوصيل': 'checkout_enter_address',
    'طلبات متعددة': 'multi_store_orders_title',
    'إلغاء': 'cancel',
    'متابعة': 'continue_btn',
    'مدفوع إلكترونياً': 'paid_electronically',
    'الدفع عند الاستلام': 'cash_on_delivery',
    'استلام من المتجر': 'pickup_from_store',
    'طلب تم دفعه إلكترونياً': 'order_paid_electronically',
    'الكوبون غير صحيح أو منتهي الصلاحية': 'coupon_invalid_or_expired',
    'شروط الكوبون لا تنطبق على سلتك': 'coupon_conditions_not_met',
    'لقد تم استخدام هذا الكوبون مسبقاً': 'coupon_already_used',
    'تأكد من اتصالك بالإنترنت': 'check_internet',
    'الكوبون غير صالح': 'coupon_invalid',
    'هذا المتجر لم يكتمل توثيقه — لا يمكن استلام الطلب الآن': 'store_not_verified',
    'بعض المنتجات لم تعد متوفرة، راجع سلتك': 'products_unavailable',
    'الجلسة انتهت — سجّل دخول من جديد': 'session_expired',
    'تعذّر الاتصال — تأكد من الإنترنت وحاول ثانية': 'connection_failed_retry',
    'فشل الدفع الإلكتروني، حاول ثانية أو اختر الدفع عند الاستلام': 'stripe_payment_failed',
    'حدث خطأ غير متوقع — حاول ثانية بعد قليل': 'unexpected_error_retry',
    'تراجع': 'undo',
    'إتمام الطلب': 'complete_order_title',
    'لا يوجد عناصر في السلة لإتمام الطلب.': 'no_cart_items_for_checkout',
    'الرجوع للسلة': 'back_to_cart',
    'طريقة الاستلام': 'delivery_method',
    'توصيل للعنوان': 'deliver_to_address',
    'الاستلام من المتجر': 'pickup_from_store_option',
    'عنوان التوصيل': 'delivery_address',
    'موقع الاستلام': 'pickup_location',
    'لم يتم تحديد عنوان التوصيل': 'no_address_set',
    'تعديل': 'edit',
    'سيتم تجهيز الطلب للاستلام من المتجر.\n(سيظهر عنوان المتجر الحقيقي لاحقاً)': 'pickup_order_note',
    'المنتجات': 'products',
    'طريقة الدفع': 'payment_method',
    'دفع آمن عبر Stripe': 'secure_stripe_payment',
    'كوبون خصم': 'discount_coupon',
    'أدخل رمز الكوبون': 'enter_coupon_code',
    'تطبيق': 'apply_coupon',
    'المجموع': 'subtotal',
    'التوصيل': 'delivery_fee',
    'خصم الكوبون': 'coupon_discount',
    'الإجمالي': 'total',
    'جاري تأكيد الطلب...': 'confirming_order',
    'تأكيد الطلب': 'confirm_order',
    'عنوان التوصيل': 'delivery_address_sheet_title',
    'المدينة': 'city',
    'المنطقة / الحي': 'area_neighborhood',
    'الشارع': 'street',
    'رقم المبنى / الطابق / الشقة': 'building_floor_apt',
    'ملاحظات للسائق (اختياري)': 'driver_notes',
    'الرجاء إدخال عنوان مختصر على الأقل': 'enter_at_least_short_address',
    'حفظ العنوان': 'save_address',
}

localize_file(
    'lib/features/commerce/presentation/screens/checkout_screen.dart',
    checkout_map,
    also_directionality=True
)

# Fix some that can't be simple-replaced because they're in string interpolation
with open('lib/features/commerce/presentation/screens/checkout_screen.dart', 'r', encoding='utf-8') as f:
    code = f.read()

# Multi-store dialog content
code = code.replace(
    "'سلتك تحتوي منتجات من ${groups.length} متاجر، '\n            'راح يتم إنشاء ${groups.length} طلبات منفصلة — '\n            'طلب لكل متجر.'\n            '${_paymentMethod == PaymentMethod.visa ? '\\n\\nVisa: سيتم الخصم مرة واحدة لكل متجر.' : ''}'",
    "AppLocalizations.of(context).tr('multi_store_content').replaceAll('%n', groups.length.toString())"
)

# Partial orders error message
code = code.replace(
    "'\\nتم إنشاء ${placedOrderIds.length} طلب/طلبات بنجاح قبل الخطأ.'",
    "'\\n${AppLocalizations.of(context).tr('partial_orders_created').replaceAll('%n', placedOrderIds.length.toString())}'"
)

# Snackbar delete item
code = code.replace(
    "content: Text('تم حذف ${current.productName}'),",
    "content: Text('${AppLocalizations.of(context).tr(\"item_removed\")}: ${current.productName}'),"
)

# Summary row labels
code = code.replace(
    "_SummaryRow(label: 'المجموع', value: cartState.subTotal),",
    "_SummaryRow(label: AppLocalizations.of(context).tr('subtotal'), value: cartState.subTotal),"
)
code = code.replace(
    "_SummaryRow(\n                        label: 'التوصيل',",
    "_SummaryRow(\n                        label: AppLocalizations.of(context).tr('delivery_fee'),"
)
code = code.replace(
    "_SummaryRow(\n                          label: 'خصم الكوبون',",
    "_SummaryRow(\n                          label: AppLocalizations.of(context).tr('coupon_discount'),"
)
code = code.replace(
    "_SummaryRow(\n                        label: 'الإجمالي',",
    "_SummaryRow(\n                        label: AppLocalizations.of(context).tr('total'),"
)

# SummaryRow currency
code = code.replace(
    "Text('${value.toStringAsFixed(2)} د.أ', style: discountStyle)",
    "Text('${value.toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency')}', style: discountStyle)"
)
code = code.replace(
    "'${product.price.toStringAsFixed(2)} د.أ للقطعة'",
    "'${product.price.toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency_per_unit')}'"
)
code = code.replace(
    "'${(product.price * quantity).toStringAsFixed(2)} د.أ'",
    "'${(product.price * quantity).toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency')}'"
)

# متجر fallback
code = code.replace("name: 'متجر',", "name: AppLocalizations.of(context).tr('store'),")

with open('lib/features/commerce/presentation/screens/checkout_screen.dart', 'w', encoding='utf-8') as f:
    f.write(code)

print('DONE: Checkout additional strings patched!')


# ══════════════════════════════════════════════════════════════
# 2. HOME SCREEN
# ══════════════════════════════════════════════════════════════
home_map = {
    'الرئيسية': 'home',
    'لك': 'for_you',
    'المتابَعة': 'following',
    'الحسابات التي تتابعها': 'following_accounts',
    'استكشف ومتاجر أخرى': 'explore_stores',
    'جاري التحميل...': 'loading',
    'حدث خطأ': 'error',
    'لا توجد منتجات': 'no_products',
    'اشترك في متجر لترى منتجاتهم هنا': 'follow_store_to_see_products',
    'استكشف المتاجر': 'explore_stores_btn',
}

localize_file(
    'lib/features/home/presentation/screens/home_screen.dart',
    home_map,
    also_directionality=True
)


# ══════════════════════════════════════════════════════════════
# 3. COMPLAINTS SCREEN
# ══════════════════════════════════════════════════════════════
complaints_map = {
    'الشكاوى والدعم': 'complaints_title',
    'شكواي': 'my_complaints',
    'لا توجد شكاوى': 'no_complaints',
    'رفع شكوى': 'submit_complaint',
    'الموضوع': 'complaint_subject',
    'تفاصيل الشكوى': 'complaint_details',
    'إرسال الشكوى': 'send_complaint',
    'رد الإدارة:': 'admin_reply',
    'مفتوحة': 'status_open',
    'قيد المراجعة': 'status_in_review',
    'محلولة': 'status_resolved',
    'مغلقة': 'status_closed',
    'حدث خطأ': 'error',
    'إعادة المحاولة': 'general_retry',
    'إلغاء': 'cancel',
    'إرسال': 'send',
}

localize_file(
    'lib/features/support/presentation/screens/complaints_screen.dart',
    complaints_map,
    also_directionality=True
)


print('DONE: All files localized!')
