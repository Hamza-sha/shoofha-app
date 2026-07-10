with open('lib/core/localization/app_localizations.dart', 'r', encoding='utf-8') as f:
    code = f.read()

en_add = "      'complaints_empty_subtitle': 'We hope your experience is wonderful! Click \"New Complaint\" if you need help.',\n"
ar_add = "      'complaints_empty_subtitle': 'نتمنى أن تكون تجربتك رائعة! اضغط \"شكوى جديدة\" إذا احتجت للمساعدة.',\n"

code = code.replace("      'error': 'Error occurred',\n", "      'error': 'Error occurred',\n" + en_add, 1)
code = code.replace("      'error': 'حدث خطأ',\n", "      'error': 'حدث خطأ',\n" + ar_add, 1)

with open('lib/core/localization/app_localizations.dart', 'w', encoding='utf-8') as f:
    f.write(code)

print('Added complaints_empty_subtitle key')
