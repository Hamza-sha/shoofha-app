#!/usr/bin/env python3
"""Generate Shoofha Arabic RTL Pitch Deck PDF."""

import arabic_reshaper
from bidi.algorithm import get_display
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import cm, mm
from reportlab.lib.colors import HexColor, white, Color
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.enums import TA_RIGHT, TA_CENTER
import os
import sys

# ── Brand Colors ──
NAVY = HexColor('#1B2757')
TEAL = HexColor('#3DB0A6')
PURPLE = HexColor('#8C3FAF')
ORANGE = HexColor('#F5A623')
LIGHT_BG = HexColor('#F8F9FC')
DARK_TEXT = HexColor('#1B2757')
GRAY_TEXT = HexColor('#6B7280')
LIGHT_GRAY = HexColor('#E5E7EB')
WHITE = white
CARD_BG = HexColor('#FFFFFF')
SUCCESS_GREEN = HexColor('#10B981')
DANGER_RED = HexColor('#EF4444')
LIGHT_TEAL = HexColor('#E6F7F5')
LIGHT_PURPLE = HexColor('#F3E8FF')
LIGHT_ORANGE = HexColor('#FEF3E2')

W, H = A4  # 595.27 x 841.89

def ar(text):
    """Reshape and reorder Arabic text for RTL rendering."""
    reshaped = arabic_reshaper.reshape(text)
    return get_display(reshaped)

def find_arabic_font():
    """Find an Arabic-capable font on the system."""
    candidates = [
        # Windows fonts
        "C:/Windows/Fonts/arial.ttf",
        "C:/Windows/Fonts/arialbd.ttf",
        "C:/Windows/Fonts/tahoma.ttf",
        "C:/Windows/Fonts/tahomabd.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/segoeuib.ttf",
        "C:/Windows/Fonts/calibri.ttf",
        "C:/Windows/Fonts/calibrib.ttf",
        # Linux
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/freefont/FreeSans.ttf",
        # macOS
        "/System/Library/Fonts/Supplemental/Arial.ttf",
    ]

    regular = None
    bold = None

    # Try to find regular and bold pairs
    font_pairs = [
        ("C:/Windows/Fonts/tahoma.ttf", "C:/Windows/Fonts/tahomabd.ttf"),
        ("C:/Windows/Fonts/arial.ttf", "C:/Windows/Fonts/arialbd.ttf"),
        ("C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/segoeuib.ttf"),
        ("C:/Windows/Fonts/calibri.ttf", "C:/Windows/Fonts/calibrib.ttf"),
    ]

    for reg, bld in font_pairs:
        if os.path.exists(reg) and os.path.exists(bld):
            return reg, bld

    for f in candidates:
        if os.path.exists(f):
            return f, f

    return None, None

def register_fonts():
    reg, bld = find_arabic_font()
    if not reg:
        print("ERROR: No Arabic font found!")
        sys.exit(1)

    pdfmetrics.registerFont(TTFont('Arabic', reg))
    pdfmetrics.registerFont(TTFont('ArabicBold', bld))
    print(f"Using fonts: {reg}, {bld}")

def draw_rounded_rect(c, x, y, w, h, r, fill_color=None, stroke_color=None, stroke_width=0.5):
    """Draw a rounded rectangle."""
    p = c.beginPath()
    p.moveTo(x + r, y)
    p.lineTo(x + w - r, y)
    p.arcTo(x + w - r, y, x + w, y + r, r)
    p.lineTo(x + w, y + h - r)
    p.arcTo(x + w, y + h - r, x + w - r, y + h, r)
    p.lineTo(x + r, y + h)
    p.arcTo(x + r, y + h, x, y + h - r, r)
    p.lineTo(x, y + r)
    p.arcTo(x, y + r, x + r, y, r)
    p.close()

    if fill_color:
        c.setFillColor(fill_color)
    if stroke_color:
        c.setStrokeColor(stroke_color)
        c.setLineWidth(stroke_width)

    if fill_color and stroke_color:
        c.drawPath(p, fill=1, stroke=1)
    elif fill_color:
        c.drawPath(p, fill=1, stroke=0)
    elif stroke_color:
        c.drawPath(p, fill=0, stroke=1)

def draw_gradient_rect(c, x, y, w, h, color1, color2, steps=50):
    """Simulate a vertical gradient with thin horizontal stripes."""
    r1, g1, b1 = color1.red, color1.green, color1.blue
    r2, g2, b2 = color2.red, color2.green, color2.blue

    stripe_h = h / steps
    for i in range(steps):
        t = i / (steps - 1) if steps > 1 else 0
        r = r1 + (r2 - r1) * t
        g = g1 + (g2 - g1) * t
        b = b1 + (b2 - b1) * t
        c.setFillColor(Color(r, g, b))
        c.rect(x, y + h - (i + 1) * stripe_h, w, stripe_h + 0.5, fill=1, stroke=0)

