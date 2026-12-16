import io
import json
import urllib.request
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from PIL import Image

try:
    UA_TZ = ZoneInfo("Europe/Kyiv")
except Exception:
    UA_TZ = timezone(timedelta(hours=2))
API_BASE = "https://api-voe-poweron.inneti.net"
TODAY_IMAGE_API = f"{API_BASE}/api/options?option_key=pw_gpv_image_today"

HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
    "Accept": "application/ld+json, application/json, image/png, */*",
    "Referer": "https://voe-poweron.inneti.net/",
}

# Порядок рядків у таблиці Волиньобленерго (0..11)
ALL_QUEUES_ORDER = [
    "1.1", "1.2",
    "2.1", "2.2",
    "3.1", "3.2",
    "4.1", "4.2",
    "5.1", "5.2",
    "6.1", "6.2",
]
TARGET_QUEUES = ["3.1", "3.2", "6.1"]


def fetch_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=20) as resp:
        return resp.read()


def is_white(rgb: tuple[int, int, int]) -> bool:
    return rgb[0] > 235 and rgb[1] > 235 and rgb[2] > 235


def is_off_color(rgb: tuple[int, int, int]) -> bool:
    # Темно-синя клітинка ("ВІДСУТНЄ ЕЛЕКТРОПОСТАЧАННЯ", ~68,110,155)
    # проти світло-сірої ("НАЯВНЕ ЕЛЕКТРОПОСТАЧАННЯ", ~185,200,215)
    return rgb[0] < 130 and rgb[2] > 120


def find_segments(pixels: list[tuple[int, int, int]], min_len: int = 25) -> list[tuple[int, int]]:
    segs: list[tuple[int, int]] = []
    start = None
    for i, px in enumerate(pixels):
        if not is_white(px):
            if start is None:
                start = i
        else:
            if start is not None:
                if i - start >= min_len:
                    segs.append((start, i - 1))
                start = None
    if start is not None and len(pixels) - start >= min_len:
        segs.append((start, len(pixels) - 1))
    return segs


def slots_to_intervals(slots: list[bool]) -> list[str]:
    intervals: list[str] = []
    start_idx = None
    for i, is_off in enumerate(slots):
        if is_off and start_idx is None:
            start_idx = i
        elif not is_off and start_idx is not None:
            intervals.append(f"{fmt_slot(start_idx)}-{fmt_slot(i)}")
            start_idx = None
    if start_idx is not None:
        intervals.append(f"{fmt_slot(start_idx)}-{fmt_slot(len(slots))}")
    return intervals


def fmt_slot(slot_idx: int) -> str:
    mins = slot_idx * 30
    h = mins // 60
    m = mins % 60
    return f"{h:02d}:{m:02d}"


def parse_gpv_image(png_bytes: bytes) -> dict[str, list[str]]:
    im = Image.open(io.BytesIO(png_bytes)).convert("RGB")
    w, h = im.size

    # Знаходимо X-координати 24 колонок часу по рядку всередині верхньої таблиці
    sample_y = None
    for y in range(int(h * 0.18), int(h * 0.45), 5):
        row_px = [im.getpixel((x, y)) for x in range(w)]
        cols = find_segments(row_px, min_len=30)
        if len(cols) == 26:
            sample_y = y
            time_cols = cols[-24:]
            break

    if sample_y is None:
        raise RuntimeError("Не вдалося знайти 24 колонки часу на зображенні ГПВ")

    # Знаходимо Y-координати 26 рядків (заголовок + 12 черг для кожної з 2 таблиць)
    mid_x = (time_cols[0][0] + time_cols[0][1]) // 2
    col_px = [im.getpixel((mid_x, y)) for y in range(h)]
    rows = find_segments(col_px, min_len=30)

    if len(rows) < 26:
        raise RuntimeError(f"Очікувалось 26 рядків таблиць, знайдено {len(rows)}")

    # Беремо 26 рядків (перші 13 — 00:00..12:00, наступні 13 — 12:00..24:00)
    top_rows = rows[1:13]
    bottom_rows = rows[14:26]

    result: dict[str, list[str]] = {}
    for q in TARGET_QUEUES:
        q_idx = ALL_QUEUES_ORDER.index(q)
        slots: list[bool] = []

        for table_rows in (top_rows, bottom_rows):
            y0, y1 = table_rows[q_idx]
            cy = (y0 + y1) // 2
            for x0, x1 in time_cols:
                cx = (x0 + x1) // 2
                slots.append(is_off_color(im.getpixel((cx, cy))))

        result[q] = slots_to_intervals(slots)

    return result


def main() -> None:
    try:
        with open("schedule.json", "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        data = {q: [] for q in TARGET_QUEUES}
        data["updated_at"] = ""

    raw_api = fetch_bytes(TODAY_IMAGE_API).decode("utf-8")
    api_json = json.loads(raw_api)
    members = api_json.get("hydra:member") or []
    if not members or not members[0].get("value"):
        print("Зображення графіка на сьогодні не знайдено в API.")
        data["updated_at"] = datetime.now(UA_TZ).strftime("%d.%m %H:%M")
    else:
        img_path = members[0]["value"]
        img_url = img_path if img_path.startswith("http") else f"{API_BASE}{img_path}"
        png_bytes = fetch_bytes(img_url)
        parsed = parse_gpv_image(png_bytes)
        for q in TARGET_QUEUES:
            data[q] = parsed[q]

        api_date = members[0].get("date")
        if api_date:
            try:
                dt = datetime.fromisoformat(api_date).astimezone(UA_TZ)
                data["updated_at"] = dt.strftime("%d.%m %H:%M")
            except Exception:
                data["updated_at"] = datetime.now(UA_TZ).strftime("%d.%m %H:%M")
        else:
            data["updated_at"] = datetime.now(UA_TZ).strftime("%d.%m %H:%M")

    with open("schedule.json", "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

    print("Оновлено schedule.json:", json.dumps(data, ensure_ascii=False))


if __name__ == "__main__":
    main()
