pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/functions/plural.js" as Plural

// The words on the screen, in the language chosen in Settings > System or, with "auto", in
// the system's. The English text is the key; translations/<language>.json has the rest.
//
//   I18nService.tr("Close all")
//   I18nService.tr("Workspace %1").arg(n)       a whole sentence, never glued from parts
//   I18nService.trn("%1 app", "%1 apps", n)     the form of the word that fits the number
//   I18nService.date(d, "dddd, d MMMM")         names of days and months
//   { name: /*tr*/ "Lock Screen" }              a text that goes through tr() later on
//
// tests/i18n.py finds what a language lacks.
Singleton {
    id: root

    property var translations: ({})
    property var generatedTranslations: ({})
    property var availableLanguages: ["en_US"]
    property var availableGeneratedLanguages: []
    property var availableLanguageNames: ({})
    property var allAvailableLanguages: {
        const combined = new Set([...root.availableLanguages, ...root.availableGeneratedLanguages]);
        return Array.from(combined).sort();
    }
    property bool isScanning: scanLanguagesProcess.running
    property bool isLoading: false
    property string translationKeepSuffix: "/*keep*/"
    
    // Hardcoded for safety to ensure it points to the nandoroid translations dir
    property string translationsDir: Quickshell.shellPath("translations")
    property string generatedTranslationsDir: Directories.shellConfig + "/translations"

    property string languageCode: {
        var configLang = Config?.options?.language?.ui ?? "auto";

        if (configLang !== "auto")
            return configLang;

        // a bare "C" locale (LANG unset) has no translation file: use the English source
        const name = Qt.locale().name;
        if (name === "C") return "en_US";
        // Russian of another country is still Russian
        const known = root.allAvailableLanguages;
        return known.includes(name) ? name : known.find(c => c.split("_")[0] === name.split("_")[0]) ?? name;
    }
    readonly property var locale: Qt.locale(root.languageCode)

    // Days and months are written small inside a sentence; a date that stands by itself
    // begins with a capital, see dateLine.
    function date(when, format: string): string { return root.locale.toString(when, format); }
    function dateLine(when, format: string): string { return root.capital(root.date(when, format)); }
    // The heading of a calendar: the month by itself, "декабрь", not "26 декабря"
    function monthAndYear(when): string { return root.capital(root.locale.standaloneMonthName(when.getMonth())) + " " + when.getFullYear(); }
    // "1.5 GB" of a unit marked for translation
    function amount(value: real, digits: int, unit: string): string { return root.number(value, digits) + " " + root.tr(unit); }
    function capital(text: string): string { return text.charAt(0).toUpperCase() + text.slice(1); }
    function number(value: real, digits: int): string { return Number(value).toLocaleString(root.locale, "f", digits); }

    TranslationScanner {
        id: scanLanguagesProcess
        translationsDir: root.translationsDir
        onLanguagesScanned: (languages, names) => {
            root.availableLanguages = [...languages];
            if (names) root.availableLanguageNames = Object.assign({}, root.availableLanguageNames, names);
        }
    }

    TranslationScanner {
        id: scanGeneratedLanguagesProcess
        translationsDir: root.generatedTranslationsDir
        onLanguagesScanned: (languages, names) => {
            root.availableGeneratedLanguages = [...languages];
            if (names) root.availableLanguageNames = Object.assign({}, root.availableLanguageNames, names);
        }
    }

    onLanguageCodeChanged: {
        translationFileView.languageCode = root.languageCode;
        translationFileView.reread();
        root.syncGeneratedTranslations();
    }
    onAvailableGeneratedLanguagesChanged: updateTranslations()

    function syncGeneratedTranslations() {
        const hasLang = root.availableGeneratedLanguages.indexOf(root.languageCode) !== -1;
        generatedTranslationFileView.languageCode = hasLang ? root.languageCode : "";
        generatedTranslationFileView.reread();
    }

    function updateTranslations() {
        if (!root.languageCode) return;
        translationFileView.languageCode = root.languageCode;
        translationFileView.reread();
        root.syncGeneratedTranslations();
    }

    TranslationReader {
        id: translationFileView
        translationsDir: root.translationsDir
        languageCode: root.languageCode
        onContentLoaded: (data) => {
            root.translations = data;
            root.isLoading = false;
        }
    }

    TranslationReader {
        id: generatedTranslationFileView
        translationsDir: root.generatedTranslationsDir
        languageCode: root.languageCode
        onContentLoaded: (data) => {
            root.generatedTranslations = data;
            root.isLoading = false;
        }
    }

    function tr(text) {
        // Special cases
        if (!text) return "";
        var key = text.toString();
        if (root.isLoading || (!root?.translations?.hasOwnProperty(key) && !root?.generatedTranslations?.hasOwnProperty(key)))
            return key;
        
        // Normal cases
        var translation = root.translations[key] || root.generatedTranslations[key] || key;
        if (Array.isArray(translation)) translation = translation[translation.length - 1];
        
        if (typeof translation === 'string' && translation.endsWith(root.translationKeepSuffix)) {
            translation = translation.substring(0, translation.length - root.translationKeepSuffix.length).trim();
        }
        return translation;
    }

    // `%1` is the number. `many` is the key; its translation lists the forms (plural.js).
    function trn(one: string, many: string, count: real): string {
        const forms = root.translations[many] ?? root.generatedTranslations[many];
        return (forms ? Plural.pick(forms, root.languageCode, count) : count === 1 ? one : many).arg(String(count));
    }

    function languageName(code) {
        if (!code || code === "auto") return "";
        // Optional per-file override (Language Name key); otherwise derive
        // the native name automatically from Qt's locale database so that
        // adding a new language = just dropping a translation JSON.
        const name = root.availableLanguageNames[code];
        if (name && name !== code) return name;
        try {
            const loc = Qt.locale(code);
            const lang = loc.nativeLanguageName || "";
            const country = loc.nativeCountryName || "";
            if (lang && country && country !== lang) return `${lang} (${country})`;
            if (lang) return lang;
        } catch (e) {}
        return code;
    }

    component TranslationScanner: Process {
        id: translationScanner
        required property string translationsDir
        signal languagesScanned(var languages, var names)

        command: [
            "python3", "-c",
            `import glob, json, os, sys
langs = {}
for path in glob.glob(os.path.join(sys.argv[1], '*.json')):
    fname = os.path.basename(path)
    if fname.startswith('quotes_'): continue
    code = os.path.splitext(fname)[0]
    name = code
    try:
        data = json.load(open(path, encoding='utf-8'))
        name = data.get('Language Name', code)
    except Exception:
        pass
    langs[code] = name
for code in sorted(langs):
    print(code + '|' + langs[code])`,
            translationScanner.translationsDir
        ]
        running: true

        stdout: StdioCollector {
            id: languagesCollector
            onStreamFinished: {
                const output = languagesCollector.text;
                const langs = {};
                if (output.trim().length > 0) {
                    const lines = output.trim().split('\n').map(f => f.trim()).filter(f => f.length > 0);
                    for (const line of lines) {
                        const sep = line.indexOf('|');
                        if (sep < 0) continue;
                        const code = line.substring(0, sep);
                        const name = line.substring(sep + 1);
                        if (code.length > 0) langs[code] = name.length > 0 ? name : code;
                    }
                }
                if (Object.keys(langs).length > 0) {
                    translationScanner.languagesScanned(Object.keys(langs), langs);
                    return;
                }
                translationScanner.languagesScanned([], {});
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                translationScanner.languagesScanned([], {});
            }
        }
    }

    component TranslationReader: FileView {
        id: translationReader
        property string translationsDir: ""
        property string languageCode: ""
        signal contentLoaded(var data)

        function reread() { // Proper reload in case the file was incorrect before
            if (!translationReader.translationsDir || !translationReader.languageCode) {
                translationReader.path = "";
                return;
            }
            translationReader.path = "";
            translationReader.path = `${translationReader.translationsDir}/${translationReader.languageCode}.json`;
            translationReader.reload();
        }
        path: ""

        onLoaded: {
            var textContent = "";
            try {
                textContent = text();
                var jsonData = JSON.parse(textContent);
                translationReader.contentLoaded(jsonData);
            } catch (e) {
                console.log("[I18nService] Failed to load translations:", e);
                translationReader.contentLoaded({});
            }
        }
        onLoadFailed: error => {
            translationReader.contentLoaded({});
        }
    }
}
