#!/usr/bin/env python3
"""
Shoofha Merchant Pitch Deck — Professional Arabic RTL PDF Generator.
Creates a visually compelling 8-page pitch targeting store owners.
"""

import os
import arabic_reshaper
from bidi.algorithm import get_display
from reportlab.lib.pagesizes import A4
from reportlab.lib.colors import HexColor, white, Color
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont

# ───────────────────────── Brand Palette ─────────────────────────
NAVY   = HexColor('#1B2757')
TEAL   = HexColor('#3DB0A6')
PURPLE = HexColor('#8C3FAF')
ORANGE = HexColor('#F5A623')

BG_LIGHT      = HexColor('#F8F9FC')
CARD_WHITE    = HexColor('#FFFFFF')
BORDER_GRAY   = HexColor('#E5E7EB')
MUTED_TEXT    = HexColor('#6B7280')
DARK_TEXT     = HexColor('#1B2757')
SUCCESS_GREEN = HexColor('#10B981')
DANGER_RED    = HexColor('#EF4444')

TINT_TEAL   = HexColor('#E6F7F5')
TINT_PURPLE = HexColor('#F3E8FF')
TINT_ORANGE = HexColor('#FEF3E2')
TINT_NAVY   = HexColor('#E8EBF5')
TINT_RED    = HexColor('#FEE8E8')

W, H = A4  # 595.27 x 841.89

# ───────────────────────── Arabic shaping ─────────────────────────
def ar(text: str) -> str:
    """Reshape Arabic text and apply bidi algorithm for correct RTL rendering."""
    return get_display(arabic_reshaper.reshape(text))

# ───────────────────────── Font registration ─────────────────────
def register_fonts():
    regular = "C:/Windows/Fonts/tahoma.ttf"
    bold    = "C:/Windows/Fonts/tahomabd.ttf"
    pdfmetrics.registerFont(TTFont('AR', regular))
    pdfmetrics.registerFont(TTFont('AR-Bold', bold))

# ───────────────────────── Drawing helpers ───────────────────────
def draw_bg(c, color=BG_LIGHT):
    c.setFillColor(color)
    c.rect(0, 0, W, H, fill=1, stroke=0)

def rtl_text(c, text, x_right, y, font='AR', size=12, color=DARK_TEXT):
    """Draw Arabic text right-aligned at x_right."""
    c.setFont(font, size)
    c.setFillColor(color)
    c.drawRightString(x_right, y, ar(text))

def center_text(c, text, x_center, y, font='AR', size=12, color=DARK_TEXT):
    c.setFont(font, size)
    c.setFillColor(color)
    c.drawCentredString(x_center, y, ar(text))

def rounded_card(c, x, y, w, h, fill_color=CARD_WHITE, stroke_color=None, radius=12, stroke_width=0):
    c.setFillColor(fill_color)
    if stroke_color:
        c.setStrokeColor(stroke_color)
        c.setLineWidth(stroke_width or 1)
        c.roundRect(x, y, w, h, radius, fill=1, stroke=1)
    else:
        c.roundRect(x, y, w, h, radius, fill=1, stroke=0)

def draw_page_footer(c, page_num, total_pages=8):
    # Bottom color bar
    c.setFillColor(NAVY)
    c.rect(0, 0, W, 18, fill=1, stroke=0)
    # Brand mark left, page number right
    c.setFont('AR-Bold', 8)
    c.setFillColor(white)
    c.drawString(25, 5, "SHOOFHA  •  شوفها")
    c.drawRightString(W - 25, 5, f"{page_num} / {total_pages}")

def draw_page_header_band(c, height=70, color=NAVY):
    """Top brand band."""
    c.setFillColor(color)
    c.rect(0, H - height, W, height, fill=1, stroke=0)

def wrap_rtl(c, text, max_width, font, size):
    """Greedy word-wrap for Arabic text. Returns list of lines."""
    words = text.split(' ')
    lines = []
    current = ''
    for w_ in words:
        test = (current + ' ' + w_).strip() if current else w_
        if pdfmetrics.stringWidth(ar(test), font, size) <= max_width:
            current = test
        else:
            if current:
                lines.append(current)
            current = w_
    if current:
        lines.append(current)
    return lines

def draw_wrapped_rtl(c, text, x_right, y, max_width, font='AR', size=11, color=DARK_TEXT, leading=None):
    leading = leading or (size * 1.6)
    lines = wrap_rtl(c, text, max_width, font, size)
    for line in lines:
        rtl_text(c, line, x_right, y, font=font, size=size, color=color)
        y -= leading
    return y

