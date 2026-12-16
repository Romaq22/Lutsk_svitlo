// Variables used by Scriptable.
// These must be at the very top of the file. Do not edit.
// icon-color: yellow; icon-glyph: bolt;

// === НАЛАШТУВАННЯ ===
const CONFIG = {
  apiUrl: "https://raw.githubusercontent.com/Romaq22/Lutsk_svitlo/main/schedule.json",
  queues: ["3.1", "3.2", "6.1"],
  defaultQueue: "3.2",
  city: "Луцьк"
};

const fm = FileManager.local();
const docsDir = fm.documentsDirectory();
const statePath = fm.joinPath(docsDir, "lutsk_active_queue.txt");
const cachePath = fm.joinPath(docsDir, "lutsk_schedule_cache.json");

function getActiveQueue() {
  if (args.widgetParameter) {
    const p = args.widgetParameter.trim();
    if (p === "31" || p === "3.1") return "3.1";
    if (p === "32" || p === "3.2") return "3.2";
    if (p === "61" || p === "6.1") return "6.1";
  }
  if (fm.fileExists(statePath)) {
    const saved = fm.readString(statePath).trim();
    if (CONFIG.queues.includes(saved)) return saved;
  }
  return CONFIG.defaultQueue;
}

function cycleQueue(current) {
  const idx = CONFIG.queues.indexOf(current);
  const next = CONFIG.queues[(idx + 1) % CONFIG.queues.length];
  fm.writeString(statePath, next);
  return next;
}

function timeToMinutes(str) {
  const [h, m] = str.split(":").map(Number);
  return h * 60 + m;
}

function minutesToDuration(mins) {
  const h = Math.floor(mins / 60);
  const m = mins % 60;
  if (h === 0) return `${m} хв`;
  if (m === 0) return `${h} год`;
  return `${h} год ${m} хв`;
}

async function fetchData() {
  // 1. Завантаження з GitHub Raw schedule.json (додаємо ?t= щоб обійти кеш CDN)
  try {
    const sep = CONFIG.apiUrl.includes("?") ? "&" : "?";
    const req = new Request(`${CONFIG.apiUrl}${sep}t=${Math.floor(Date.now() / 60000)}`);
    req.timeoutInterval = 10;
    const json = await req.loadJSON();
    if (json) {
      fm.writeString(cachePath, JSON.stringify(json));
      return json;
    }
  } catch (e) {
    // Переходимо до офлайн-кешу
  }

  // 2. Офлайн-кеш на випадок відсутності мережі
  if (fm.fileExists(cachePath)) {
    try {
      const cached = JSON.parse(fm.readString(cachePath));
      cached.updated_at = `${cached.updated_at || ""} (кеш)`.trim();
      return cached;
    } catch (e) {
      return null;
    }
  }

  return null;
}

function analyzeSchedule(intervals) {
  const now = new Date();
  const currentMins = now.getHours() * 60 + now.getMinutes();

  const parsed = (intervals || [])
    .map(range => {
      const [startStr, endStr] = range.split("-");
      return {
        raw: range,
        start: timeToMinutes(startStr),
        end: timeToMinutes(endStr)
      };
    })
    .sort((a, b) => a.start - b.start);

  for (const item of parsed) {
    if (currentMins >= item.start && currentMins < item.end) {
      return {
        isOff: true,
        minsLeft: item.end - currentMins,
        nextTime: item.raw.split("-")[1],
        parsed
      };
    }
  }

  for (const item of parsed) {
    if (item.start > currentMins) {
      return {
        isOff: false,
        minsLeft: item.start - currentMins,
        nextTime: item.raw.split("-")[0],
        parsed
      };
    }
  }

  const firstTomorrow = parsed.length > 0 ? parsed[0] : null;
  return {
    isOff: false,
    minsLeft: firstTomorrow ? (1440 - currentMins + firstTomorrow.start) : null,
    nextTime: firstTomorrow ? firstTomorrow.raw.split("-")[0] : null,
    parsed
  };
}

