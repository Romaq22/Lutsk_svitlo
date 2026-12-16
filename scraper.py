import base64
import json
import os
import re
import urllib.request
from datetime import datetime, timezone, timedelta

UA_TZ = timezone(timedelta(hours=2))
TG_URL = "https://t.me/s/volynoblenergo"

def fetch_bytes(url):
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"}
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        return resp.read()

def parse_image_with_gemini(img_bytes, api_key):
    b64_img = base64.b64encode(img_bytes).decode("utf-8")
    url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key={api_key}"
    
    prompt = (
        "Это таблица графика почасовых отключений электроэнергии (ГПВ) Волыньобленерго. "
        "Определи интервалы времени, когда СВЕТА НЕТ (закрашенные/красные/темные ячейки или текст с часами отключения) "
        "для очередей 3.1, 3.2 и 6.1. "
        "Верни ТОЛЬКО валидный JSON без markdown-обертки строго в формате: "
        '{"3.1": ["08:00-12:00"], "3.2": ["12:00-16:00"], "6.1": []}. '
        "Если на картинке не график отключений, верни пустые массивы."
    )

    payload = {
        "contents": [{
            "parts": [
                {"text": prompt},
                {"inline_data": {"mime_type": "image/jpeg", "data": b64_img}}
            ]
        }]
    }

    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"}
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        res = json.loads(resp.read().decode("utf-8"))
        text = res["candidates"][0]["content"]["parts"][0]["text"]
        text = re.sub(r"```json|```", "", text).strip()
        return json.loads(text)

def main():
    try:
        with open("schedule.json", "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        data = {"3.1": [], "3.2": [], "6.1": [], "updated_at": ""}

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    html = fetch_bytes(TG_URL).decode("utf-8", errors="ignore")

    # Ищем ссылки на картинки в постах Telegram
    img_urls = re.findall(r"background-image:url\('(https://[^']+)'\)", html)

    if api_key and img_urls:
        # Проверяем 3 самые свежие картинки снизу страницы
        for img_url in reversed(img_urls[-3:]):
            try:
                img_bytes = fetch_bytes(img_url)
                parsed = parse_image_with_gemini(img_bytes, api_key)
                if any(parsed.get(q) for q in ["3.1", "3.2", "6.1"]):
                    data["3.1"] = parsed.get("3.1", [])
                    data["3.2"] = parsed.get("3.2", [])
                    data["6.1"] = parsed.get("6.1", [])
                    break
            except Exception as e:
                print(f"Ошибка разбора фото {img_url}: {e}")

    data["updated_at"] = datetime.now(UA_TZ).strftime("%d.%m %H:%M")

    with open("schedule.json", "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

if __name__ == "__main__":
    main()