def draw_text_rtl(c, text, x, y, font='Arabic', size=12, color=DARK_TEXT):
    """Draw RTL Arabic text at position (x is right edge)."""
    c.setFont(font, size)
    c.setFillColor(color)
    displayed = ar(text)
    tw = c.stringWidth(displayed, font, size)
    c.drawString(x - tw, y, displayed)

def draw_text_center(c, text, y, font='Arabic', size=12, color=DARK_TEXT):
    """Draw centered Arabic text."""
    c.setFont(font, size)
    c.setFillColor(color)
    displayed = ar(text)
    tw = c.stringWidth(displayed, font, size)
    c.drawString((W - tw) / 2, y, displayed)

def draw_bullet_rtl(c, text, x, y, font='Arabic', size=11, color=DARK_TEXT, bullet_color=TEAL, max_width=None):
    """Draw a bullet point with RTL text. Returns lines used."""
    if max_width is None:
        max_width = x - 2*cm

    # Draw bullet circle
    c.setFillColor(bullet_color)
    c.circle(x - 3, y + 3, 3, fill=1, stroke=0)

    # Wrap text if needed
    words = text.split(' ')
    lines = []
    current_line = ''

    c.setFont(font, size)
    for word in words:
        test = (current_line + ' ' + word).strip()
        displayed_test = ar(test)
        if c.stringWidth(displayed_test, font, size) > max_width:
            if current_line:
                lines.append(current_line)
            current_line = word
        else:
            current_line = test
    if current_line:
        lines.append(current_line)

    for i, line in enumerate(lines):
        c.setFont(font, size)
        c.setFillColor(color)
        displayed = ar(line)
        tw = c.stringWidth(displayed, font, size)
        draw_x = x - 12 if i == 0 else x - 8
        c.drawString(draw_x - tw, y - i * (size + 4), displayed)

    return len(lines)


def page_footer(c, page_num):
    """Draw page footer."""
    c.setFont('Arabic', 8)
    c.setFillColor(GRAY_TEXT)
    displayed = ar(f"شوفها - منصة التجارة الذكية")
    c.drawString(2*cm, 1.2*cm, displayed)
    c.drawString(W - 2*cm - 10, 1.2*cm, f"{page_num}")
    # Thin line
    c.setStrokeColor(LIGHT_GRAY)
    c.setLineWidth(0.5)
    c.line(2*cm, 1.6*cm, W - 2*cm, 1.6*cm)


# ══════════════════════════════════════════════════════════
# PAGE 1: COVER
# ══════════════════════════════════════════════════════════
def page_cover(c):
    # Full page gradient background
    draw_gradient_rect(c, 0, 0, W, H, NAVY, HexColor('#2D3A6E'))

    # Decorative circles
    c.setFillColor(Color(1, 1, 1, alpha=0.03))
    c.circle(W * 0.8, H * 0.85, 180, fill=1, stroke=0)
    c.circle(W * 0.15, H * 0.2, 120, fill=1, stroke=0)
    c.circle(W * 0.9, H * 0.3, 80, fill=1, stroke=0)

    # Decorative line accents
    c.setStrokeColor(Color(1, 1, 1, alpha=0.08))
    c.setLineWidth(1)
    c.line(W * 0.1, H * 0.72, W * 0.9, H * 0.72)
    c.line(W * 0.1, H * 0.38, W * 0.9, H * 0.38)

    # Top accent bar
    c.setFillColor(TEAL)
    c.rect(W * 0.35, H * 0.82, W * 0.3, 4, fill=1, stroke=0)

    # App name - large
    draw_text_center(c, "شوفها", H * 0.73, 'ArabicBold', 72, WHITE)

    # English name
    c.setFont('ArabicBold', 22)
    c.setFillColor(Color(1, 1, 1, alpha=0.6))
    en_text = "S H O O F H A"
    tw = c.stringWidth(en_text, 'ArabicBold', 22)
    c.drawString((W - tw) / 2, H * 0.68, en_text)

    # Teal accent line
    c.setFillColor(TEAL)
    c.rect(W * 0.3, H * 0.65, W * 0.4, 2, fill=1, stroke=0)

    # Tagline
    draw_text_center(c, "منصة التجارة الذكية", H * 0.57, 'ArabicBold', 26, TEAL)
    draw_text_center(c, "وصّل لزبائنك بأقل تكلفة", H * 0.52, 'ArabicBold', 22, ORANGE)

    # Subtitle
    draw_text_center(c, "دليلك لزيادة مبيعاتك وتقليل مصاريف التسويق", H * 0.44, 'Arabic', 16, Color(1, 1, 1, alpha=0.7))

    # Bottom decorative box
    box_w = W * 0.6
    box_x = (W - box_w) / 2
    draw_rounded_rect(c, box_x, H * 0.08, box_w, H * 0.12, 12,
                       fill_color=Color(1, 1, 1, alpha=0.07))

    # Stats in bottom box
    stats = [("متجر", "+500"), ("منتج", "+10,000"), ("زبون", "+50,000")]
    stat_w = box_w / 3
    for i, (label, value) in enumerate(stats):
        sx = box_x + stat_w * (2 - i) - stat_w / 2
        c.setFont('ArabicBold', 20)
        c.setFillColor(TEAL)
        c.drawCentredString(sx + stat_w / 2, H * 0.145, value)
        draw_text_center_at(c, label, sx + stat_w / 2, H * 0.11, 'Arabic', 11, Color(1, 1, 1, alpha=0.6))

    c.showPage()