def draw_bullet_row(c, text, x_right, y, max_width, bullet_color=TEAL, icon='●',
                    font='AR', size=11, color=DARK_TEXT, leading=None):
    """Bullet row with a colored icon on the right side."""
    c.setFont('AR-Bold', size + 1)
    c.setFillColor(bullet_color)
    c.drawRightString(x_right, y, icon)
    # Text is drawn left of the bullet
    lines = wrap_rtl(c, text, max_width - 18, font, size)
    leading = leading or (size * 1.55)
    for i, line in enumerate(lines):
        rtl_text(c, line, x_right - 16, y - (i * leading), font=font, size=size, color=color)
    return y - (len(lines) * leading) - 4

def gradient_band(c, x, y, w, h, c1, c2, steps=40):
    """Fake horizontal gradient via thin stripes."""
    for i in range(steps):
        t = i / (steps - 1)
        r = c1.red   + (c2.red   - c1.red)   * t
        g = c1.green + (c2.green - c1.green) * t
        b = c1.blue  + (c2.blue  - c1.blue)  * t
        c.setFillColor(Color(r, g, b))
        c.rect(x + (w * i / steps), y, (w / steps) + 0.6, h, fill=1, stroke=0)

# ═════════════════════════════════════════════════════════════════
#                              PAGE 1
# ═════════════════════════════════════════════════════════════════
def page_cover(c):
    draw_bg(c, NAVY)

    # Decorative circles
    c.setFillColor(TEAL)
    c.circle(W - 40, H - 60, 120, fill=1, stroke=0)
    c.setFillColor(PURPLE)
    c.circle(30, 120, 160, fill=1, stroke=0)
    c.setFillColor(ORANGE)
    c.circle(W - 80, 100, 55, fill=1, stroke=0)

    # Semi-transparent overlay to soften
    c.setFillColor(Color(0.106, 0.153, 0.341, alpha=0.82))
    c.rect(0, 0, W, H, fill=1, stroke=0)

    # Brand logo placeholder (circular)
    logo_cx, logo_cy = W / 2, H - 200
    c.setFillColor(TEAL)
    c.circle(logo_cx, logo_cy, 55, fill=1, stroke=0)
    c.setFillColor(white)
    c.circle(logo_cx, logo_cy, 48, fill=1, stroke=0)
    center_text(c, "شوفها", logo_cx, logo_cy - 14, font='AR-Bold', size=40, color=NAVY)

    # Main App name (English transliteration)
    c.setFont('AR-Bold', 48)
    c.setFillColor(white)
    c.drawCentredString(W / 2, H - 300, "SHOOFHA")

    # Divider
    c.setStrokeColor(ORANGE)
    c.setLineWidth(3)
    c.line(W / 2 - 60, H - 320, W / 2 + 60, H - 320)

    # Tagline
    center_text(c, "منصة التجارة الذكية", W / 2, H - 360, font='AR-Bold', size=26, color=white)
    center_text(c, "وصّل لزبائنك بأقل تكلفة", W / 2, H - 395, font='AR-Bold', size=22, color=ORANGE)

    # Subtitle
    center_text(c, "دليلك لزيادة مبيعاتك وتقليل مصاريف التسويق", W / 2, H - 445,
                font='AR', size=15, color=HexColor('#B8C4E0'))

    # CTA Badge
    badge_w, badge_h = 280, 50
    bx = (W - badge_w) / 2
    by = H - 540
    rounded_card(c, bx, by, badge_w, badge_h, fill_color=ORANGE, radius=25)
    center_text(c, "عرض تقديمي لأصحاب المتاجر", W / 2, by + 17, font='AR-Bold', size=14, color=NAVY)

    # Footer strip
    gradient_band(c, 0, 60, W, 8, TEAL, PURPLE)
    center_text(c, "2026 © Shoofha — All Rights Reserved", W / 2, 35,
                font='AR', size=9, color=HexColor('#B8C4E0'))

    c.showPage()

