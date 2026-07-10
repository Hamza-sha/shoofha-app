import 'package:flutter/material.dart';

/// محرك بحث ذكي للإكسبلور — يدعم المترادفات والتصنيفات والبحث التقريبي
class SmartSearchEngine {
  SmartSearchEngine._();

  /// قاموس المترادفات الذكي — كل كلمة وعندها بدائل
  static const Map<String, List<String>> _synonyms = {
    // أثاث ومفروشات
    'كنب': [
      'كنبة',
      'كنبات',
      'صوفا',
      'sofa',
      'couch',
      'أثاث',
      'جلسة',
      'جلسات',
      'قعدة',
      'مجلس',
    ],
    'كنبة': ['كنب', 'صوفا', 'sofa', 'couch', 'أثاث', 'جلسة'],
    'صوفا': ['كنب', 'كنبة', 'sofa', 'couch', 'أثاث'],
    'طاولة': ['طاولات', 'table', 'مكتب', 'desk', 'أثاث'],
    'سرير': ['سراير', 'bed', 'تخت', 'أثاث', 'نوم'],
    'خزانة': ['خزاين', 'خزائن', 'closet', 'wardrobe', 'دولاب'],
    'أثاث': ['furniture', 'كنب', 'طاولة', 'سرير', 'خزانة', 'ديكور', 'مفروشات'],
    'مفروشات': ['أثاث', 'furniture', 'كنب', 'سرير'],
    'ديكور': ['ديكورات', 'decor', 'تزيين', 'أثاث', 'زينة'],

    // عطور وجمال
    'عطر': ['عطور', 'perfume', 'fragrance', 'كولونيا', 'بخور', 'ريحة'],
    'عطور': ['عطر', 'perfume', 'fragrance', 'كولونيا', 'بخور'],
    'مكياج': ['ميكب', 'makeup', 'cosmetics', 'جمال', 'تجميل'],
    'جمال': ['عناية', 'skincare', 'beauty', 'مكياج', 'بشرة'],
    'بشرة': ['skincare', 'عناية', 'جمال', 'كريم', 'سيروم'],
    'شعر': ['hair', 'شامبو', 'بلسم', 'عناية بالشعر', 'تصفيف'],

    // إلكترونيات
    'الكترونيات': ['تقنية', 'electronics', 'tech', 'أجهزة'],
    'تقنية': ['الكترونيات', 'electronics', 'tech', 'أجهزة'],
    'جوال': [
      'موبايل',
      'هاتف',
      'phone',
      'mobile',
      'سمارت فون',
      'آيفون',
      'سامسونج',
    ],
    'لابتوب': ['laptop', 'كمبيوتر', 'حاسوب', 'ماك بوك'],
    'سماعات': ['headphones', 'earbuds', 'ايربودز', 'سماعة'],
    'شاحن': ['شواحن', 'charger', 'باور بانك'],

    // أكل ومطاعم
    'قهوة': ['كافيه', 'coffee', 'لاتيه', 'كابتشينو', 'اسبريسو', 'مقهى'],
    'كافيه': ['قهوة', 'coffee', 'لاتيه', 'كابتشينو', 'مقهى'],
    'مطاعم': ['restaurant', 'food', 'أكل', 'مطعم'],
    'بيتزا': ['pizza', 'pizzeria', 'pizza house', 'بيتزا هت'],
    'برجر': ['burger', 'همبرغر', 'ماكدونالدز'],
    'حلويات': ['sweets', 'dessert', 'كيك', 'حلى', 'شوكولاتة'],
    'شاورما': ['شاورمة', 'shawarma', 'سندويش'],

    // ملابس وأزياء
    'ملابس': ['موضة', 'أزياء', 'fashion', 'ثياب', 'لبس'],
    'موضة': ['ملابس', 'أزياء', 'fashion', 'ستايل'],
    'فساتين': ['فستان', 'dress', 'سهرة', 'عرس'],
    'أحذية': ['شوز', 'shoes', 'حذاء', 'نعال', 'بوت'],
    'شوز': ['أحذية', 'shoes', 'حذاء', 'سنيكرز', 'sneakers'],
    'شنط': ['شنطة', 'bags', 'حقيبة', 'حقائب', 'باق'],
    'ساعات': ['ساعة', 'watch', 'watches'],
    'نظارات': ['نظارة', 'glasses', 'sunglasses', 'شمسية'],

    // هدايا
    'هدايا': ['gift', 'gifts', 'مناسبات', 'بوكس', 'هدية'],
    'هدية': ['هدايا', 'gift', 'بوكس'],

    // رياضة
    'رياضة': ['gym', 'نادي', 'تمارين', 'فيتنس', 'sport'],
    'جيم': ['gym', 'نادي رياضي', 'رياضة', 'فيتنس'],

    // خدمات
    'صيانة': ['تصليح', 'repair', 'maintenance'],
    'تنظيف': ['cleaning', 'غسيل'],
    'توصيل': ['delivery', 'شحن'],

    // تعليم وتدريب
    'تعليم': ['education', 'دورات', 'كتب', 'تدريب', 'أونلاين', 'تعلم'],
    'دورات': ['courses', 'تعليم', 'تدريب', 'ورش عمل'],
    'كتب': ['books', 'قراءة', 'مكتبة', 'تعليم'],
    'لغات': ['languages', 'إنجليزي', 'عربي', 'تعليم'],

    // صحة وطب
    'صحة': ['health', 'طب', 'عيادة', 'صيدلية', 'دكتور'],
    'طب': ['صحة', 'medical', 'عيادة', 'مستشفى', 'دكتور'],
    'صيدلية': ['pharmacy', 'أدوية', 'صحة', 'صيدليات'],
    'عيادة': ['clinic', 'دكتور', 'طب', 'صحة', 'عيادات'],
    'تغذية': ['nutrition', 'دايت', 'صحة', 'حمية'],

    // سياحة وسفر
    'سياحة': ['tourism', 'سفر', 'رحلات', 'فنادق', 'travel'],
    'سفر': ['travel', 'سياحة', 'رحلات', 'طيران', 'فنادق'],
    'فنادق': ['hotels', 'سياحة', 'حجز', 'إقامة'],
    'رحلات': ['trips', 'سياحة', 'سفر', 'جولات'],
    'طيران': ['flights', 'تذاكر', 'سفر', 'مطار'],

    // سيارات ومركبات
    'سيارات': ['cars', 'automotive', 'مركبات', 'قطع غيار', 'صيانة سيارات'],
    'قطع غيار': ['spare parts', 'سيارات', 'صيانة'],
    'تأمين': ['insurance', 'سيارات', 'تأمين سيارات'],

    // أطفال وأمومة
    'أطفال': ['kids', 'أمومة', 'ألعاب أطفال', 'ملابس أطفال', 'حضانة'],
    'أمومة': ['motherhood', 'أطفال', 'حمل', 'رضاعة'],
    'حضانة': ['nursery', 'أطفال', 'حضانات', 'تعليم أطفال'],
    'ألعاب': ['toys', 'أطفال', 'games'],

    // عقارات
    'عقارات': ['real estate', 'شقق', 'فلل', 'أراضي', 'إيجار'],
    'شقق': ['apartments', 'عقارات', 'إيجار', 'سكن'],
    'فلل': ['villas', 'عقارات', 'سكن'],
    'إيجار': ['rent', 'عقارات', 'شقق', 'سكن'],

    // حيوانات أليفة
    'حيوانات': ['pets', 'حيوانات أليفة', 'قطط', 'كلاب'],
    'قطط': ['cats', 'حيوانات', 'حيوانات أليفة'],
    'كلاب': ['dogs', 'حيوانات', 'حيوانات أليفة'],
    'بيطري': ['vet', 'veterinary', 'حيوانات', 'عيادة بيطرية'],

    // خدمات رقمية
    'برمجة': ['programming', 'coding', 'تطوير', 'مواقع', 'تطبيقات'],
    'تصميم جرافيك': ['graphic design', 'تصميم', 'لوجو', 'شعار'],
    'تسويق رقمي': ['digital marketing', 'سوشيال ميديا', 'إعلانات', 'تسويق'],
    'استشارات': ['consulting', 'استشاري', 'نصائح'],
  };