def draw_text_center_at(c, text, x, y, font='Arabic', size=12, color=DARK_TEXT):
    """Draw centered Arabic text at specific x position."""
    c.setFont(font, size)
    c.setFillColor(color)
    displayed = ar(text)
    tw = c.stringWidth(displayed, font, size)
    c.drawString(x - tw / 2, y, displayed)


# ══════════════════════════════════════════════════════════
# PAGE 2: THE PROBLEM
# ══════════════════════════════════════════════════════════
def page_problem(c):
    c.setFillColor(LIGHT_BG)
    c.rect(0, 0, W, H, fill=1, stroke=0)

    # Top accent
    draw_gradient_rect(c, 0, H - 3*cm, W, 3*cm, NAVY, PURPLE)

    # Page title
    draw_text_center(c, "هل تعبت من مصاريف الإعلانات؟", H - 2.2*cm, 'ArabicBold', 28, WHITE)

    margin_r = W - 2*cm
    y = H - 5*cm

    # Subtitle
    draw_text_rtl(c, "مشاكل التسويق التقليدي لأصحاب المتاجر:", margin_r, y, 'ArabicBold', 16, NAVY)
    y -= 1.2*cm

    pain_points = [
        ("إعلانات السوشال ميديا مكلفة جداً", "فيسبوك، انستغرام، تيك توك - المتوسط 500-2000 دينار شهرياً", DANGER_RED),
        ("الوصول للجمهور المستهدف صعب", "إعلانك يوصل لناس مش مهتمة بمنتجاتك", ORANGE),
        ("ما في ضمان للنتائج", "تدفع فلوس بدون ضمان إنو الإعلان يجيب زبائن فعليين", DANGER_RED),
        ("إدارة الحسابات تاخد وقت وجهد", "تصوير، تصميم، كتابة محتوى، رد على تعليقات - كل يوم!", ORANGE),
        ("المنافسة بتزيد التكلفة", "كل ما زاد عدد المعلنين، زادت تكلفة إعلانك", DANGER_RED),
    ]

    for title, desc, accent in pain_points:
        # Card
        card_h = 2.4*cm
        card_x = 2*cm
        card_w = W - 4*cm

        draw_rounded_rect(c, card_x, y - card_h + 0.5*cm, card_w, card_h, 8, fill_color=CARD_BG)

        # Accent line on right
        c.setFillColor(accent)
        c.rect(card_x + card_w - 4, y - card_h + 0.5*cm + 4, 4, card_h - 8, fill=1, stroke=0)

        # X icon
        c.setFillColor(accent)
        c.circle(margin_r - 1.2*cm, y - 0.3*cm, 10, fill=1, stroke=0)
        c.setFont('ArabicBold', 14)
        c.setFillColor(WHITE)
        c.drawCentredString(margin_r - 1.2*cm, y - 0.65*cm, "X")

        # Title
        draw_text_rtl(c, title, margin_r - 2*cm, y - 0.15*cm, 'ArabicBold', 13, NAVY)

        # Description
        draw_text_rtl(c, desc, margin_r - 2*cm, y - 0.85*cm, 'Arabic', 10, GRAY_TEXT)

        y -= card_h + 0.4*cm

    # Bottom highlight
    y -= 0.5*cm
    draw_rounded_rect(c, 2.5*cm, y - 1.5*cm, W - 5*cm, 1.5*cm, 10, fill_color=HexColor('#FEE2E2'))
    draw_text_center(c, "النتيجة: خسارة 1,400 - 4,200 دينار شهرياً بدون نتائج مضمونة!", y - 0.7*cm, 'ArabicBold', 14, DANGER_RED)

    page_footer(c, 2)
    c.showPage()


