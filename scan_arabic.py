import re, json

def find_hardcoded_arabic(filepath):
    with open(filepath, 'r', encoding='utf-8') as f:
        code = f.read()
    # Match Arabic text inside single-quote strings
    arabic_range = '\u0600-\u06FF'
    pattern = r"'([^']*[" + arabic_range + r"]+[^']*)'"
    matches = list(set(re.findall(pattern, code)))
    return matches

files = [
    'lib/features/cart/presentation/screens/cart_screen.dart',
    'lib/features/commerce/presentation/screens/checkout_screen.dart',
    'lib/features/profile/presentation/screens/profile_screen.dart',
    'lib/features/settings/presentation/screens/settings_screen.dart',
    'lib/features/merchant/presentation/screens/merchant_dashboard_screen.dart',
    'lib/features/merchant/presentation/screens/add_product_screen.dart',
    'lib/features/home/presentation/screens/home_screen.dart',
]

all_results = {}
for fn in files:
    try:
        results = find_hardcoded_arabic(fn)
        fname = fn.split('/')[-1]
        all_results[fname] = results
        print(f'{fname}: {len(results)} Arabic strings')
    except FileNotFoundError:
        print(f'NOT FOUND: {fn}')

with open('scan_results.json', 'w', encoding='utf-8') as f:
    json.dump(all_results, f, ensure_ascii=False, indent=2)

print('Done!')
