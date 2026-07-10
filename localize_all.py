# localize_all.py — Localize all remaining screens at once
# =========================================================
import re

def patch(filepath, replacements, also_add_import=True, fix_directionality=True):
    with open(filepath, 'r', encoding='utf-8') as f:
        code = f.read()

    # Add import if missing
    if also_add_import and 'app_localizations.dart' not in code:
        # Insert after the last shoofha import
        code = re.sub(
            r"(import 'package:shoofha/[^']+';(\r?\n)(?!import 'package:shoofha/))",
            r"\1import 'package:shoofha/core/localization/app_localizations.dart';\2",
            code, count=1
        )

    # Fix Directionality
    if fix_directionality:
        code = code.replace(
            'textDirection: TextDirection.rtl,',
            'textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,'
        )

    for ar, key in replacements.items():
        # Replace bare Arabic string literals
        code = code.replace(f"'{ar}'", f"'__LOC_{key}__'")

    # Replace placeholder with proper loc call
    # But we can't use AppLocalizations inside non-build methods (like _valEmail)
    # So we just keep them as keys and resolve them in the UI layer via `tr()`
    # Actually these are already replaced with key strings — they'll be resolved
    # at runtime by the `tr()` method.
    # However, for Text() widgets the call needs to be AppLocalizations.of(context).tr('key')
    # We can't do that at this stage automatically without parsing AST.
    # Instead: convert 'key' strings back to clean keys (without prefix) and mark them
    code = code.replace("'__LOC_", "'").replace("__'", "'")

    with open(filepath, 'w', encoding='utf-8') as f:
        f.write(code)
    print(f'  Patched: {filepath}')


# ── 1. Cart Screen ────────────────────────────────────────────
print('\n[1] cart_screen.dart')
patch(
    'lib/features/cart/presentation/screens/cart_screen.dart',
    {
        'السلة': 'cart',
        'سلتك فاضية حالياً': 'cart_empty',
        'ابدأ باستكشاف المتاجر والمنتجات وأضف ما يعجبك إلى السلة.': 'cart_empty_subtitle',
        'ابدأ التسوق': 'start_shopping',
        'استكشاف الريلز': 'explore_reels',
        'إتمام الشراء': 'checkout_cta',
        'تراجع': 'undo',
    }
)
# Fix dynamic string: 'تم حذف ${removedProduct.name}'
with open('lib/features/cart/presentation/screens/cart_screen.dart', 'r', encoding='utf-8') as f:
    code = f.read()
code = code.replace(
    "message: 'تم حذف ${removedProduct.name}',",
    "message: '${AppLocalizations.of(context).tr('item_removed')}: ${removedProduct.name}',"
)
code = code.replace(
    "actionLabel: 'تراجع',",
    "actionLabel: AppLocalizations.of(context).tr('undo'),"
)
# price label
code = code.replace(
    "'${product.price.toStringAsFixed(2)} د.أ للقطعة'",
    "'${product.price.toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency_per_unit')}'"
)
code = code.replace(
    "'${item.totalPrice.toStringAsFixed(2)} د.أ'",
    "'${item.totalPrice.toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency')}'"
)
code = code.replace(
    "'${cartState.total.toStringAsFixed(2)} د.أ'",
    "'${cartState.total.toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency')}'"
)
# Fix Text widgets: 'السلة' -> AppLocalizations...
code = code.replace(
    "Text(\n                        'cart',",
    "Text(\n                        AppLocalizations.of(context).tr('cart'),"
)
code = code.replace(
    "Text(\n            'cart_empty',",
    "Text(\n            AppLocalizations.of(context).tr('cart_empty'),"
)
code = code.replace(
    "Text(\n            'cart_empty_subtitle',",
    "Text(\n            AppLocalizations.of(context).tr('cart_empty_subtitle'),"
)
code = code.replace(
    "child: Text(\n                  'start_shopping',",
    "child: Text(\n                  AppLocalizations.of(context).tr('start_shopping'),"
)
code = code.replace(
    "child: Text(\n              'explore_reels',",
    "child: Text(\n              AppLocalizations.of(context).tr('explore_reels'),"
)
code = code.replace(
    "Text(\n                    'checkout_cta',",
    "Text(\n                    AppLocalizations.of(context).tr('checkout_cta'),"
)
code = code.replace(
    "Text(\n                      'undo',",
    "Text(\n                      AppLocalizations.of(context).tr('undo'),"
)
with open('lib/features/cart/presentation/screens/cart_screen.dart', 'w', encoding='utf-8') as f:
    f.write(code)

print('Done cart_screen!')