# ══════════════════════════════════════════════════════════
# PAGE 3: THE SOLUTION
# ══════════════════════════════════════════════════════════
def page_solution(c):
    c.setFillColor(LIGHT_BG)
    c.rect(0, 0, W, H, fill=1, stroke=0)

    # Top accent
    draw_gradient_rect(c, 0, H - 3*cm, W, 3*cm, TEAL, HexColor('#2CA89E'))
    draw_text_center(c, "شوفها - الحل الذكي لمتجرك", H - 2.2*cm, 'ArabicBold', 28, WHITE)

    margin_r = W - 2*cm
    y = H - 5*cm

    draw_text_center(c, "كل اللي تحتاجه لتسوّق منتجاتك بمكان واحد", y, 'Arabic', 14, GRAY_TEXT)
    y -= 1.5*cm

    features = [
        ("تطبيق متكامل", "يجمع كل زبائنك بمكان واحد - متجرك الرقمي الخاص", TEAL),
        ("ريلز قصيرة جذابة", "اعرض منتجاتك بفيديوهات قصيرة مثل تيك توك بس للتسوق", PURPLE),
        ("نظام بحث ذكي", "الزبون المهتم يوصل لمتجرك مباشرة بدون ما تدفع إعلانات", ORANGE),
        ("بحث حسب الموقع", "الناس القريبة منك يشوفوك أول - زبائن حقيقيين بمنطقتك", TEAL),
        ("تقييمات ومراجعات", "ابني ثقة زبائنك من خلال تقييمات حقيقية من مشترين سابقين", PURPLE),
        ("طلب وتوصيل مباشر", "الزبون يطلب من التطبيق مباشرة - بدون وسيط", ORANGE),
    ]

    # 2-column grid
    col_w = (W - 5*cm) / 2
    card_h = 2.8*cm

    for i, (title, desc, accent) in enumerate(features):
        col = i % 2
        row = i // 2

        cx = 2*cm + col * (col_w + 1*cm)
        cy = y - row * (card_h + 0.5*cm)

        # Card
        draw_rounded_rect(c, cx, cy - card_h, col_w, card_h, 10, fill_color=CARD_BG)

        # Top accent strip
        c.setFillColor(accent)
        # Use clip or just a small rect at top
        c.rect(cx + 10, cy - 3, col_w - 20, 3, fill=1, stroke=0)

        # Checkmark circle
        c.setFillColor(accent)
        c.circle(cx + col_w - 1*cm, cy - 0.8*cm, 10, fill=1, stroke=0)
        c.setFont('ArabicBold', 14)
        c.setFillColor(WHITE)
        tw_check = c.stringWidth(u'\u2713', 'ArabicBold', 14)
        c.drawString(cx + col_w - 1*cm - tw_check/2, cy - 1.12*cm, u'\u2713')

        # Title
        draw_text_rtl(c, title, cx + col_w - 1.8*cm, cy - 0.8*cm, 'ArabicBold', 12, NAVY)

        # Description - wrap if needed
        c.setFont('Arabic', 9)
        c.setFillColor(GRAY_TEXT)
        words = desc.split(' ')
        lines = []
        curr = ''
        for word in words:
            test = (curr + ' ' + word).strip()
            if c.stringWidth(ar(test), 'Arabic', 9) > col_w - 2*cm:
                if curr:
                    lines.append(curr)
                curr = word
            else:
                curr = test
        if curr:
            lines.append(curr)

        for li, line in enumerate(lines):
            displayed = ar(line)
            ltw = c.stringWidth(displayed, 'Arabic', 9)
            c.drawString(cx + col_w - 1*cm - ltw, cy - 1.5*cm - li * 14, displayed)

    page_footer(c, 3)
    c.showPage()


