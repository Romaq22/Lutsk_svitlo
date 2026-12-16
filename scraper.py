import base64
import json
import os
import re
import ssl
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone, timedelta

UA_TZ = timezone(timedelta(hours=2))
SITE_URL = "https://energy.volyn.ua/spozhyvacham/perervy-u-elektropostachanni/hrafik-vidkliuchen/"

SSL_CTX = ssl.create_default_context()
SSL_CTX.check_hostname = False
SSL_CTX.verify_mode = ssl.CERT_NONE

def fetch_bytes(url):
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            "Referer": SITE_URL
        }
    )
    with urllib.request.urlopen(req, timeout=25, context=SSL_CTX) as resp:
        return resp.read()

def parse_image_with_gemini(img_bytes, api_key):
    b64_img = base64.b64encode(img_bytes).decode("utf-8")
    url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key={api_key}"

    prompt = (
        "На изображении график почасовых отключений (ГПВ) Волыньобленерго. "
        "Картинка состоит из двух таблиц: верхняя 00:00-12:00 и нижняя 12:00-24:00. "
        "Каждый столбец в таблице — это интервал 30 минут (например, столбец 10:00 означает 10:00-10:30, столбец 10:30 означает 10:30-11:00). "
        "Слева указаны Черга (1..6) и Підчерга (1 или 2). Например, Черга 3 Підчерга 1 — это 3.1. "
        "Тёмно-синие закрашенные ячейки означают ОТКЛЮЧЕНИЕ света. "
        "Объедини соседние синие ячейки в непрерывные интервалы (например, если закрашены ячейки 10:00, 10:30, 11:00, 11:30 — это '10:00-12:00'). "
        "Верни ТОЛЬКО валидный JSON строго для очередей 3.1, 3.2 и 6.1 в формате: "
        '{"3.1": ["18:00-21:00"], "3.2": ["10:00-12:00"], "6.1": []}.'
    )

    payload = {
        "contents": [{
            "parts": [
                {"text": prompt},
                {"inline_data": {"mime_type": "image/png", "data": b64_img}}
            ]
        }],
        "generationConfig": {
            "responseMimeType": "application/json"
        }
    }

    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"}
    )
    try:
        with urllib.request.urlopen(req, timeout=35) as resp:
            res = json.loads(resp.read().decode("utf-8"))
            text = res["candidates"][0]["content"]["parts"][0]["text"]
            print("Ответ Gemini:", text)
            return json.loads(text)
    except urllib.error.HTTPError as e:
        print(f"Gemini HTTP Error {e.code}: {e.read().decode('utf-8', errors='ignore')}")
        return None

def main():
    try:
        with open("schedule.json", "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        data = {"3.1": [], "3.2": [], "6.1": [], "updated_at": ""}

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    print("GEMINI_API_KEY найден:", bool(api_key))

    html = fetch_bytes(SITE_URL).decode("utf-8", errors="ignore")
    raw_imgs = re.findall(r'<img[^>]+src=["\']([^"\']+\.(?:png|jpg|jpeg|webp)[^"\']*)["\']', html, flags=re.IGNORECASE)

    candidate_urls = []
    for src in raw_imgs:
        full_url = urllib.parse.urljoin(SITE_URL, src)
        if not any(skip in full_url.lower() for skip in ["logo", "icon", "banner", "facebook", "telegram", "viber"]):
            if full_url not in candidate_urls:
                candidate_urls.append(full_url)

    print("Найдено картинок на сайте:", candidate_urls)

    if api_key and candidate_urls:
        for img_url in candidate_urls:
            try:
                print("Скачиваю:", img_url)
                img_bytes = fetch_bytes(img_url)
                if len(img_bytes) < 15000:
                    continue
                parsed = parse_image_with_gemini(img_bytes, api_key)
                if parsed and any(k in parsed for k in ["3.1", "3.2", "6.1"]):
                    data["3.1"] = parsed.get("3.1", [])
                    data["3.2"] = parsed.get("3.2", [])
                    data["6.1"] = parsed.get("6.1", [])
                    break
            except Exception as e:
                print(f"Ошибка при обработке {img_url}: {e}")

    data["updated_at"] = datetime.now(UA_TZ).strftime("%d.%m %H:%M")

    with open("schedule.json", "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

if __name__ == "__main__":
    main()
