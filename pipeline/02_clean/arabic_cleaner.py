# -*- coding: utf-8 -*-
"""
arabic_cleaner.py - تنضيف النص العربي (بسيط وواضح).

فيه function للتنضيف (clean_arabic_text) وfunction للمطابقة (normalize_for_matching).

clean_arabic_text  (بتروح لعمود *_clean):
  1) شيل التشكيل والتطويل (ـ)
  2) أ / إ / آ / ٱ  ->  ا
  3) ى  ->  ي
  4) الأرقام الهندية (٠-٩) والفارسية (۰-۹)  ->  أرقام عربية موحّدة 0-9
  5) شيل المسافات الزايدة (أول/آخر النص، وأي مسافات متكررة)

normalize_for_matching  (بتروح لعمود *_normalized، للمطابقة والربط بس):
  نفس اللي فوق + حروف إنجليزي صغيرة + ة -> ه
"""
import re

TASHKEEL_AND_TATWEEL = re.compile("[\u064B-\u065F\u0670\u0640]")
HAMZA_FORMS = str.maketrans({"أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا"})
YA_FORM = str.maketrans({"ى": "ي"})
INDIC_DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")
TA_MARBUTA = str.maketrans({"ة": "ه"})
MANY_SPACES = re.compile(r"\s+")


def remove_diacritics_and_tatweel(text):
    return TASHKEEL_AND_TATWEEL.sub("", text)


def unify_letters(text):
    return text.translate(HAMZA_FORMS).translate(YA_FORM)


def unify_digits(text):
    return text.translate(INDIC_DIGITS)


def collapse_spaces(text):
    return MANY_SPACES.sub(" ", text).strip()


def clean_arabic_text(text):
    """بتنضّف النص وترجّع النص النضيف. لو الداخل None بترجّع None."""
    if text is None:
        return None
    text = remove_diacritics_and_tatweel(text)
    text = unify_letters(text)
    text = unify_digits(text)
    return collapse_spaces(text)


def normalize_for_matching(text):
    """مفتاح المطابقة: النص النضيف + lower + (ة -> ه)."""
    cleaned = clean_arabic_text(text)
    if cleaned is None:
        return None
    return cleaned.lower().translate(TA_MARBUTA)


def selftest():
    """اختبار سريع (بيتشغّل قبل بناء الجدول)."""
    assert clean_arabic_text("  أميره   هاني ") == "اميره هاني"
    assert clean_arabic_text("لَيلى") == "ليلي"
    assert clean_arabic_text("شنطه بوكس ٢حبل") == "شنطه بوكس 2حبل"
    assert clean_arabic_text("زياده يوم ٢٩/١٠") == "زياده يوم 29/10"
    assert clean_arabic_text("جمـــال") == "جمال"
    assert clean_arabic_text(None) is None
    assert normalize_for_matching("فاطمة شريف ") == normalize_for_matching("فاطمه  شريف")
    assert normalize_for_matching("Heba Sayed ") == "heba sayed"
    return True


if __name__ == "__main__":
    print("selftest:", selftest())
