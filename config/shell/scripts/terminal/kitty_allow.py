"""hyprphone: what may be asked of kitty over its socket, for `remote_control_password` in
hyprphone.conf: kitty_touch.py next to this file, and nothing else. Not starting programs, not
reading the screen, and nothing at all from inside a terminal (an ssh host, a script)."""
import os

KITTEN = os.path.join(os.path.dirname(os.path.realpath(__file__)), 'kitty_touch.py')


def is_cmd_allowed(pcmd, window, from_socket, extra_data):
    asked = (pcmd.get('payload') or {}).get('kitten')
    return bool(from_socket and pcmd.get('cmd') == 'kitten' and isinstance(asked, str) and os.path.realpath(asked) == KITTEN)