# ═════════════════════════════════════════════════════════════════
#                              PAGE 2 - المشكلة
# ═════════════════════════════════════════════════════════════════
def page_problem(c):
    draw_bg(c, BG_LIGHT)
    draw_page_header_band(c, height=80, color=DANGER_RED)

    # Title
    rtl_text(c, "المشكلة", W - 40, H - 35, font='AR-Bold', size=11, color=HexColor('#FFE8E8'))
    rtl_text(c, "هل تعبت من مصاريف الإعلانات؟", W - 40, H - 60,
             font='AR-Bold', size=24, color=white)

    # Intro
    rtl_text(c, "مشاكل كل تاجر بيصرف على الإعلانات ومش شايف نتيجة:", W - 40, H - 115,
             font='AR-Bold', size=14, color=NAVY)

    pains = [
        ("💰", "إعلانات السوشال ميديا مكلفة (فيسبوك، انستغرام، تيك توك) — المتوسط 500-2000 دينار شهرياً"),
        ("🎯", "الوصول للجمهور المستهدف صعب — إعلانك يوصل لناس مش مهتمة"),
        ("❓", "ما في ضمان إنو الإعلان يجيب زبائن فعليين"),
        ("⏰", "إدارة حسابات السوشال ميديا تاخد وقت وجهد كبير"),
        ("📈", "المنافسة على الإعلانات بتزيد التكلفة كل يوم"),
    ]

    y = H - 155
    card_w = W - 80
    for emoji, pain in pains:
        card_h = 78
        # Card
        rounded_card(c, 40, y - card_h, card_w, card_h,
                     fill_color=CARD_WHITE, stroke_color=BORDER_GRAY, stroke_width=1, radius=10)
        # Red accent bar on right
        c.setFillColor(DANGER_RED)
        c.roundRect(W - 48, y - card_h, 8, card_h, 4, fill=1, stroke=0)

        # Emoji box on right
        c.setFillColor(TINT_RED)
        c.roundRect(W - 105, y - 58, 45, 45, 8, fill=1, stroke=0)
        c.setFont('AR-Bold', 22)
        c.setFillColor(DANGER_RED)
        c.drawCentredString(W - 82, y - 47, emoji if emoji.isascii() else "!")

        # Text
        draw_wrapped_rtl(c, pain, W - 115, y - 28, card_w - 100,
                         font='AR-Bold', size=12, color=NAVY, leading=16)
        y -= (card_h + 12)

    # Bottom summary strip
    rounded_card(c, 40, 70, W - 80, 55, fill_color=NAVY, radius=12)
    rtl_text(c, "⚠️  النتيجة: مصاريف كبيرة ومبيعات متذبذبة", W - 60, 100,
             font='AR-Bold', size=15, color=ORANGE)
    rtl_text(c, "لازم طريقة أذكى للوصول للزبائن بتكلفة أقل", W - 60, 82,
             font='AR', size=11, color=white)

    draw_page_footer(c, 2)
    c.showPage()

# ═════════════════════════════════════════════════════════════════
#                              PAGE 3 - الحل
# ═════════════════════════════════════════════════════════════════
def page_solution(c):
    draw_bg(c, BG_LIGHT)
    draw_page_header_band(c, height=80, color=TEAL)

    rtl_text(c, "الحل", W - 40, H - 35, font='AR-Bold', size=11, color=TINT_TEAL)
    rtl_text(c, "شوفها — الحل الذكي لمتجرك", W - 40, H - 60,
             font='AR-Bold', size=24, color=white)

    # Hero sub-line
    rtl_text(c, "كل اللي تحتاجه كتاجر بتطبيق واحد", W - 40, H - 115,
             font='AR-Bold', size=15, color=TEAL)

    features = [
        ("📱", "تطبيق متكامل يجمع كل زبائنك بمكان واحد", TEAL, TINT_TEAL),
        ("🎬", "ريلز قصيرة تعرض منتجاتك بشكل جذاب — مثل تيك توك بس للتسوق", PURPLE, TINT_PURPLE),
        ("🔍", "نظام بحث ذكي يوصّل الزبون المهتم لمتجرك مباشرة", ORANGE, TINT_ORANGE),
        ("📍", "بحث حسب الموقع — الناس القريبة منك يشوفوك أول", TEAL, TINT_TEAL),
        ("⭐", "تقييمات ومراجعات تبني ثقة الزبائن", PURPLE, TINT_PURPLE),
    ]

    y = H - 155
    card_w = W - 80
    for emoji, feat, accent, tint in features:
        card_h = 72
        rounded_card(c, 40, y - card_h, card_w, card_h,
                     fill_color=CARD_WHITE, stroke_color=BORDER_GRAY, stroke_width=1, radius=10)
        # Accent bar
        c.setFillColor(accent)
        c.roundRect(W - 48, y - card_h, 8, card_h, 4, fill=1, stroke=0)
        # Icon circle
        c.setFillColor(tint)
        c.circle(W - 82, y - 36, 22, fill=1, stroke=0)
        c.setFont('AR-Bold', 20)
        c.setFillColor(accent)
        c.drawCentredString(W - 82, y - 43, emoji if emoji.isascii() else "✓")

        draw_wrapped_rtl(c, feat, W - 115, y - 28, card_w - 100,
                         font='AR-Bold', size=12.5, color=NAVY, leading=16)
        y -= (card_h + 10)

    # Bottom CTA strip
    gradient_band(c, 40, 70, W - 80, 60, TEAL, PURPLE)
    c.setFillColor(white)
    rtl_text(c, "✓  كل هاد بتطبيق واحد — بتكلفة شهرية ثابتة!", W - 60, 100,
             font='AR-Bold', size=15, color=white)
    rtl_text(c, "بدل ما تصرف كل شهر على إعلانات مختلفة", W - 60, 82,
             font='AR', size=11, color=HexColor('#F0F0F0'))

    draw_page_footer(c, 3)
    c.showPage()

