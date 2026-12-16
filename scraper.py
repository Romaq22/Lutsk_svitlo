import base64
import json
import os
import urllib.error
import urllib.request
from datetime import datetime, timezone, timedelta
from playwright.sync_api import sync_playwright

UA_TZ = timezone(timedelta(hours=2))
SITE_URL = "https://energy.volyn.ua/spozhyvacham/perervy-u-elektropostachanni/hrafik-vidkliuchen/"

def parse_image_with_gemini(img_bytes, api_key):
    b64_img = base64.b64encode(img_bytes).decode("utf-8")
    url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key={api_key}"

    prompt = (
        "На изображении таблица графика почасовых отключений (ГПВ) Волыньобленерго. "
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

def get_schedule_image_bytes():
    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        context = browser.new_context(
            user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
            viewport={"width": 1440, "height": 1800},
            locale="uk-UA"
        )
        page = context.new_page()
        page.goto(SITE_URL, wait_until="networkidle", timeout=45000)
        page.wait_for_timeout(3000)

        imgs = page.locator("img")
        best_img = None
        max_area = 0
        for i in range(imgs.count()):
            el = imgs.nth(i)
            box = el.bounding_box()
            if box and box["width"] > 300 and box["height"] > 200:
                area = box["width"] * box["height"]
                if area > max_area:
                    max_area = area
                    best_img = el

        if best_img:
            print(f"Найдена таблица размером {max_area} px")
            img_bytes = best_img.screenshot()
        else:
            print("Картинка отдельно не найдена, делаю скриншот страницы")
            img_bytes = page.screenshot(full_page=True)

        browser.close()
        return img_bytes

def main():
    try:
        with open("schedule.json", "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        data = {"3.1": [], "3.2": [], "6.1": [], "updated_at": ""}

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if api_key:
        try:
            img_bytes = get_schedule_image_bytes()
            parsed = parse_image_with_gemini(img_bytes, api_key)
            if parsed and any(k in parsed for k in ["3.1", "3.2", "6.1"]):
                data["3.1"] = parsed.get("3.1", [])
                data["3.2"] = parsed.get("3.2", [])
                data["6.1"] = parsed.get("6.1", [])
        except Exception as e:
            print("Ошибка браузера/парсинга:", e)

    data["updated_at"] = datetime.now(UA_TZ).strftime("%d.%m %H:%M")

    with open("schedule.json", "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

if __name__ == "__main__":
    main()