async function createWidget(activeQueue) {
  const widget = new ListWidget();
  widget.backgroundColor = new Color("#1C1C1E");
  widget.setPadding(14, 16, 14, 16);

  const data = await fetchData();
  const intervals = data && Array.isArray(data[activeQueue]) ? data[activeQueue] : [];
  const updatedAt = data && data.updated_at ? data.updated_at : "офлайн";
  const state = analyzeSchedule(intervals);

  // 1. Верхній рядок: черги 3.1 / 3.2 / 6.1 та статус
  const header = widget.addStack();
  header.layoutHorizontally();
  header.centerAlignContent();

  CONFIG.queues.forEach((q, idx) => {
    const badge = header.addText(q);
    const isActive = q === activeQueue;
    badge.font = isActive ? Font.boldSystemFont(13) : Font.regularSystemFont(13);
    badge.textColor = isActive ? Color.white() : new Color("#636366");

    if (idx < CONFIG.queues.length - 1) {
      const sep = header.addText("  /  ");
      sep.font = Font.regularSystemFont(12);
      sep.textColor = new Color("#48484A");
    }
  });

  header.addSpacer();

  const statusBadge = header.addText(state.isOff ? "НЕМАЄ" : "Є СВІТЛО");
  statusBadge.font = Font.boldSystemFont(11);
  statusBadge.textColor = state.isOff ? new Color("#FF453A") : new Color("#32D74B");

  widget.addSpacer(8);

  // 2. Головний таймер
  const timerLabel = state.minsLeft !== null
    ? `${state.isOff ? "Увімкнуть через" : "Вимкнуть через"} ${minutesToDuration(state.minsLeft)}`
    : (data ? "Відключень не заплановано" : "Помилка завантаження");

  const mainTxt = widget.addText(timerLabel);
  mainTxt.font = Font.boldSystemFont(18);
  mainTxt.textColor = Color.white();
  mainTxt.minimumScaleFactor = 0.8;

  widget.addSpacer(2);
  const subInfo = state.nextTime
    ? `О ${state.nextTime}  •  оновлено ${updatedAt}`
    : `${CONFIG.city}  •  оновлено ${updatedAt}`;
  const subTxt = widget.addText(subInfo);
  subTxt.font = Font.regularSystemFont(12);
  subTxt.textColor = new Color("#AEAEB2");

  widget.addSpacer(12);

  // 3. 24-годинна шкала
  const barStack = widget.addStack();
  barStack.layoutHorizontally();
  barStack.spacing = 2;

  const nowHour = new Date().getHours();

  for (let h = 0; h < 24; h++) {
    const slot = barStack.addStack();
    slot.size = new Size(0, 8);
    slot.cornerRadius = 2;

    const hourMid = h * 60 + 30;
    const isHourOff = state.parsed.some(p => hourMid >= p.start && hourMid < p.end);

    if (h === nowHour) {
      slot.backgroundColor = new Color("#FFFFFF");
    } else if (isHourOff) {
      slot.backgroundColor = new Color("#FF453A", 0.78);
    } else {
      slot.backgroundColor = new Color("#3A3A3C");
    }
  }

  widget.addSpacer(10);

  // 4. Нижній рядок: список інтервалів
  const footer = widget.addStack();
  footer.layoutHorizontally();

  const intervalsStr = intervals.length > 0 ? intervals.join("  ") : "Без відключень";
  const footerTxt = footer.addText(intervalsStr);
  footerTxt.font = new Font("Menlo", 11);
  footerTxt.textColor = new Color("#8E8E93");
  footerTxt.lineLimit = 1;

  widget.refreshAfterDate = new Date(Date.now() + 15 * 60 * 1000);
  return widget;
}

// === ЗАПУСК ===
let currentQueue = getActiveQueue();

if (config.runsInWidget) {
  const w = await createWidget(currentQueue);
  Script.setWidget(w);
} else {
  currentQueue = cycleQueue(currentQueue);
  const w = await createWidget(currentQueue);
  Script.setWidget(w);
  await w.presentMedium();
}

Script.complete();