# ═════════════════════════════════════════════════════════════════
#                              PAGE 4 - مقارنة التكاليف
# ═════════════════════════════════════════════════════════════════
def page_cost_comparison(c):
    draw_bg(c, BG_LIGHT)
    draw_page_header_band(c, height=80, color=ORANGE)

    rtl_text(c, "مقارنة التكاليف", W - 40, H - 35, font='AR-Bold', size=11, color=HexColor('#FFF3E0'))
    rtl_text(c, "وفّر أكثر من 80% من مصاريف التسويق", W - 40, H - 60,
             font='AR-Bold', size=22, color=white)

    # Current situation header
    rtl_text(c, "ما تصرفه حالياً على التسويق:", W - 40, H - 115,
             font='AR-Bold', size=14, color=DANGER_RED)

    # Comparison table
    rows = [
        ("📘", "إعلانات فيسبوك",        "1500 - 500",  "دينار/شهر",  "وصول غير مضمون"),
        ("📷", "إعلانات انستغرام",      "1000 - 300",  "دينار/شهر",  "جمهور عشوائي"),
        ("🎵", "إعلانات تيك توك",        "1200 - 400",  "دينار/شهر",  "تفاعل بدون شراء"),
        ("🎨", "مصمم سوشال ميديا",       "500 - 200",   "دينار/شهر",  "خدمة ثابتة"),
    ]

    # Table header
    y = H - 140
    c.setFillColor(NAVY)
    c.roundRect(40, y - 30, W - 80, 30, 6, fill=1, stroke=0)
    rtl_text(c, "القناة",          W - 60,  y - 20, font='AR-Bold', size=11, color=white)
    center_text(c, "التكلفة (دينار)", W / 2 + 60, y - 20, font='AR-Bold', size=11, color=white)
    rtl_text(c, "الملاحظات",       W / 2 - 40, y - 20, font='AR-Bold', size=11, color=white)

    y -= 32
    for emoji, name, cost, unit, note in rows:
        card_h = 42
        rounded_card(c, 40, y - card_h, W - 80, card_h,
                     fill_color=CARD_WHITE, stroke_color=BORDER_GRAY, stroke_width=1, radius=6)
        # Channel name right
        c.setFont('AR-Bold', 18); c.setFillColor(DANGER_RED)
        c.drawRightString(W - 55, y - 27, emoji if emoji.isascii() else "•")
        rtl_text(c, name, W - 80, y - 27, font='AR-Bold', size=12, color=NAVY)
        # Cost center
        rtl_text(c, cost, W / 2 + 90, y - 22, font='AR-Bold', size=14, color=DANGER_RED)
        rtl_text(c, unit, W / 2 + 90, y - 35, font='AR', size=9, color=MUTED_TEXT)
        # Note left
        rtl_text(c, note, W / 2 - 40, y - 27, font='AR', size=11, color=MUTED_TEXT)
        y -= (card_h + 5)

    # Total row
    rounded_card(c, 40, y - 45, W - 80, 45, fill_color=TINT_RED,
                 stroke_color=DANGER_RED, stroke_width=1.5, radius=8)
    rtl_text(c, "💥  المجموع", W - 60, y - 30, font='AR-Bold', size=14, color=DANGER_RED)
    rtl_text(c, "4200 - 1400 دينار/شهر", W / 2 + 90, y - 28, font='AR-Bold', size=16, color=DANGER_RED)
    rtl_text(c, "تكلفة بدون ضمان", W / 2 - 40, y - 28, font='AR-Bold', size=11, color=DANGER_RED)
    y -= 60

    # VS divider
    c.setFillColor(NAVY)
    c.circle(W / 2, y - 15, 20, fill=1, stroke=0)
    c.setFont('AR-Bold', 12); c.setFillColor(ORANGE)
    c.drawCentredString(W / 2, y - 19, "VS")
    y -= 38

    # Shoofha card
    gradient_band(c, 40, y - 75, W - 80, 75, TEAL, PURPLE)
    # Inner white padding look
    c.setStrokeColor(white); c.setLineWidth(2)
    c.roundRect(40, y - 75, W - 80, 75, 8, fill=0, stroke=0)

    rtl_text(c, "✓  شوفها", W - 60, y - 25, font='AR-Bold', size=16, color=white)
    rtl_text(c, "اشتراك شهري بسيط يبدأ من  29  دينار فقط!", W - 60, y - 48,
             font='AR-Bold', size=14, color=white)
    # Savings badge
    c.setFillColor(ORANGE)
    c.roundRect(55, y - 70, 110, 22, 11, fill=1, stroke=0)
    c.setFont('AR-Bold', 12); c.setFillColor(NAVY)
    c.drawCentredString(110, y - 63, ar("توفير +80%"))

    draw_page_footer(c, 4)
    c.showPage()

