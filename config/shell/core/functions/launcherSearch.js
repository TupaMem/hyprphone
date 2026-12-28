.pragma library

// The drawer's search and the dock's first apps as plain rules. No QML in here, so
// tests/launcher_search.js runs it with node.

// ── Words ──
// Everyday words for what the shell calls otherwise, by the name it has in the code. The
// names themselves and their translations are searched anyway.
var WORDS = {
    // pages and sections of Settings
    "Network": ["internet", "wifi", "интернет", "сеть", "вайфай", "вай-фай"],
    "Mobile network": ["sim", "интернет", "сим-карта", "симка", "мобильный интернет", "оператор"],
    "Bluetooth": ["headphones", "блютуз", "наушники"],
    "Audio": ["sound", "volume", "звук", "громкость"],
    "Sounds": ["ringtone", "звук", "мелодия", "рингтон"],
    "Display": ["screen", "экран", "дисплей"],
    "Brightness": ["screen", "яркость", "экран"],
    "Interface size": ["zoom", "масштаб", "размер"],
    "Battery": ["power", "charge", "батарея", "аккумулятор", "зарядка"],
    "Lock screen": ["pin", "password", "security", "блокировка", "пароль", "пин"],
    "Customize": ["appearance", "personalize", "внешний вид", "оформление"],
    "Notifications": ["shade", "pop-ups", "уведомления", "шторка"],
    "Home screen": ["desktop", "dock", "рабочий стол", "главный экран"],
    "Volume": ["sound", "loudness", "громкость", "звук"],
    "Wallpaper": ["background", "picture", "обои", "фон"],
    "Colors": ["accent", "theme", "цвета", "тема"],
    "Typography": ["font", "text", "шрифт"],
    "Status Bar": ["clock", "строка состояния"],
    "Dock": ["док", "панель"],
    "Launcher": ["apps", "меню приложений"],
    "Widgets": ["виджеты"],
    "Weather": ["погода"],
    "System": ["система"],
    "Date & Time": ["clock", "дата", "время", "часы"],
    "Language": ["locale", "язык"],
    "Disk Monitoring": ["storage", "memory", "память", "хранилище", "диск"],
    "About": ["version", "phone", "о телефоне", "версия"],
    "Shell Update": ["update", "обновление"],
    // quick settings
    "Wi-Fi": ["internet", "wireless", "вайфай", "вай-фай", "интернет"],
    "Mobile data": ["internet", "cellular", "мобильный интернет", "мобильные данные"],
    "Hotspot": ["tethering", "точка доступа", "раздать интернет"],
    "Airplane mode": ["flight mode", "режим полёта", "авиарежим"],
    "Auto-rotate": ["orientation", "поворот", "автоповорот"],
    "Flashlight": ["torch", "light", "фонарик"],
    "Battery saver": ["power saving", "экономия заряда", "энергосбережение"],
    "Do not disturb": ["dnd", "silent", "mute", "не беспокоить", "без звука"],
    "Dark theme": ["dark mode", "light mode", "night", "тёмная тема", "светлая тема"],
    "Night light": ["blue light", "night mode", "eye care", "защита глаз", "ночной режим", "тёплый экран"],
    "Keep awake": ["caffeine", "не гасить экран"],
    "Screenshot": ["screen capture", "скриншот", "снимок экрана"],
    "Screen record": ["video", "capture", "запись экрана"],
    "Sound": ["mute", "volume", "звук"],
    "Microphone": ["mic", "mute", "микрофон"],
    "Identify music": ["shazam", "song", "распознать музыку", "шазам"],
    // actions and the shell's own screens
    "Screenshots": ["gallery", "pictures", "скриншоты", "снимки экрана", "галерея"],
    "Power menu": ["restart", "reboot", "shut down", "shutdown", "turn off", "power off", "log out", "logout",
        "restart shell", "перезагрузка", "перезагрузить", "выключить", "выключение", "выйти"],
    "Lock Screen": ["lock", "заблокировать"],
    "Clock and Calendar": ["alarm", "timer", "stopwatch", "часы", "календарь", "будильник", "таймер", "секундомер"],
    "Open Settings": ["preferences", "настройки"],
    "System Monitor": ["processes", "memory", "процессы"],
    "Set Volume...": ["sound", "громкость", "звук"],
    "Set Brightness...": ["screen", "яркость"]
};
function wordsFor(name) { return WORDS[name] || []; }

