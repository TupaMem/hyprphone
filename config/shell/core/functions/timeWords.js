.pragma library

// The time in words, for the lock's clock: { hours: ["twenty", "three"], minutes: ["oh", "five"] }.
// Languages not in here get the English words. No QML in here: tests/time_words.js runs it.

var NUMBERS = {
    en: {
        ones: ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen",
            "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"],
        tens: ["", "", "twenty", "thirty", "forty", "fifty"],
        lead: "oh", sharp: "o'clock"
    },
    ru: {
        ones: ["ноль", "один", "два", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять", "десять", "одиннадцать", "двенадцать",
            "тринадцать", "четырнадцать", "пятнадцать", "шестнадцать", "семнадцать", "восемнадцать", "девятнадцать"],
        tens: ["", "", "двадцать", "тридцать", "сорок", "пятьдесят"],
        lead: "ноль", sharp: "ровно"
    }
};

function number(n, words) {
    if (n < 20) return [words.ones[n]];
    return n % 10 === 0 ? [words.tens[n / 10]] : [words.tens[Math.floor(n / 10)], words.ones[n % 10]];
}

function say(hours, minutes, language) {
    const words = NUMBERS[String(language).slice(0, 2)] ?? NUMBERS.en;
    return {
        hours: number(hours, words),
        minutes: minutes === 0 ? [words.sharp] : minutes < 10 ? [words.lead].concat(number(minutes, words)) : number(minutes, words)
    };
}