# ══════════════════════════════════════════════════════════
# PAGE 4: COST COMPARISON
# ══════════════════════════════════════════════════════════
def page_comparison(c):
    c.setFillColor(LIGHT_BG)
    c.rect(0, 0, W, H, fill=1, stroke=0)

    # Top accent
    draw_gradient_rect(c, 0, H - 3*cm, W, 3*cm, ORANGE, HexColor('#E8951E'))
    draw_text_center(c, "وفّر أكثر من 80% من مصاريف التسويق", H - 2.2*cm, 'ArabicBold', 24, WHITE)

    margin_r = W - 2*cm
    margin_l = 2*cm
    table_w = W - 4*cm
    y = H - 5.5*cm

    # Table header
    row_h = 1.2*cm
    draw_rounded_rect(c, margin_l, y - row_h, table_w, row_h, 8, fill_color=NAVY)

    # Header columns: Platform | Cost | Note
    col1_x = margin_r - 0.5*cm  # Platform (right)
    col2_x = W * 0.45  # Cost (center)
    col3_x = margin_l + 3.5*cm  # Note (left)

    draw_text_rtl(c, "المنصة", col1_x, y - 0.8*cm, 'ArabicBold', 12, WHITE)
    draw_text_center_at(c, "التكلفة الشهرية", col2_x, y - 0.8*cm, 'ArabicBold', 12, WHITE)
    draw_text_center_at(c, "الملاحظة", col3_x, y - 0.8*cm, 'ArabicBold', 12, WHITE)

    y -= row_h

    rows = [
        ("إعلانات فيسبوك", "500 - 1,500 دينار", "وصول غير مضمون", False),
        ("إعلانات انستغرام", "300 - 1,000 دينار", "جمهور عشوائي", False),
        ("إعلانات تيك توك", "400 - 1,200 دينار", "تفاعل بدون شراء", False),
        ("مصمم سوشال ميديا", "200 - 500 دينار", "تكلفة إضافية", False),
    ]

    for i, (platform, cost, note, is_highlight) in enumerate(rows):
        row_bg = CARD_BG if i % 2 == 0 else HexColor('#F9FAFB')
        c.setFillColor(row_bg)
        c.rect(margin_l, y - row_h, table_w, row_h, fill=1, stroke=0)

        # Thin border
        c.setStrokeColor(LIGHT_GRAY)
        c.setLineWidth(0.3)
        c.line(margin_l, y - row_h, margin_l + table_w, y - row_h)

        draw_text_rtl(c, platform, col1_x, y - 0.75*cm, 'Arabic', 11, DARK_TEXT)
        draw_text_center_at(c, cost, col2_x, y - 0.75*cm, 'ArabicBold', 11, DANGER_RED)
        draw_text_center_at(c, note, col3_x, y - 0.75*cm, 'Arabic', 10, GRAY_TEXT)

        y -= row_h

    # Total row
    draw_rounded_rect(c, margin_l, y - row_h * 1.1, table_w, row_h * 1.1, 0, fill_color=HexColor('#FEE2E2'))
    draw_text_rtl(c, "المجموع الشهري", col1_x, y - 0.8*cm, 'ArabicBold', 13, DANGER_RED)
    draw_text_center_at(c, "1,400 - 4,200 دينار", col2_x, y - 0.8*cm, 'ArabicBold', 14, DANGER_RED)

    y -= row_h * 1.1 + 0.8*cm

    # VS divider
    c.setFont('ArabicBold', 28)
    c.setFillColor(NAVY)
    c.drawCentredString(W / 2, y, "VS")
    y -= 1.2*cm

    # Shoofha offer box
    box_h = 4*cm
    draw_rounded_rect(c, 2.5*cm, y - box_h, W - 5*cm, box_h, 15, fill_color=TEAL)

    # Decorative circles in box
    c.setFillColor(Color(1, 1, 1, alpha=0.08))
    c.circle(W * 0.15, y - box_h / 2, 40, fill=1, stroke=0)
    c.circle(W * 0.85, y - box_h / 2, 30, fill=1, stroke=0)

    draw_text_center(c, "اشتراك شوفها", y - 1*cm, 'ArabicBold', 20, WHITE)
    draw_text_center(c, "يبدأ من 29 دينار فقط شهرياً!", y - 2*cm, 'ArabicBold', 26, ORANGE)
    draw_text_center(c, "توفير أكثر من 80% من مصاريف التسويق", y - 3*cm, 'ArabicBold', 14, Color(1, 1, 1, alpha=0.85))

    y -= box_h + 0.5*cm

    # Savings highlight
    draw_rounded_rect(c, 3*cm, y - 1.5*cm, W - 6*cm, 1.5*cm, 10, fill_color=HexColor('#D1FAE5'))
    draw_text_center(c, "وفّر من 1,371 لـ 4,171 دينار كل شهر!", y - 0.8*cm, 'ArabicBold', 15, SUCCESS_GREEN)

    page_footer(c, 4)
    c.showPage()


# ══════════════════════════════════════════════════════════
# PAGE 5: CATEGORIES
# ══════════════════════════════════════════════════════════
def page_categories(c):
    c.setFillColor(LIGHT_BG)
    c.rect(0, 0, W, H, fill=1, stroke=0)

    # Top accent
    draw_gradient_rect(c, 0, H - 3*cm, W, 3*cm, PURPLE, HexColor('#7530A0'))
    draw_text_center(c, "مناسب لكل أنواع المتاجر", H - 2.2*cm, 'ArabicBold', 28, WHITE)

    y = H - 5*cm
    margin_r = W - 2.5*cm

    categories = [
        ("ملابس وأزياء", "اعرض تشكيلتك بريلز جذابة، الزبون يشوف ويطلب مباشرة", TEAL, u'\u2606'),
        ("كافيهات ومطاعم", "قائمة رقمية + طلب مباشر + توصيل بدون عمولات", ORANGE, u'\u2615'),
        ("إلكترونيات وتقنية", "مقارنة أسعار، مراجعات حقيقية، وصول لعشاق التقنية", NAVY, u'\u26A1'),
        ("مستحضرات تجميل", "فيديوهات تجربة المنتجات + تقييمات + طلب فوري", PURPLE, u'\u2764'),
        ("أثاث ومفروشات", "صور عالية الجودة + تفاصيل كاملة + توصيل", TEAL, u'\u2302'),
        ("هدايا ومناسبات", "عروض موسمية + كوبونات خصم + مشاركة سهلة", ORANGE, u'\u2740'),
        ("خدمات متنوعة", "صالونات، رياضة، تعليم - كلهم يستفيدوا", PURPLE, u'\u2699'),
    ]

    card_h = 2*cm
    card_w = W - 4.5*cm

    for i, (title, desc, accent, icon_char) in enumerate(categories):
        cy = y - i * (card_h + 0.3*cm)

        # Card background
        draw_rounded_rect(c, 2.2*cm, cy - card_h, card_w, card_h, 10, fill_color=CARD_BG)

        # Left accent strip
        c.setFillColor(accent)
        c.rect(2.2*cm + card_w - 4, cy - card_h + 5, 4, card_h - 10, fill=1, stroke=0)

        # Icon circle
        icon_x = 2.2*cm + card_w - 1.3*cm
        icon_y = cy - card_h / 2
        c.setFillColor(Color(accent.red, accent.green, accent.blue, alpha=0.12))
        c.circle(icon_x, icon_y, 14, fill=1, stroke=0)

        # Category number
        c.setFont('ArabicBold', 12)
        c.setFillColor(accent)
        c.drawCentredString(icon_x, icon_y - 4, str(i + 1))

        # Title
        draw_text_rtl(c, title, 2.2*cm + card_w - 2.5*cm, cy - 0.7*cm, 'ArabicBold', 13, NAVY)

        # Description
        draw_text_rtl(c, desc, 2.2*cm + card_w - 2.5*cm, cy - 1.4*cm, 'Arabic', 10, GRAY_TEXT)

    page_footer(c, 5)
    c.showPage()