function plain(text) { return String(text || "").toLowerCase().replace(/ё/g, "е").trim(); }
function tokens(text) {
    const parts = plain(text).split(/[\s\/_.,:;()&"'«»·]+/);
    const out = [];
    for (const p of parts) {
        if (p === "") continue;
        out.push(p);
        // "wi-fi" is found as "wifi", as "wi" and as "fi"
        if (p.indexOf("-") > 0) out.push(p.replace(/-/g, ""), ...p.split("-").filter(s => s !== ""));
    }
    return out;
}

// one letter wrong, missing, extra, or two swapped
function nearly(a, b) {
    if (a === b) return true;
    if (Math.abs(a.length - b.length) > 1) return false;
    let i = 0;
    while (i < a.length && i < b.length && a[i] === b[i]) i++;
    if (a.length === b.length)
        return a.slice(i + 1) === b.slice(i + 1) || (a[i] === b[i + 1] && a[i + 1] === b[i] && a.slice(i + 2) === b.slice(i + 2));
    return a.length > b.length ? a.slice(i + 1) === b.slice(i) : a.slice(i) === b.slice(i + 1);
}

// How well a text answers the query, 0 when it does not: every word typed has to begin a
// word of the text. Few steps on purpose, so that what is used more can decide within one.
var EXACT = 5, STARTS = 4, WORD = 3, TYPO = 1;
function score(query, text) {
    const q = plain(query), t = plain(text);
    if (q === "" || t === "") return 0;
    if (t === q || t.replace(/-/g, "") === q) return EXACT;
    if (t.startsWith(q)) return STARTS;
    const have = tokens(t);
    let typo = false;
    for (const w of tokens(q)) {
        if (have.some(h => h.startsWith(w))) continue;
        if (w.length < 5 || !have.some(h => nearly(w, h) || nearly(w, h.slice(0, w.length)))) return 0;
        typo = true;
    }
    return typo ? TYPO : WORD;
}
// the best of several texts
function best(query, texts) {
    let top = 0;
    for (const t of texts) top = Math.max(top, score(query, t));
    return top;
}
// by its name first, by other words for it second: 0 or 1..10
function rank(query, names, words) {
    const name = best(query, names);
    return name > TYPO ? name + 5 : Math.max(name, best(query, words));
}
// items: [{ names, words, ... }]; those that answer the query, best first, of equal ones
// the shorter name ("Wallpaper" before "Wallpaper Slideshow"), then as they came
function find(query, items) {
    return items.map((item, i) => ({ item, i, rank: rank(query, item.names, item.words) }))
        .filter(r => r.rank > 0)
        .sort((a, b) => b.rank - a.rank || a.item.names[0].length - b.item.names[0].length || a.i - b.i);
}

// "volume 40", "яркость 70%": { what: "volume" | "brightness", percent } or null
function level(query) {
    const m = plain(query).match(/^(vol|volume|громкость|bri|brightness|яркость)\s+(\d{1,3})\s*%?$/);
    if (!m || Number(m[2]) > 100) return null;
    return { what: /^(vol|громк)/.test(m[1]) ? "volume" : "brightness", percent: Number(m[2]) };
}

// ── The dock before the user has pinned anything ──
// What a phone has there: calls, messages, the web, files, a terminal; one app each, the
// known ones first, then whatever says it is of that kind.
var ROLES = [
    { ids: ["org.gnome.calls", "org.kde.phone.dialer", "org.kde.plasma.dialer"], categories: ["Telephony", "TelephonyTools"] },
    { ids: ["sm.puri.chatty", "org.kde.spacebar", "org.telegram.desktop"], categories: ["InstantMessaging", "Chat"] },
    { ids: ["firefox", "org.mozilla.firefox", "chromium", "org.chromium.chromium"], categories: ["WebBrowser"] },
    { ids: ["org.gnome.nautilus", "org.kde.dolphin", "thunar", "pcmanfm-qt", "pcmanfm"], categories: ["FileManager"] },
    { ids: ["kitty", "foot", "org.gnome.console", "alacritty"], categories: ["TerminalEmulator"] }
];
// apps: [{ id, name, categories }] -> ids
function dockApps(apps) {
    const taken = [];
    for (const role of ROLES) {
        const free = apps.filter(a => taken.indexOf(a.id) < 0);
        let app = null;
        for (const id of role.ids) app = app || free.find(a => a.id.toLowerCase() === id);
        app = app || free.filter(a => (a.categories || []).some(c => role.categories.indexOf(c) >= 0))
            .sort((a, b) => a.name.localeCompare(b.name))[0];
        if (app) taken.push(app.id);
    }
    return taken;
}

// The pin next to the one that moves, among those that are seen: pins of apps that are not
// installed stay in the list, but moving past them would look like nothing happened.
// -> the new list, or null when there is no way further
function movePin(pins, seen, id, direction) {
    const beside = seen[seen.indexOf(id) + direction];
    if (seen.indexOf(id) < 0 || beside === undefined) return null;
    const next = pins.filter(p => p !== id);
    next.splice(next.indexOf(beside) + (direction > 0 ? 1 : 0), 0, id);
    return next;
}