  /// توسيع كلمة البحث بكل المترادفات
  static List<String> expandQuery(String query) {
    final base = query
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), ' ')
        .split(RegExp(r'\s+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final out = <String>{...base};

    for (final token in base) {
      // 1. مطابقة مباشرة
      final directMatch = _synonyms[token];
      if (directMatch != null) {
        out.addAll(directMatch);
        continue;
      }

      // 2. بحث جزئي — لو الكلمة جزء من مفتاح أو العكس
      for (final entry in _synonyms.entries) {
        if (entry.key.contains(token) || token.contains(entry.key)) {
          out.add(entry.key);
          out.addAll(entry.value);
        }
        // أو لو الكلمة موجودة ضمن القيم
        if (entry.value.any((v) => v.contains(token) || token.contains(v))) {
          out.add(entry.key);
          out.addAll(entry.value);
        }
      }

      // 3. إضافة الجمع التلقائي
      if (!token.endsWith('ات') && token.length >= 2) {
        out.add('$tokenات');
      }
      if (token.endsWith('ات') && token.length > 3) {
        out.add(token.substring(0, token.length - 2));
      }
    }

    return out.take(20).toList();
  }

  /// فحص تطابق ذكي — يدعم التطابق الجزئي
  static bool smartMatch(String haystack, List<String> tokens) {
    if (tokens.isEmpty) return true;
    final h = haystack.toLowerCase();
    return tokens.any((t) => h.contains(t));
  }

  /// تسجيل أيقونة حسب نوع البحث
  static IconData iconForQuery(String query) {
    final q = query.toLowerCase();

    // أثاث
    if (_matchesAny(q, [
      'كنب',
      'صوفا',
      'أثاث',
      'مفروشات',
      'سرير',
      'طاولة',
      'خزانة',
      'ديكور',
    ])) {
      return const IconData(0xe064, fontFamily: 'MaterialIcons'); // chair
    }
    // عطور
    if (_matchesAny(q, ['عطر', 'عطور', 'perfume', 'بخور', 'كولونيا'])) {
      return const IconData(
        0xef39,
        fontFamily: 'MaterialIcons',
      ); // local_florist
    }
    // أكل
    if (_matchesAny(q, ['بيتزا', 'pizza', 'مطعم', 'مطاعم', 'برجر', 'شاورما'])) {
      return const IconData(0xeee7, fontFamily: 'MaterialIcons'); // restaurant
    }
    // قهوة
    if (_matchesAny(q, ['قهوة', 'كافيه', 'coffee', 'لاتيه'])) {
      return const IconData(0xefef, fontFamily: 'MaterialIcons'); // coffee
    }
    // إلكترونيات
    if (_matchesAny(q, [
      'الكترون',
      'تقنية',
      'tech',
      'جوال',
      'لابتوب',
      'سماعات',
    ])) {
      return const IconData(0xe1b1, fontFamily: 'MaterialIcons'); // devices
    }
    // هدايا
    if (_matchesAny(q, ['هدايا', 'هدية', 'gift', 'بوكس'])) {
      return const IconData(
        0xe8f6,
        fontFamily: 'MaterialIcons',
      ); // card_giftcard
    }
    // مكياج
    if (_matchesAny(q, ['مكياج', 'makeup', 'beauty', 'جمال', 'بشرة'])) {
      return const IconData(0xe3ae, fontFamily: 'MaterialIcons'); // brush
    }
    // ملابس
    if (_matchesAny(q, ['ملابس', 'موضة', 'fashion', 'فساتين', 'أزياء'])) {
      return const IconData(0xea4c, fontFamily: 'MaterialIcons'); // checkroom
    }
    // أحذية
    if (_matchesAny(q, ['شوز', 'أحذية', 'shoes', 'حذاء'])) {
      return const IconData(
        0xe574,
        fontFamily: 'MaterialIcons',
      ); // directions_walk
    }
    // رياضة
    if (_matchesAny(q, ['رياضة', 'جيم', 'gym', 'فيتنس'])) {
      return const IconData(
        0xeb43,
        fontFamily: 'MaterialIcons',
      ); // fitness_center
    }
    // تعليم
    if (_matchesAny(q, ['تعليم', 'دورات', 'كتب', 'تدريب', 'لغات'])) {
      return const IconData(0xee44, fontFamily: 'MaterialIcons'); // school
    }
    // صحة
    if (_matchesAny(q, ['صحة', 'طب', 'صيدلية', 'عيادة', 'دكتور'])) {
      return const IconData(0xef3f, fontFamily: 'MaterialIcons'); // local_hospital
    }
    // سياحة
    if (_matchesAny(q, ['سياحة', 'سفر', 'فنادق', 'رحلات', 'طيران'])) {
      return const IconData(0xeaa1, fontFamily: 'MaterialIcons'); // flight
    }
    // خدمات
    if (_matchesAny(q, ['خدمات', 'صيانة', 'تنظيف', 'نقل', 'توصيل'])) {
      return const IconData(0xe19e, fontFamily: 'MaterialIcons'); // build
    }
    // سيارات
    if (_matchesAny(q, ['سيارات', 'مركبات', 'قطع غيار', 'تأمين'])) {
      return const IconData(0xe1d7, fontFamily: 'MaterialIcons'); // directions_car
    }
    // أطفال
    if (_matchesAny(q, ['أطفال', 'أمومة', 'حضانة', 'ألعاب'])) {
      return const IconData(0xe10a, fontFamily: 'MaterialIcons'); // child_care
    }
    // عقارات
    if (_matchesAny(q, ['عقارات', 'شقق', 'فلل', 'إيجار', 'أراضي'])) {
      return const IconData(0xe060, fontFamily: 'MaterialIcons'); // apartment
    }
    // حيوانات
    if (_matchesAny(q, ['حيوانات', 'قطط', 'كلاب', 'بيطري', 'pets'])) {
      return const IconData(0xebd8, fontFamily: 'MaterialIcons'); // pets
    }
    // خدمات رقمية
    if (_matchesAny(q, ['برمجة', 'تصميم جرافيك', 'تسويق رقمي', 'رقمية'])) {
      return const IconData(0xe2af, fontFamily: 'MaterialIcons'); // computer
    }

    return const IconData(0xe8b6, fontFamily: 'MaterialIcons'); // search
  }

  static bool _matchesAny(String text, List<String> keywords) {
    return keywords.any((k) => text.contains(k));
  }

  /// اقتراحات البحث الذكية
  static const List<String> defaultSuggestions = [
    'كنب',
    'عطور',
    'مكياج',
    'قهوة',
    'بيتزا',
    'ملابس',
    'أحذية',
    'الكترونيات',
    'هدايا',
    'مطاعم',
    'ديكور',
    'شنط',
    'دورات',
    'صيدلية',
    'فنادق',
    'سيارات',
    'عقارات',
    'حيوانات',
    'برمجة',
    'أطفال',
  ];
}