# ══════════════════════════════════════════════════════════
# PAGE 6: PRICING PLANS
# ══════════════════════════════════════════════════════════
def page_pricing(c):
    c.setFillColor(LIGHT_BG)
    c.rect(0, 0, W, H, fill=1, stroke=0)

    # Top accent
    draw_gradient_rect(c, 0, H - 3*cm, W, 3*cm, NAVY, PURPLE)
    draw_text_center(c, "خطط بسيطة وبأسعار منافسة", H - 2.2*cm, 'ArabicBold', 28, WHITE)

    y = H - 5*cm

    plans = [
        {
            'name': 'الخطة الأساسية',
            'price': '29',
            'color': TEAL,
            'features': [
                'صفحة متجر خاصة بك',
                '20 منتج',
                '5 ريلز شهرياً',
                'دعم فني',
            ],
            'popular': False,
        },
        {
            'name': 'الخطة المتقدمة',
            'price': '59',
            'color': PURPLE,
            'features': [
                'منتجات غير محدودة',
                '20 ريل شهرياً',
                'كوبونات خصم',
                'تقارير تحليلية',
                'أولوية بالبحث',
            ],
            'popular': True,
        },
        {
            'name': 'الخطة الاحترافية',
            'price': '99',
            'color': ORANGE,
            'features': [
                'كل مميزات المتقدمة',
                'ريلز غير محدودة',
                'دعم مخصص',
                'ظهور مميز',
                'إشعارات ترويجية',
            ],
            'popular': False,
        },
    ]

    # 3-column layout
    card_w = (W - 5*cm) / 3
    gap = 0.5*cm
    total_w = card_w * 3 + gap * 2
    start_x = (W - total_w) / 2

    for i, plan in enumerate(plans):
        cx = start_x + i * (card_w + gap)
        card_h = 11.5*cm
        cy = y

        accent = plan['color']
        is_popular = plan['popular']

        # Card shadow effect
        if is_popular:
            draw_rounded_rect(c, cx - 2, cy - card_h - 2, card_w + 4, card_h + 4 + 0.8*cm, 14,
                             fill_color=Color(accent.red, accent.green, accent.blue, alpha=0.15))

        # Card
        card_top = cy + (0.8*cm if is_popular else 0)
        actual_h = card_h + (0.8*cm if is_popular else 0)
        draw_rounded_rect(c, cx, card_top - actual_h, card_w, actual_h, 12, fill_color=CARD_BG,
                         stroke_color=accent if is_popular else LIGHT_GRAY, stroke_width=2 if is_popular else 0.5)

        # Popular badge
        if is_popular:
            badge_w = 3*cm
            badge_x = cx + (card_w - badge_w) / 2
            draw_rounded_rect(c, badge_x, card_top - 0.5*cm, badge_w, 0.8*cm, 5, fill_color=accent)
            draw_text_center_at(c, "الأكثر طلباً", cx + card_w / 2, card_top - 0.25*cm, 'ArabicBold', 9, WHITE)

        # Header area with accent
        header_h = 3.5*cm
        inner_top = card_top - (1*cm if is_popular else 0.3*cm)

        # Plan name
        draw_text_center_at(c, plan['name'], cx + card_w / 2, inner_top - 1*cm, 'ArabicBold', 13, NAVY)

        # Price
        c.setFont('ArabicBold', 32)
        c.setFillColor(accent)
        price_text = plan['price']
        ptw = c.stringWidth(price_text, 'ArabicBold', 32)
        c.drawCentredString(cx + card_w / 2, inner_top - 2.5*cm, price_text)

        # Currency
        draw_text_center_at(c, "دينار / شهر", cx + card_w / 2, inner_top - 3.2*cm, 'Arabic', 10, GRAY_TEXT)

        # Divider
        c.setStrokeColor(LIGHT_GRAY)
        c.setLineWidth(0.5)
        div_y = inner_top - 3.8*cm
        c.line(cx + 0.5*cm, div_y, cx + card_w - 0.5*cm, div_y)

        # Features
        feat_y = div_y - 0.8*cm
        for j, feat in enumerate(plan['features']):
            fy = feat_y - j * 1*cm

            # Checkmark
            c.setFillColor(SUCCESS_GREEN)
            c.circle(cx + card_w - 1*cm, fy + 3, 5, fill=1, stroke=0)
            c.setFont('ArabicBold', 8)
            c.setFillColor(WHITE)
            c.drawCentredString(cx + card_w - 1*cm, fy + 0.5, u'\u2713')

            # Feature text
            draw_text_rtl(c, feat, cx + card_w - 1.5*cm, fy, 'Arabic', 9, DARK_TEXT)

    # Free month banner
    y_banner = y - card_h - 1.5*cm
    draw_rounded_rect(c, 2.5*cm, y_banner - 1.5*cm, W - 5*cm, 1.5*cm, 10, fill_color=SUCCESS_GREEN)

    c.setFillColor(Color(1, 1, 1, alpha=0.1))
    c.circle(3.5*cm, y_banner - 0.75*cm, 25, fill=1, stroke=0)
    c.circle(W - 3.5*cm, y_banner - 0.75*cm, 20, fill=1, stroke=0)

    draw_text_center(c, "أول شهر مجاني لكل المتاجر الجديدة!", y_banner - 0.8*cm, 'ArabicBold', 18, WHITE)

    page_footer(c, 6)
    c.showPage()