# ═════════════════════════════════════════════════════════════════
#                           PAGE 5 - التصنيفات
# ═════════════════════════════════════════════════════════════════
def page_categories(c):
    draw_bg(c, BG_LIGHT)
    draw_page_header_band(c, height=80, color=PURPLE)

    rtl_text(c, "المميزات حسب التصنيف", W - 40, H - 35, font='AR-Bold', size=11, color=TINT_PURPLE)
    rtl_text(c, "مناسب لكل أنواع المتاجر", W - 40, H - 60,
             font='AR-Bold', size=24, color=white)

    cats = [
        ("👗", "ملابس وأزياء", "اعرض تشكيلتك بريلز جذابة، الزبون يشوف ويطلب مباشرة", TEAL, TINT_TEAL),
        ("☕", "كافيهات ومطاعم", "قائمة رقمية + طلب مباشر + توصيل، بدون عمولات التطبيقات الثانية", ORANGE, TINT_ORANGE),
        ("📱", "إلكترونيات وتقنية", "مقارنة أسعار، مراجعات حقيقية، وصول لعشاق التقنية", PURPLE, TINT_PURPLE),
        ("💄", "مستحضرات تجميل", "فيديوهات تجربة المنتجات + تقييمات + طلب فوري", HexColor('#EC4899'), HexColor('#FCE7F3')),
        ("🛋", "أثاث ومفروشات", "صور عالية الجودة + تفاصيل كاملة + توصيل", TEAL, TINT_TEAL),
        ("🎁", "هدايا ومناسبات", "عروض موسمية + كوبونات خصم + مشاركة سهلة", ORANGE, TINT_ORANGE),
        ("💼", "خدمات متنوعة", "صالونات، رياضة، تعليم — كلهم يستفيدوا", PURPLE, TINT_PURPLE),
    ]

    y = H - 130
    card_w = W - 80
    for emoji, name, desc, accent, tint in cats:
        card_h = 62
        rounded_card(c, 40, y - card_h, card_w, card_h,
                     fill_color=CARD_WHITE, stroke_color=BORDER_GRAY, stroke_width=1, radius=10)
        # Left accent bar
        c.setFillColor(accent)
        c.roundRect(W - 48, y - card_h, 8, card_h, 4, fill=1, stroke=0)
        # Tinted icon
        c.setFillColor(tint)
        c.roundRect(W - 100, y - 50, 42, 42, 8, fill=1, stroke=0)
        c.setFont('AR-Bold', 18); c.setFillColor(accent)
        c.drawCentredString(W - 79, y - 37, emoji if emoji.isascii() else "★")

        # Name + desc
        rtl_text(c, name, W - 110, y - 22, font='AR-Bold', size=13, color=NAVY)
        draw_wrapped_rtl(c, desc, W - 110, y - 40, card_w - 95,
                         font='AR', size=10.5, color=MUTED_TEXT, leading=14)
        y -= (card_h + 8)

    draw_page_footer(c, 5)
    c.showPage()

