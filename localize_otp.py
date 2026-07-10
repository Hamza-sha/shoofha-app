import sys

with open('lib/features/auth/presentation/screens/otp_screen.dart', 'r', encoding='utf-8') as f:
    code = f.read()

# Imports
if 'app_localizations.dart' not in code:
    code = code.replace(
        'import \'package:shoofha/features/auth/application/auth_notifier.dart\';',
        'import \'package:shoofha/features/auth/application/auth_notifier.dart\';\nimport \'package:shoofha/core/localization/app_localizations.dart\';'
    )

# Replacements
replacements = {
    "'لا يوجد بريد أو رقم لإرسال الرمز'": "'no_email_phone_for_otp'",
    "'فشل إرسال الرمز — تأكد من اتصالك'": "'otp_send_failed'",
    "'رقم الهاتف غير صحيح — مثال: 0778123456'": "'invalid_phone_format'",
    "'فشل التحقق من رقم الهاتف'": "'phone_verification_failed'",
    "'فشل إرسال رمز التحقق — تأكد من رقم الهاتف'": "'otp_send_failed_phone'",
    "'تم إرسال رمز جديد'": "'new_otp_sent'",
    "'أدخل الرمز كامل'": "'enter_full_otp'",
    "'لم يتم إرسال رمز التحقق بعد'": "'otp_not_sent_yet'",
    "'غلط'": "'wrong'",
    "'رمز التحقق غلط'": "'wrong_otp'",
    "'انتهت صلاحية الرمز — أعد الإرسال'": "'otp_expired'",
    "'حدث خطأ، حاول مرة ثانية'": "'general_error_retry'",
}

for ar, key in replacements.items():
    code = code.replace(ar, key)

code = code.replace('''Text(_error!),''', '''Text(AppLocalizations.of(context).tr(_error!)),''')
code = code.replace('''content: Text('new_otp_sent')''', '''content: Text(AppLocalizations.of(context).tr('new_otp_sent'))''')

# Hardcoded UI strings
code = code.replace('''const Text(
                              'التحقق من الرمز',''', '''Text(
                              AppLocalizations.of(context).tr('verify_otp_title'),''')
code = code.replace('''const Text(
                                  'تم إرسال الرمز على بريدك الإلكتروني',''', '''Text(
                                  AppLocalizations.of(context).tr('otp_sent_to_email'),''')
code = code.replace('''const Text(
                                  'تم إرسال الرمز على رقم هاتفك',''', '''Text(
                                  AppLocalizations.of(context).tr('otp_sent_to_phone'),''')
code = code.replace('''const Text(
                              'أدخل الرمز المكون من 6 أرقام اللي وصلك',''', '''Text(
                              AppLocalizations.of(context).tr('enter_6_digit_otp'),''')
code = code.replace('''const Text(
                                'تحقق',''', '''Text(
                                AppLocalizations.of(context).tr('verify_button'),''')

code = code.replace('''Text(
                            _seconds > 0
                                ? 'إعادة إرسال الرمز ($_seconds)'
                                : 'إعادة إرسال الرمز',''', '''Text(
                            _seconds > 0
                                ? '${AppLocalizations.of(context).tr('resend_otp')} ($_seconds)'
                                : AppLocalizations.of(context).tr('resend_otp'),''')

code = code.replace('''Directionality(
      textDirection: TextDirection.rtl,''', '''Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,''')

with open('lib/features/auth/presentation/screens/otp_screen.dart', 'w', encoding='utf-8') as f:
    f.write(code)

print('OTP screen updated!')
