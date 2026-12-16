# Світло Луцьк (`Волиньобленерго`)

Моніторинг графіків погодинних відключень електроенергії (ГПВ) у Луцьку для черг **3.2** та **6.1**:
- **iPhone (iOS)** — віджет робочого столу через **Scriptable**;
- **Windows 11** — компактний flyout-віджет у системному треї.

---

## Як це працює

Кожні 20 хвилин **GitHub Actions** запускає [`scraper.py`](scraper.py):
1. Отримує посилання на актуальну PNG-таблицю графіка з офіційного API `api-voe-poweron.inneti.net`.
2. Попіксельно зчитує 30-хвилинні слоти для черг `3.2` та `6.1` за допомогою `Pillow`.
3. Оновлює [`schedule.json`](schedule.json).

Пряме посилання на розклад (Raw JSON):

```text
https://raw.githubusercontent.com/Romaq22/Lutsk_svitlo/main/schedule.json
```

---

## iPhone (Scriptable)

1. Встановіть [**Scriptable**](https://apps.apple.com/app/scriptable/id1405459188) з App Store.
2. Створіть новий скрипт і вставте код із [`lutsk_widget.js`](lutsk_widget.js) ([Raw](https://raw.githubusercontent.com/Romaq22/Lutsk_svitlo/main/lutsk_widget.js)).
3. Додайте на екран віджет **Scriptable (Medium)**.
4. У налаштуваннях віджета вкажіть:
   - **Script:** ваш скрипт;
   - **When Interacting:** **Run Script** — тап по віджету перемикає чергу `3.2` ↔ `6.1`.
   - За потреби задайте `3.2` або `6.1` у полі **Parameter**, щоб зафіксувати одну чергу.

---

## Windows 11 (System Tray)

1. Запустіть [`Start-LutskSvitlo.vbs`](Start-LutskSvitlo.vbs) — у системному треї з'явиться іконка блискавки.
2. **Лівий клік** по іконці відкриває/ховає вікно графіка в правому нижньому куті над панеллю задач (закривається кліком поза вікном або клавішею `Esc`).
3. **Правий клік** відкриває меню: оновлення графіка вручну, перемикач **Автозапуск з Windows** та вихід.

---

## Структура репозиторію

| Файл | Призначення |
|---|---|
| [`scraper.py`](scraper.py) | Парсер PNG-таблиці «Волиньобленерго» у `schedule.json` |
| [`schedule.json`](schedule.json) | Актуальні інтервали відключень для черг `3.2` та `6.1` |
| [`.github/workflows/update.yml`](.github/workflows/update.yml) | Автооновлення кожні 20 хв через GitHub Actions |
| [`lutsk_widget.js`](lutsk_widget.js) | Скрипт віджета для iOS Scriptable |
| [`tray_app.ps1`](tray_app.ps1) | Нативний WPF-віджет у системному треї Windows 11 |
| [`Start-LutskSvitlo.vbs`](Start-LutskSvitlo.vbs) | Фоновий запуск трею без консольного вікна |
| [`volynoblenergo_winui_tray.html`](volynoblenergo_winui_tray.html) | Веб-прототип інтерфейсу у стилі WinUI 3 |