# ═════════════════════════════════════════════════════════════════
#                         PAGE 6 - خطط الاشتراك
# ═════════════════════════════════════════════════════════════════
def page_plans(c):
    draw_bg(c, BG_LIGHT)
    draw_page_header_band(c, height=80, color=NAVY)

    rtl_text(c, "خطط الاشتراك", W - 40, H - 35, font='AR-Bold', size=11, color=TINT_NAVY)
    rtl_text(c, "خطط بسيطة وبأسعار منافسة", W - 40, H - 60,
             font='AR-Bold', size=24, color=white)

    # Three plan cards side by side
    card_top = H - 130
    card_h   = 430
    gap      = 12
    total_w  = W - 60
    card_w   = (total_w - (gap * 2)) / 3
    x0       = 30

    plans = [
        {
            "name":     "الخطة الأساسية",
            "price":    "29",
            "color":    TEAL,
            "tint":     TINT_TEAL,
            "features": [
                "صفحة متجر احترافية",
                "حتى 20 منتج",
                "5 ريلز شهرياً",
                "دعم فني أساسي",
                "ظهور بنتائج البحث",
            ],
            "badge":    None,
        },
        {
            "name":     "الخطة المتقدمة",
            "price":    "59",
            "color":    PURPLE,
            "tint":     TINT_PURPLE,
            "features": [
                "منتجات غير محدودة",
                "20 ريل شهرياً",
                "كوبونات خصم مخصصة",
                "تقارير تحليلية مفصلة",
                "أولوية في البحث",
                "دعم فني متقدم",
            ],
            "badge":    "الأكثر شيوعاً",
        },
        {
            "name":     "الخطة الاحترافية",
            "price":    "99",
            "color":    ORANGE,
            "tint":     TINT_ORANGE,
            "features": [
                "كل مميزات المتقدمة",
                "ريلز غير محدودة",
                "دعم مخصص 24/7",
                "ظهور مميز بالصفحة الرئيسية",
                "إشعارات ترويجية للزبائن",
                "مدير حساب خاص",
            ],
            "badge":    "الأفضل قيمة",
        },
    ]

    for i, plan in enumerate(plans):
        x = x0 + i * (card_w + gap)
        # Shadow effect for popular plan
        is_popular = plan["badge"] == "الأكثر شيوعاً"
        if is_popular:
            # Outer glow card
            rounded_card(c, x - 3, card_top - card_h - 3, card_w + 6, card_h + 6,
                         fill_color=plan["color"], radius=14)

        rounded_card(c, x, card_top - card_h, card_w, card_h,
                     fill_color=CARD_WHITE, stroke_color=plan["color"],
                     stroke_width=2 if is_popular else 1, radius=12)

        # Top colored band
        c.setFillColor(plan["color"])
        c.roundRect(x, card_top - 70, card_w, 70, 10, fill=1, stroke=0)
        c.setFillColor(plan["color"])
        c.rect(x, card_top - 70, card_w, 20, fill=1, stroke=0)  # square top

        # Badge
        if plan["badge"]:
            badge_w = 110
            c.setFillColor(NAVY)
            c.roundRect(x + (card_w - badge_w) / 2, card_top - 12, badge_w, 24, 12, fill=1, stroke=0)
            c.setFont('AR-Bold', 10); c.setFillColor(ORANGE)
            c.drawCentredString(x + card_w / 2, card_top - 5, ar(plan["badge"]))

        # Plan name
        center_text(c, plan["name"], x + card_w / 2, card_top - 42,
                    font='AR-Bold', size=14, color=white)

        # Price
        c.setFont('AR-Bold', 42); c.setFillColor(plan["color"])
        c.drawCentredString(x + card_w / 2, card_top - 130, plan["price"])
        center_text(c, "دينار / شهر", x + card_w / 2, card_top - 150,
                    font='AR-Bold', size=11, color=MUTED_TEXT)

        # Divider
        c.setStrokeColor(BORDER_GRAY); c.setLineWidth(1)
        c.line(x + 15, card_top - 170, x + card_w - 15, card_top - 170)

        # Features
        fy = card_top - 195
        for feat in plan["features"]:
            # Check icon
            c.setFillColor(plan["color"])
            c.circle(x + card_w - 18, fy + 3, 5, fill=1, stroke=0)
            c.setFont('AR-Bold', 7); c.setFillColor(white)
            c.drawCentredString(x + card_w - 18, fy + 1, "✓")
            # Text
            lines = wrap_rtl(c, feat, card_w - 40, 'AR', 10)
            for j, line in enumerate(lines):
                rtl_text(c, line, x + card_w - 30, fy - (j * 13),
                         font='AR', size=10, color=NAVY)
            fy -= max(18, 13 * len(lines) + 6)

        # CTA button at bottom of card
        btn_h = 34
        btn_y = card_top - card_h + 15
        c.setFillColor(plan["color"])
        c.roundRect(x + 15, btn_y, card_w - 30, btn_h, 8, fill=1, stroke=0)
        center_text(c, "ابدأ الآن", x + card_w / 2, btn_y + 12,
                    font='AR-Bold', size=12, color=white)

    # Free-first-month banner
    banner_y = 85
    rounded_card(c, 40, banner_y, W - 80, 45, fill_color=ORANGE, radius=10)
    c.setFont('AR-Bold', 16); c.setFillColor(NAVY)
    c.drawCentredString(W / 2, banner_y + 17, ar("🎁  أول شهر مجاني لكل المتاجر الجديدة!"))

    draw_page_footer(c, 6)
    c.showPage()

