# Texts of the scripts in the language of the shell; to be sourced.
#   . i18n.sh; notify-send "$(t "Recording stopped")"
# The English text is the key in translations/, as in services/I18nService.qml.
I18N_DIR="${I18N_DIR:-$HOME/.config/quickshell/nandoroid/translations}"
I18N_LANG="$(jq -r '.language.ui // "auto"' "$HOME/.config/nandoroid/config.json" 2>/dev/null)"
case "$I18N_LANG" in ""|auto) I18N_LANG="${LC_ALL:-${LC_MESSAGES:-${LANG:-en_US}}}"; I18N_LANG="${I18N_LANG%%.*}" ;; esac

t() { jq -er --arg k "$1" '.[$k] // $k' "$I18N_DIR/$I18N_LANG.json" 2>/dev/null || printf '%s\n' "$1"; }
