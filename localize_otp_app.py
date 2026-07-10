import sys

with open('lib/core/localization/app_localizations.dart', 'r', encoding='utf-8') as f:
    code = f.read()

en_keys = '''      // OTP Screen
      'no_email_phone_for_otp': 'No email or phone to send OTP',
      'otp_send_failed': 'Failed to send OTP — check your connection',
      'invalid_phone_format': 'Invalid phone number format — example: 0778123456',
      'phone_verification_failed': 'Phone verification failed',
      'otp_send_failed_phone': 'Failed to send verification code — check your phone number',
      'new_otp_sent': 'New code sent',
      'enter_full_otp': 'Enter full code',
      'otp_not_sent_yet': 'Verification code not sent yet',
      'wrong': 'Wrong',
      'wrong_otp': 'Wrong verification code',
      'otp_expired': 'Code expired — resend',
      'verify_otp_title': 'Verify Code',
      'otp_sent_to_email': 'Code sent to your email',
      'otp_sent_to_phone': 'Code sent to your phone',
      'enter_6_digit_otp': 'Enter the 6-digit code you received',
      'verify_button': 'Verify',
      'resend_otp': 'Resend Code',
'''

ar_keys = '''      // OTP Screen
      'no_email_phone_for_otp': 'لا يوجد بريد أو رقم لإرسال الرمز',
      'otp_send_failed': 'فشل إرسال الرمز — تأكد من اتصالك',
      'invalid_phone_format': 'رقم الهاتف غير صحيح — مثال: 0778123456',
      'phone_verification_failed': 'فشل التحقق من رقم الهاتف',
      'otp_send_failed_phone': 'فشل إرسال رمز التحقق — تأكد من رقم الهاتف',
      'new_otp_sent': 'تم إرسال رمز جديد',
      'enter_full_otp': 'أدخل الرمز كامل',
      'otp_not_sent_yet': 'لم يتم إرسال رمز التحقق بعد',
      'wrong': 'غلط',
      'wrong_otp': 'رمز التحقق غلط',
      'otp_expired': 'انتهت صلاحية الرمز — أعد الإرسال',
      'verify_otp_title': 'التحقق من الرمز',
      'otp_sent_to_email': 'تم إرسال الرمز على بريدك الإلكتروني',
      'otp_sent_to_phone': 'تم إرسال الرمز على رقم هاتفك',
      'enter_6_digit_otp': 'أدخل الرمز المكون من 6 أرقام اللي وصلك',
      'verify_button': 'تحقق',
      'resend_otp': 'إعادة إرسال الرمز',
'''

code = code.replace('''    'en': {''', f'''    'en': {{\n{en_keys}''', 1)
code = code.replace('''    'ar': {''', f'''    'ar': {{\n{ar_keys}''', 1)

with open('lib/core/localization/app_localizations.dart', 'w', encoding='utf-8') as f:
    f.write(code)

print('app_localizations updated with OTP strings!')