# ═════════════════════════════════════════════════════════════════
#                         PAGE 7 - أرقام وإحصائيات
# ═════════════════════════════════════════════════════════════════
def page_stats(c):
    draw_bg(c, BG_LIGHT)
    draw_page_header_band(c, height=80, color=TEAL)

    rtl_text(c, "أرقام وإحصائيات", W - 40, H - 35, font='AR-Bold', size=11, color=TINT_TEAL)
    rtl_text(c, "لماذا شوفها؟", W - 40, H - 60,
             font='AR-Bold', size=24, color=white)

    # Hero stat boxes (2 column grid)
    hero_stats = [
        ("90%",  "من الزبائن يفضلون التسوق من تطبيقات متخصصة بدل السوشال ميديا", TEAL,   TINT_TEAL),
        ("40%",  "زيادة في المبيعات مقارنة بالإعلانات التقليدية",                PURPLE, TINT_PURPLE),
        ("70%",  "تقليل تكلفة اكتساب الزبون الجديد",                             ORANGE, TINT_ORANGE),
        ("1000+", "زبون محتمل بمنطقتك بانتظار اكتشاف متجرك",                     NAVY,   TINT_NAVY),
    ]

    y = H - 130
    col_w = (W - 80 - 12) / 2
    for i, (stat, label, accent, tint) in enumerate(hero_stats):
        col = i % 2
        row = i // 2
        x = 40 + (1 - col) * (col_w + 12)  # right-first for RTL
        cy = y - row * 130

        rounded_card(c, x, cy - 115, col_w, 115, fill_color=CARD_WHITE,
                     stroke_color=accent, stroke_width=1.5, radius=12)

        # Tinted top
        c.setFillColor(tint)
        c.roundRect(x, cy - 115, col_w, 60, 10, fill=1, stroke=0)
        c.setFillColor(tint)
        c.rect(x, cy - 115, col_w, 25, fill=1, stroke=0)

        # Big number
        c.setFont('AR-Bold', 36); c.setFillColor(accent)
        c.drawCentredString(x + col_w / 2, cy - 50, stat)

        # Label
        lines = wrap_rtl(c, label, col_w - 20, 'AR-Bold', 11)
        ly = cy - 80
        for line in lines:
            center_text(c, line, x + col_w / 2, ly, font='AR-Bold', size=11, color=NAVY)
            ly -= 14

    # Bottom feature strip
    bottom = [
        ("💳", "دفع إلكتروني آمن + الدفع عند الاستلام"),
        ("📦", "نظام تتبع طلبات متكامل ولحظي"),
        ("📍", "وصول مباشر لآلاف الزبائن بمنطقتك"),
    ]

    y2 = H - 420
    for emoji, text in bottom:
        h_ = 48
        rounded_card(c, 40, y2 - h_, W - 80, h_,
                     fill_color=CARD_WHITE, stroke_color=BORDER_GRAY, stroke_width=1, radius=8)
        c.setFillColor(TEAL)
        c.circle(W - 65, y2 - 24, 16, fill=1, stroke=0)
        c.setFont('AR-Bold', 14); c.setFillColor(white)
        c.drawCentredString(W - 65, y2 - 29, "✓")
        rtl_text(c, text, W - 95, y2 - 30, font='AR-Bold', size=12.5, color=NAVY)
        y2 -= (h_ + 10)

    draw_page_footer(c, 7)
    c.showPage()

