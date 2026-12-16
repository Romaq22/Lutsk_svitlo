# Світло Луцьк — Мониторинг отключений (Волиньобленерго)

## О проекте
Минималистичная система отслеживания графиков почасовых отключений света (ГПВ) в г. Луцк для очередей **3.2** и **6.1**:
- **iPhone (iOS)** — виджет рабочего стола в приложении **Scriptable** (переключение `3.2` ↔ `6.1` по нажатию).
- **Windows 11** — нативный виджет в системном трее с компактным окном над панелью задач.

---

## Как обновляются данные

Каждые 20 минут **GitHub Actions** запускает [`scraper.py`](scraper.py):
1. Запрашивает ссылку на сегодняшнюю PNG-таблицу из официального API `api-voe-poweron.inneti.net`.
2. Попиксельно распознаёт 30-минутные интервалы для очередей `3.2` и `6.1` с помощью `Pillow`.
3. Сохраняет результат в [`schedule.json`](schedule.json).

Прямая ссылка на актуальный JSON:

```text
https://raw.githubusercontent.com/Romaq22/Lutsk_svitlo/main/schedule.json
```

---

## Установка на iPhone (Scriptable)

1. Установите [**Scriptable**](https://apps.apple.com/app/scriptable/id1405459188) из App Store.
2. Создайте новый скрипт и вставьте код из [`lutsk_widget.js`](lutsk_widget.js) ([Raw](https://raw.githubusercontent.com/Romaq22/Lutsk_svitlo/main/lutsk_widget.js)).
3. Добавьте на экран «Домой» средний виджет **Scriptable (Medium)**.
4. В настройках виджета выберите:
   - **Script:** созданный скрипт;
   - **When Interacting:** **Run Script** (каждый тап переключает очередь `3.2` ↔ `6.1`).
   - При желании укажите `3.2` или `6.1` в поле **Parameter**, чтобы зафиксировать одну очередь.

---

## Установка на Windows 11 (System Tray)

1. Запустите [`Start-LutskSvitlo.vbs`](Start-LutskSvitlo.vbs) — в трее появится иконка молнии.
2. **Левый клик** открывает/скрывает окно с графиком в правом нижнем углу над панелью задач (закрывается кликом мимо или клавишей `Esc`).
3. **Правый клик** открывает меню: ручное обновление, **Автозапуск з Windows** и выход.

---

## Файлы репозитория

| Файл | Назначение |
|---|---|
| [`scraper.py`](scraper.py) | Парсер PNG-таблицы «Волиньобленерго» в `schedule.json` |
| [`schedule.json`](schedule.json) | Актуальные интервалы отключений для очередей `3.2` и `6.1` |
| [`.github/workflows/update.yml`](.github/workflows/update.yml) | Автообновление каждые 20 минут через GitHub Actions |
| [`lutsk_widget.js`](lutsk_widget.js) | Скрипт виджета для iOS Scriptable |
| [`tray_app.ps1`](tray_app.ps1) | Нативный WPF-виджет для системного трея Windows 11 |
| [`Start-LutskSvitlo.vbs`](Start-LutskSvitlo.vbs) | Фоновый запуск трея без окна консоли |
| [`volynoblenergo_winui_tray.html`](volynoblenergo_winui_tray.html) | Веб-прототип интерфейса в стиле WinUI 3 |
