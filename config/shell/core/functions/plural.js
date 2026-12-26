.pragma library

// Which form of a word goes with a number, by the rules of each language. No QML in here,
// so tests/i18n.js runs it with node.

// Index into the forms a translation lists: "%1 minutes": ["%1 minute", "%1 minutes"] in
// English, ["%1 минута", "%1 минуты", "%1 минут"] in Russian.
function form(language, n) {
    n = Math.abs(n);
    if (n !== Math.floor(n)) return language === "ru" || language === "uk" || language === "be" ? 1 : 1e9;
    switch (language) {
    case "ru": case "uk": case "be":
        if (n % 10 === 1 && n % 100 !== 11) return 0;
        if (n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14)) return 1;
        return 2;
    default:
        return n === 1 ? 0 : 1;
    }
}

// `forms` is a list, or one text for a language that does not change the word.
function pick(forms, languageCode, n) {
    if (!Array.isArray(forms)) return forms;
    return forms[Math.min(form(String(languageCode).split("_")[0], n), forms.length - 1)];
}