# ═════════════════════════════════════════════════════════════════
#                         PAGE 8 - Call To Action
# ═════════════════════════════════════════════════════════════════
def page_cta(c):
    draw_bg(c, NAVY)

    # Background decoration
    c.setFillColor(TEAL)
    c.circle(W + 20, H - 150, 140, fill=1, stroke=0)
    c.setFillColor(PURPLE)
    c.circle(-30, 300, 130, fill=1, stroke=0)

    # Header overlay
    c.setFillColor(Color(0.106, 0.153, 0.341, alpha=0.75))
    c.rect(0, 0, W, H, fill=1, stroke=0)

    # Title block
    rtl_text(c, "ابدأ الآن", W - 40, H - 80,
             font='AR-Bold', size=13, color=ORANGE)
    rtl_text(c, "الشهر الأول مجاني! 🎁", W - 40, H - 115,
             font='AR-Bold', size=28, color=white)

    # Steps
    rtl_text(c, "4 خطوات بسيطة للبدء:", W - 40, H - 165,
             font='AR-Bold', size=15, color=TEAL)

    steps = [
        ("1", "حمّل تطبيق شوفها",            "متوفر على Android و iOS"),
        ("2", "سجّل كتاجر",                   "خلال دقيقتين فقط"),
        ("3", "أضف منتجاتك وريلاتك",          "واجهة سهلة وسريعة"),
        ("4", "ابدأ استقبل طلبات!",           "الزبائن تبحث عنك الآن"),
    ]

    y = H - 200
    for num, title, subtitle in steps:
        h_ = 58
        rounded_card(c, 40, y - h_, W - 80, h_,
                     fill_color=Color(1, 1, 1, alpha=0.1),
                     stroke_color=TEAL, stroke_width=1, radius=10)
        # Number circle
        c.setFillColor(ORANGE)
        c.circle(W - 70, y - 29, 20, fill=1, stroke=0)
        c.setFont('AR-Bold', 20); c.setFillColor(NAVY)
        c.drawCentredString(W - 70, y - 36, num)

        rtl_text(c, title, W - 100, y - 22, font='AR-Bold', size=14, color=white)
        rtl_text(c, subtitle, W - 100, y - 42, font='AR', size=10.5, color=HexColor('#B8C4E0'))
        y -= (h_ + 10)

    # Contact block
    y -= 5
    rounded_card(c, 40, y - 115, W - 80, 115,
                 fill_color=Color(1, 1, 1, alpha=0.08),
                 stroke_color=ORANGE, stroke_width=1.5, radius=12)
    rtl_text(c, "📞  للتواصل والاستفسار", W - 60, y - 25,
             font='AR-Bold', size=14, color=ORANGE)

    contacts = [
        ("📱  الجوال:",     "+962 7X XXX XXXX"),
        ("✉  البريد:",       "merchants@shoofha.app"),
        ("🌐  الموقع:",      "www.shoofha.app"),
    ]
    cy = y - 50
    for label, value in contacts:
        rtl_text(c, label, W - 70, cy, font='AR-Bold', size=11, color=white)
        c.setFont('AR', 11); c.setFillColor(TEAL)
        c.drawString(80, cy, value)
        cy -= 18

    # Final motivational strip
    y2 = 90
    gradient_band(c, 0, y2 - 35, W, 70, ORANGE, PURPLE)
    center_text(c, "لا تضيّع فلوسك على إعلانات ما تجيب نتيجة", W / 2, y2 + 12,
                font='AR-Bold', size=15, color=white)
    center_text(c, "انضم لشوفها اليوم! 🚀", W / 2, y2 - 12,
                font='AR-Bold', size=18, color=white)

    draw_page_footer(c, 8)
    c.showPage()

# ═════════════════════════════════════════════════════════════════
def main():
    register_fonts()
    out_dir = os.path.dirname(os.path.abspath(__file__))
    out_path = os.path.join(os.path.dirname(out_dir), "Shoofha_Merchant_Pitch.pdf")

    c = canvas.Canvas(out_path, pagesize=A4)
    c.setTitle("Shoofha — Merchant Pitch Deck")
    c.setAuthor("Shoofha")
    c.setSubject("Professional Arabic RTL pitch targeting store owners")

    page_cover(c)
    page_problem(c)
    page_solution(c)
    page_cost_comparison(c)
    page_categories(c)
    page_plans(c)
    page_stats(c)
    page_cta(c)

    c.save()
    size_kb = os.path.getsize(out_path) / 1024
    print(f"[OK] PDF created: {out_path} ({size_kb:.1f} KB)")

if __name__ == "__main__":
    main()
