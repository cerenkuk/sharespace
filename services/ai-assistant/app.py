import re
from datetime import date, timedelta
from typing import Optional, List
from fastapi import FastAPI
from pydantic import BaseModel

app = FastAPI(title="ShareSpace AI Need Assistant", version="1.0.0")


class ExtractIntentRequest(BaseModel):
    query: str
    city: Optional[str] = None


class ExtractIntentResponse(BaseModel):
    categorySlug: Optional[str] = None
    categoryName: Optional[str] = None
    keywords: List[str] = []
    maxDailyBudget: Optional[float] = None
    durationDays: Optional[int] = None
    startDate: Optional[str] = None
    endDate: Optional[str] = None
    city: Optional[str] = None


CATEGORY_RULES = [
    ("kamp-outdoor", "Kamp & Outdoor", ["kamp", "çadır", "cadir", "uyku tulumu", "mat", "termos", "sırt çantası", "kamp sandalyesi"]),
    ("fotograf-kamera", "Fotoğraf & Kamera", ["kamera", "fotoğraf", "fotograf", "lens", "drone", "tripod", "gopro", "gimbal", "ışık"]),
    ("el-aletleri", "El Aletleri & Tamirat", ["matkap", "tamir", "vida", "testere", "merdiven", "taşlama", "kaynak", "anahtar takımı"]),
    ("elektronik", "Elektronik & Projeksiyon", ["projeksiyon", "hoparlör", "konsol", "playstation", "ps5", "xbox", "mikrofon", "ses sistemi"]),
    ("spor-hobi", "Spor & Hobi", ["bisiklet", "kayak", "snowboard", "tenis", "raket", "gitar", "org", "çello", "paten"]),
    ("ev-etkinlik", "Ev & Etkinlik", ["masa", "sandalye", "sunum", "kahve makinesi", "ütü", "buharlı", "temizlik", "halı yıkama"]),
]

STOP_WORDS = {
    "için", "icin", "lazım", "lazim", "istiyorum", "arıyorum", "ariyorum",
    "günlük", "gunluk", "kiralık", "kiralik", "bir", "ve", "ile", "tl",
    "lira", "altında", "altinda", "civarında", "civarinda", "kadar", "bu", "şu"
}

KNOWN_CITIES = [
    "erzurum", "istanbul", "ankara", "izmir", "bursa", "antalya",
    "trabzon", "rize", "konya", "kayseri", "eskişehir", "samsun"
]


@app.get("/health")
def health():
    return {"status": "ok", "service": "ai-assistant"}


@app.post("/extract-intent", response_model=ExtractIntentResponse)
def extract_intent(req: ExtractIntentRequest):
    text = req.query.strip()
    lower = text.lower()

    matched_slug = None
    matched_name = None
    best_hits = 0

    for slug, name, terms in CATEGORY_RULES:
        hits = sum(1 for t in terms if t in lower)
        if hits > best_hits:
            best_hits = hits
            matched_slug = slug
            matched_name = name

    max_budget = None
    budget_match = re.search(r"(\d+(?:[.,]\d+)?)\s*(?:tl|lira|₺)", lower)
    if budget_match:
        max_budget = float(budget_match.group(1).replace(",", "."))

    duration_days = None
    start_dt = None
    end_dt = None
    today = date.today()

    day_match = re.search(r"(\d+)\s*g[üu]n", lower)
    if day_match:
        duration_days = int(day_match.group(1))
    elif "hafta sonu" in lower or "haftasonu" in lower:
        duration_days = 2
        days_until_saturday = (5 - today.weekday()) % 7
        start_dt = today + timedelta(days=days_until_saturday)
        end_dt = start_dt + timedelta(days=1)
    elif "yarın" in lower or "yarin" in lower:
        duration_days = 1
        start_dt = today + timedelta(days=1)
        end_dt = start_dt

    detected_city = req.city
    for c in KNOWN_CITIES:
        if c in lower:
            detected_city = c.capitalize()
            break

    tokens = re.findall(r"[a-zçğıöşüA-ZÇĞİÖŞÜ0-9]+", lower)
    keywords = []
    for tok in tokens:
        if len(tok) > 2 and tok not in STOP_WORDS and not tok.isdigit():
            if tok not in keywords:
                keywords.append(tok)

    return ExtractIntentResponse(
        categorySlug=matched_slug,
        categoryName=matched_name,
        keywords=keywords[:8],
        maxDailyBudget=max_budget,
        durationDays=duration_days,
        startDate=start_dt.isoformat() if start_dt else None,
        endDate=end_dt.isoformat() if end_dt else None,
        city=detected_city
    )