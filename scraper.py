import json
import re
import urllib.request
from datetime import datetime, timezone, timedelta

# Часовой пояс Украины (UTC+2 зимой / UTC+3 летом)
UA_TZ = timezone(timedelta(hours=2))

SOURCES = [
    "https://t.me/s/volynoblenergo",
    "https://energy.volyn.ua/spozhyvacham/perervy-u-elektropostachanni/hrafik-vidkliuchen/"
]

def fetch_html(url):
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
        }
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return resp.read().decode("utf-8", errors="ignore")

def extract_intervals_from_text(text, queue_variants):
    # Берем последние сообщения снизу страницы Telegram, чтобы не зацепить старые посты
    messages = text.split("tgme_widget_message_text")
    recent_block = " ".join(messages[-6:]) if len(messages) > 1 else text

    clean_text = re.sub(r"<br\s*/?>", "\n", recent_block, flags=re.IGNORECASE)
    clean_text = re.sub(r"<[^>]+>", " ", clean_text)
    clean_text = re.sub(r"[ \t]+", " ", clean_text)
    
    intervals = []
    for q in queue_variants:
        pattern = rf"(?:черга|підчерга|ч\.|група)?\s*{re.escape(q)}\b[^\n\d]{{0,35}}((?:\d{{1,2}}[:.]\d{{2}}\s*(?:-|–|—|до)\s*\d{{1,2}}[:.]\d{{2}}[\s,;іта]*)+)"
        matches = re.findall(pattern, clean_text, flags=re.IGNORECASE)
        if matches:
            raw_times = matches[-1]
            found = re.findall(r"(\d{1,2})[:.](\d{2})\s*(?:-|–|—|до)\s*(\d{1,2})[:.](\d{2})", raw_times)
            for sh, sm, eh, em in found:
                pair = f"{int(sh):02d}:{sm}-{int(eh):02d}:{em}"
                if pair not in intervals:
                    intervals.append(pair)
            if intervals:
                return intervals
    return []

def main():
    try:
        with open("schedule.json", "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        data = {"3.1": [], "3.2": [], "6.1": [], "updated_at": ""}

    combined_html = ""
    for url in SOURCES:
        try:
            combined_html += "\n" + fetch_html(url)
        except Exception as e:
            print(f"Ошибка загрузки {url}: {e}")

    if combined_html:
        q31 = extract_intervals_from_text(combined_html, ["3.1", "31"])
        q32 = extract_intervals_from_text(combined_html, ["3.2", "32"])
        q61 = extract_intervals_from_text(combined_html, ["6.1", "61"])

        if q31:
            data["3.1"] = q31
        if q32:
            data["3.2"] = q32
        if q61:
            data["6.1"] = q61

    data["updated_at"] = datetime.now(UA_TZ).strftime("%d.%m %H:%M")

    with open("schedule.json", "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

if __name__ == "__main__":
    main()
