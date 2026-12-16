# Світло Луцьк — Моніторинг графіків «Волиньобленерго»

Мінімалістична система відстеження графіків погодинних відключень електроенергії (ГПВ) у м. Луцьк для черг **3.2** та **6.1**.

---

## Як це працює

1. **GitHub Actions (`scraper.py` + `.github/workflows/update.yml`)**
   Кожні 20 хвилин звертається до офіційного API `api-voe-poweron.inneti.net`, завантажує актуальну PNG-таблицю графіка на сьогодні, попиксельно розпізнає клітинки для черг `3.2` та `6.1` за допомогою `Pillow` і оновлює [`schedule.json`](schedule.json).
2. **Пряме посилання на дані (Raw JSON):**
   ```text
   https://raw.githubusercontent.com/Romaq22/Lutsk_svitlo/main/schedule.json
   ```

---

## 1. Віджет для iPhone (iOS Scriptable)

Файл скрипта: [`lutsk_widget.js`](lutsk_widget.js)
Пряме посилання: `https://raw.githubusercontent.com/Romaq22/Lutsk_svitlo/main/lutsk_widget.js`

### Встановлення:
1. Встановіть безкоштовний додаток **Scriptable** з App Store.
2. Створіть новий скрипт (наприклад, `Світло Луцьк`) і вставте в нього код із [`lutsk_widget.js`](lutsk_widget.js).
3. Додайте середній віджет (**Medium**) Scriptable на екран «Додому» iOS.
4. У налаштуваннях віджета:
   - **Script:** виберіть `Світло Луцьк`.
   - **When Interacting:** виберіть **Run Script** — тоді кожен тап по віджету перемикатиме чергу між **3.2** та **6.1**.
   - *(Опціонально)* У полі **Parameter** можна жорстко зафіксувати `3.2` або `6.1`.

---

## 2. Віджет для Windows 11 (System Tray Flyout)

Файли: [`tray_app.ps1`](tray_app.ps1) та [`Start-LutskSvitlo.vbs`](Start-LutskSvitlo.vbs)

### Запуск:
- Запустіть [`Start-LutskSvitlo.vbs`](Start-LutskSvitlo.vbs) — у системному треї Windows 11 з'явиться іконка блискавки (за потреби перетягніть її з прихованих значків `^` на панель задач).
- **Лівий клік** по іконці відкриває компактне вікно у правому нижньому куті над панеллю задач (закривається кліком повз або клавішею `Esc`).
- **Правий клік** — меню: *Показати графік*, *Оновити зараз*, *Автозапуск з Windows*, *Вихід*.
- У репозиторії також є веб-прототип інтерфейсу [`volynoblenergo_winui_tray.html`](volynoblenergo_winui_tray.html).
