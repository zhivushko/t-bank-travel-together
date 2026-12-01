import re

_NAME_RE = re.compile(r"^[A-Za-zА-Яа-яЁё][A-Za-zА-Яа-яЁё\s.\-']*$")
_E164_RE = re.compile(r"^\+[1-9]\d{9,14}$")


def normalize_phone(raw_phone: str) -> str:
    
    cleaned = raw_phone.strip()
    has_plus = cleaned.startswith("+")
    digits = re.sub(r"\D", "", cleaned)

    if not digits:
        raise ValueError("Некорректный формат номера телефона")

    if not has_plus:
        if len(digits) == 11 and digits.startswith("8"):
            digits = "7" + digits[1:]
        elif len(digits) == 10 and digits.startswith("9"):
            digits = "7" + digits

    normalized = f"+{digits}"
    if not _E164_RE.match(normalized):
        raise ValueError("Номер телефона должен содержать от 10 до 15 цифр (например, +79123456789)")
    return normalized


def validate_name(raw_name: str) -> str:
    cleaned = " ".join(raw_name.split())
    if len(cleaned) < 2 or len(cleaned) > 100:
        raise ValueError("Имя должно содержать от 2 до 100 символов")
    if not _NAME_RE.match(cleaned):
        raise ValueError("Имя может содержать только буквы, пробелы, дефис и точку")
    return cleaned
