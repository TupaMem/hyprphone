import QtQuick
import "../../services"

/** A font; "" is the one that everything has by default. */
PickRow {
    property var fonts: SystemFonts.all
    // write the default as "" and not by its name
    property bool emptyIsDefault: true
    symbol: "text_fields"
    valueText: value || SystemFonts.byDefault
    options: fonts.map(f => ({ value: emptyIsDefault && f === SystemFonts.byDefault ? "" : f, text: f, font: f }))
}