# ══════════════════════════════════════════════════════════
# PAGE 7: STATS
# ══════════════════════════════════════════════════════════
def page_stats(c):
    c.setFillColor(LIGHT_BG)
    c.rect(0, 0, W, H, fill=1, stroke=0)

    # Top accent
    draw_gradient_rect(c, 0, H - 3*cm, W, 3*cm, TEAL, NAVY)
    draw_text_center(c, "لماذا شوفها؟", H - 2.2*cm, 'ArabicBold', 32, WHITE)

    y = H - 5.5*cm
    margin_r = W - 2.5*cm

    stats = [
        ("وصول مباشر لآلاف الزبائن", "الزبائن المحتملين في منطقتك يشوفوك مباشرة", TEAL, "1000+"),
        ("90% يفضلون التطبيقات المتخصصة", "الزبائن يفضلون التسوق من تطبيقات متخصصة بدل السوشال ميديا", PURPLE, "90%"),
        ("زيادة المبيعات حتى 40%", "مقارنة بالإعلانات التقليدية على السوشال ميديا", ORANGE, "+40%"),
        ("تقليل تكلفة اكتساب الزبون 70%", "وفّر على كل زبون جديد بنسبة كبيرة", TEAL, "-70%"),
        ("دفع إلكتروني آمن", "فيزا، ماستركارد + دفع عند الاستلام - خيارات مرنة لكل زبون", NAVY, u'\u2713'),
        ("نظام تتبع طلبات متكامل", "من لحظة الطلب لحد ما يوصل للزبون - كله واضح", PURPLE, u'\u2713'),
    ]

    card_h = 2.4*cm

    for i, (title, desc, accent, stat_val) in enumerate(stats):
        cy = y - i * (card_h + 0.3*cm)
        card_w = W - 4.5*cm

        draw_rounded_rect(c, 2.2*cm, cy - card_h, card_w, card_h, 10, fill_color=CARD_BG)

        # Right accent
        c.setFillColor(accent)
        c.rect(2.2*cm + card_w - 4, cy - card_h + 5, 4, card_h - 10, fill=1, stroke=0)

        # Stat badge on right
        badge_w = 2.2*cm
        badge_x = 2.2*cm + card_w - badge_w - 0.5*cm
        badge_h = 1.2*cm
        badge_y = cy - card_h / 2 - badge_h / 2
        draw_rounded_rect(c, badge_x, badge_y, badge_w, badge_h, 8,
                         fill_color=Color(accent.red, accent.green, accent.blue, alpha=0.12))

        c.setFont('ArabicBold', 14)
        c.setFillColor(accent)
        c.drawCentredString(badge_x + badge_w / 2, badge_y + badge_h / 2 - 5, stat_val)

        # Title
        draw_text_rtl(c, title, badge_x - 0.3*cm, cy - 0.7*cm, 'ArabicBold', 12, NAVY)

        # Desc
        draw_text_rtl(c, desc, badge_x - 0.3*cm, cy - 1.5*cm, 'Arabic', 9, GRAY_TEXT)

    page_footer(c, 7)
    c.showPage()


# ══════════════════════════════════════════════════════════
# PAGE 8: CTA
# ══════════════════════════════════════════════════════════
def page_cta(c):
    # Full gradient background
    draw_gradient_rect(c, 0, 0, W, H, NAVY, HexColor('#2D3A6E'))

    # Decorative elements
    c.setFillColor(Color(1, 1, 1, alpha=0.03))
    c.circle(W * 0.1, H * 0.7, 100, fill=1, stroke=0)
    c.circle(W * 0.9, H * 0.3, 80, fill=1, stroke=0)
    c.circle(W * 0.5, H * 0.1, 60, fill=1, stroke=0)

    y = H - 4*cm

    # Title
    draw_text_center(c, "ابدأ الآن", y, 'ArabicBold', 40, WHITE)
    y -= 1.5*cm
    draw_text_center(c, "الشهر الأول مجاني!", y, 'ArabicBold', 28, ORANGE)

    y -= 2*cm

    # Steps
    steps = [
        ("1", "حمّل تطبيق شوفها"),
        ("2", "سجّل كتاجر"),
        ("3", "أضف منتجاتك وريلاتك"),
        ("4", "ابدأ استقبل طلبات!"),
    ]

    step_w = 3.5*cm
    total_steps_w = step_w * 4 + 0.5*cm * 3
    start_x = (W - total_steps_w) / 2

    for i, (num, text) in enumerate(steps):
        sx = start_x + (3 - i) * (step_w + 0.5*cm)  # RTL order

        # Circle with number
        circle_x = sx + step_w / 2
        circle_y = y

        accent = [TEAL, PURPLE, ORANGE, SUCCESS_GREEN][i]
        c.setFillColor(accent)
        c.circle(circle_x, circle_y, 22, fill=1, stroke=0)

        c.setFont('ArabicBold', 18)
        c.setFillColor(WHITE)
        c.drawCentredString(circle_x, circle_y - 6, num)

        # Step text
        draw_text_center_at(c, text, circle_x, circle_y - 1.5*cm, 'ArabicBold', 11, WHITE)

    # Connecting arrows (just dashes between circles)
    c.setStrokeColor(Color(1, 1, 1, alpha=0.3))
    c.setLineWidth(1.5)
    c.setDash([4, 4])
    for i in range(3):
        sx1 = start_x + (3 - i) * (step_w + 0.5*cm) + step_w / 2 - 25
        sx2 = start_x + (3 - i - 1) * (step_w + 0.5*cm) + step_w / 2 + 25
        c.line(sx2, y, sx1, y)
    c.setDash([])

    y -= 3.5*cm

    # Contact info card
    contact_h = 4*cm
    contact_w = W - 5*cm
    contact_x = (W - contact_w) / 2

    draw_rounded_rect(c, contact_x, y - contact_h, contact_w, contact_h, 15,
                     fill_color=Color(1, 1, 1, alpha=0.08))

    draw_text_center(c, "للتواصل والاستفسار", y - 0.8*cm, 'ArabicBold', 18, TEAL)

    contact_items = [
        ("الهاتف: +962-7-XXXX-XXXX", TEAL),
        ("البريد: info@shoofha.com", ORANGE),
        ("الموقع: www.shoofha.com", PURPLE),
    ]

    for i, (item, color) in enumerate(contact_items):
        draw_text_center(c, item, y - 1.8*cm - i * 0.9*cm, 'Arabic', 13, Color(1, 1, 1, alpha=0.8))

    # Final motivational line
    y_final = y - contact_h - 1.5*cm

    # Box for final line
    final_w = W - 4*cm
    final_x = (W - final_w) / 2
    draw_rounded_rect(c, final_x, y_final - 1.5*cm, final_w, 1.5*cm, 10,
                     fill_color=Color(1, 1, 1, alpha=0.06))

    draw_text_center(c, "لا تضيّع فلوسك على إعلانات ما تجيب نتيجة", y_final - 0.5*cm, 'ArabicBold', 13, ORANGE)
    draw_text_center(c, "انضم لشوفها اليوم!", y_final - 1.1*cm, 'ArabicBold', 15, WHITE)

    # Bottom branding
    draw_text_center(c, "شوفها", 2*cm, 'ArabicBold', 16, Color(1, 1, 1, alpha=0.3))

    c.showPage()


def main():
    output_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Shoofha_Pitch_Deck.pdf")

    register_fonts()

    c = canvas.Canvas(output_path, pagesize=A4)
    c.setTitle("Shoofha - Pitch Deck")
    c.setAuthor("Shoofha Team")
    c.setSubject("Shoofha Merchant Sales Pitch")

    print("Generating pages...")

    page_cover(c)
    print("  Page 1: Cover - Done")

    page_problem(c)
    print("  Page 2: Problem - Done")

    page_solution(c)
    print("  Page 3: Solution - Done")

    page_comparison(c)
    print("  Page 4: Cost Comparison - Done")

    page_categories(c)
    print("  Page 5: Categories - Done")

    page_pricing(c)
    print("  Page 6: Pricing Plans - Done")

    page_stats(c)
    print("  Page 7: Stats - Done")

    page_cta(c)
    print("  Page 8: Call to Action - Done")

    c.save()
    print(f"\nPDF generated successfully: {output_path}")

if __name__ == '__main__':
    main()
