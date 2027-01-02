"""hyprphone: what a finger needs of kitty, asked by the shell (services/TerminalMenu.qml).

A kitten without a window of its own: kitty runs `handle_result` in its own process for each
request that comes over its socket, `kitten @ kitten kitty_touch.py REQUEST ...`, and the
answer is JSON. kitty_allow.py lets nothing else through. Nothing in kitty is changed; what it
uses is the selection that kitty itself draws and copies.

Places are fractions of kitty's window, 0 to 1, both ways.

  state            what is selected and where, and what runs (see `state`)
  word X Y         select the word there; on a selection already there, leave it as it is.
                   Where there is no word, a finger that goes on selects from that cell
  extend X Y       the finger that took the word is here now: whole words up to it
  grab END         END (start, end) of the selection is in the hand, the other one stays
  drag X Y         ... and the hand is here
  drop             the finger lifted after `extend` or `drag`
  copy             the selected text, and nothing is selected any more
  paste [anyway]   paste the clipboard. Several lines would run at once where the program does
                   not take a paste as one piece: then nothing is pasted, and `ask` says how many
  key KEY...       press keys, `ctrl+c`
  clear            select nothing
"""
import json
import os

from kittens.tui.handler import result_handler

SHELLS = {'sh', 'bash', 'fish', 'zsh', 'dash', 'ash', 'ksh', 'mksh', 'nu', 'elvish', 'xonsh', 'tcsh', 'csh', 'pwsh', 'kitten'}


def size(w):
    from kitty.fast_data_types import get_os_window_size
    s = get_os_window_size(w.os_window_id)
    return max(1, s['framebuffer_width']), max(1, s['framebuffer_height']), s['cell_width'], s['cell_height']


def cell(w, fx, fy):
    """The cell at a place, whether it is its left half, and how many lines above (-) or below
    (+) the text the place is."""
    width, height, cw, ch = size(w)
    g, s = w.geometry, w.screen
    x = (float(fx) * width - g.left) / cw
    y = (float(fy) * height - g.top - getattr(s, 'pixel_scroll_offset_y', 0)) / ch
    beyond = min(0, int(y // 1)) + max(0, int(y // 1) - s.lines + 1)
    if x < 0:
        x, left = 0, True
    elif x >= s.columns:
        x, left = s.columns - 1, False
    else:
        x, left = int(x), x % 1 <= 0.5
    return x, max(0, min(s.lines - 1, int(y // 1))), left, beyond


def marks(s):
    """A byte for each cell, 1 in it where selected, and how many lines of them are above the
    first (one with pixel scrolling)."""
    unseen = s.is_selection_dirty() if hasattr(s, 'is_selection_dirty') else True  # not in 0.45
    cells = s.current_selections()
    if unseen:  # kitty takes the question for its own drawing, and would not draw the change
        s.reload_all_gpu_data()
    return cells, len(cells) // s.columns - s.lines


def selected(s):
    """The first and the last selected cell on the screen, (x, y) each, or None."""
    cells, above = marks(s)
    marked = [i for i, c in enumerate(cells) if c & 1]
    if not marked:
        return None
    at = lambda i: (i % s.columns, i // s.columns - above)
    return at(marked[0]), at(marked[-1])


def scroll(s, to):
    way = to - s.scrolled_by
    if way:
        s.scroll(abs(way), way > 0)


class Scrolled:
    """What shows now shows again afterwards, to the pixel."""

    def __init__(self, w):
        self.s, self.was = w.screen, w.screen.scrolled_by
        self.part = getattr(self.s, 'pixel_scroll_offset_y', 0) / size(w)[3]  # of a line

    def __enter__(self):
        return self

    def __exit__(self, *_):
        if self.s.scrolled_by != self.was:
            scroll(self.s, self.was)
            if self.part:
                self.s.scroll_to_absolute(self.was + self.part)


def ends(w):
    """Both ends of the selection, wherever they are: their lines are counted from the top of
    what shows now, so those scrolled away are below 0 or past the last."""
    s = w.screen
    if not s.has_selection():
        return None
    first, last = selected(s) or (None, None)
    if s.is_main_linebuf():
        if first is None or first[1] <= 0:
            first = look(w, 1)
        if last is None or last[1] >= s.lines - 1:
            last = look(w, -1)
    return (first, last) if first and last else None


def look(w, way):
    """The first cell of the selection, looking upwards, or the last one, looking down."""
    s, end = w.screen, None
    with Scrolled(w) as now:
        while True:
            found = selected(s)
            if found:
                x, y = found[0 if way > 0 else 1]
                end = (x, y - (s.scrolled_by - now.was))
                if y != (0 if way > 0 else s.lines - 1):
                    break
            elif end:
                break
            before = s.scrolled_by
            scroll(s, before + way * max(1, s.lines - 2))
            if s.scrolled_by == before:
                break
    return end


def row(s, y):
    """The cells of a line and whether it goes on in the next one. A copy: kitty reuses its line."""
    if not 0 <= y < s.lines:
        return [], False
    line = s.visual_line(y)
    return [line[i] for i in range(s.columns)], line.last_char_has_wrapped_flag()


def word_around(s, x, y):
    """The word at a cell as its first and last cell, over the lines it was wrapped into."""
    from kitty.fast_data_types import get_options
    extra = get_options().select_by_word_characters or ''

    def fits(cells, i):
        if not cells:
            return False
        c = cells[i][:1]
        if c == ':':  # of a link
            return ''.join(cells[i + 1:i + 3]) == '//'
        if c in ('', '\0'):  # the second half of a wide letter
            return i > 0 and cells[i - 1][:1] > '\u10ff' and cells[i - 1][:1].isalnum()
        return c.isalnum() or c in extra

    cells, _ = row(s, y)
    if not fits(cells, x):
        return None
    last_column = s.columns - 1
    x0, y0, here = x, y, cells
    while True:
        while x0 > 0 and fits(here, x0 - 1):
            x0 -= 1
        above, goes_on = row(s, y0 - 1)
        if x0 > 0 or not goes_on or not fits(above, last_column):
            break
        x0, y0, here = last_column, y0 - 1, above
    x1, y1, here = x, y, cells
    while True:
        while x1 < last_column and fits(here, x1 + 1):
            x1 += 1
        goes_on, below = row(s, y1)[1], row(s, y1 + 1)[0]
        if x1 < last_column or not goes_on or not fits(below, 0):
            break
        x1, y1, here = 0, y1 + 1, below
    return (x0, y0), (x1, y1)


def select(w, a, b, ended):
    """From the one end to the other, each (x, line, left half of the cell)."""
    s = w.screen
    with Scrolled(w) as now:
        if not 0 <= a[1] < s.lines:  # it has to be on the screen to be taken
            scroll(s, now.was - a[1])
        y = a[1] + s.scrolled_by - now.was
        s.start_selection(a[0], max(0, min(s.lines - 1, y)), False, 0, a[2])
    s.update_selection(b[0], b[1], b[2], ended)
    kept(w)['to'] = b


# What a finger holds between two requests is kept with the window: the end that stays, as
# (x, line counted from the newest, left half), or the word it began with.
def keep(w, **what):
    w.hyprphone_touch = what


def kept(w):
    return w.__dict__.setdefault('hyprphone_touch', {})


def name_of(pid):
    try:
        with open(f'/proc/{pid}/comm') as f:
            return f.read().strip()
    except OSError:
        return ''


def runs(w):
    """Whether something is at work, and the name of the program in front. Idle only when that is
    sure: a command that cannot be stopped is worse than a Ctrl+C at the prompt."""
    try:
        front = os.tcgetpgrp(w.child.child_fd)
    except (OSError, TypeError, AttributeError):
        return True, ''
    name = name_of(front)
    shell = name in SHELLS
    # a shell at work itself (a loop, a function) is known by kitty's marks around a command
    busy = not w.at_prompt and (front != w.child.pid or not shell or getattr(w, 'last_cmd_output_start_time', 0) > 0)
    return busy, '' if shell else name


def state(w, boss):
    s = w.screen
    width, height, cw, ch = size(w)
    busy, name = runs(w)
    answer = {
        'busy': busy,
        'runs': name,
        'line': ch / height,  # how high a line is
        'selected': False,
    }
    found = ends(w)
    if found:
        g, off = w.geometry, getattr(s, 'pixel_scroll_offset_y', 0)
        (x0, y0), (x1, y1) = found
        at = lambda x, y: [round((g.left + x * cw) / width, 5), round((g.top + off + y * ch) / height, 5)]
        answer.update(
            selected=True,
            start=at(x0, y0 + 1) if 0 <= y0 < s.lines else None,  # the foot of the line there
            end=at(x1 + 1, y1 + 1) if 0 <= y1 < s.lines else None,
        )
    return answer


def find(w, boss, fx, fy):
    """kitty's own window at that place, which then is the one in use."""
    width, height, _, _ = size(w)
    x, y = float(fx) * width, float(fy) * height
    inside = lambda o: o.geometry.left <= x < o.geometry.right and o.geometry.top <= y < o.geometry.bottom
    tab = w.tabref()
    if tab is None or inside(w):
        return w
    for o in tab:
        if o.is_visible_in_layout and inside(o):
            tab.set_active_window(o)
            return o
    return w


def word(w, boss, fx, fy):
    w = find(w, boss, fx, fy)
    s = w.screen
    x, y, left, _ = cell(w, fx, fy)
    cells, above = marks(s)
    if s.has_selection() and cells[(y + above) * s.columns + x] & 1:
        return state(w, boss) | {'kept': True}
    # a finger is wider than a letter: a word next to a gap is meant, too
    near = (x, x - 1, x + 1) if left else (x, x + 1, x - 1)
    found = next(filter(None, (word_around(s, i, y) for i in near if 0 <= i < s.columns)), None)
    s.clear_selection()
    if found:
        (x0, y0), (x1, y1) = found
        keep(w, first=(x0, y0 - s.scrolled_by), last=(x1, y1 - s.scrolled_by))
        select(w, (x0, y0, True), (x1, y1, False), True)
    else:
        keep(w, stays=(x, y - s.scrolled_by, left))
    return state(w, boss)


def at_edge(s, beyond):
    """A finger above or below the text brings more of it."""
    if beyond and s.is_main_linebuf():
        scroll(s, s.scrolled_by - max(-3, min(3, beyond)))


def extend(w, boss, fx, fy):
    s, held = w.screen, kept(w)
    if 'first' not in held:
        return drag(w, boss, fx, fy)
    at_edge(s, cell(w, fx, fy)[3])
    x, y, left, _ = cell(w, fx, fy)
    found = word_around(s, x, y)
    down = lambda end: (end[0], end[1] + s.scrolled_by)
    first, last = down(held['first']), down(held['last'])
    if (y, x) < (first[1], first[0]):
        to = (*found[0], True) if found else (x, y, left)
        select(w, (*last, False), to, False)
    else:
        to = (*found[1], False) if found else (x, y, left)
        if (to[1], to[0]) < (last[1], last[0]):
            to = (*last, False)
        select(w, (*first, True), (to[0], max(0, min(s.lines - 1, to[1])), to[2]), False)
    return state(w, boss)


def grab(w, boss, which):
    s = w.screen
    found = ends(w)
    if found:
        (x0, y0), (x1, y1) = found
        x, y, left = (x1, y1, False) if which == 'start' else (x0, y0, True)
        keep(w, stays=(x, y - s.scrolled_by, left))
    return state(w, boss)


def drag(w, boss, fx, fy):
    s, stays = w.screen, kept(w).get('stays')
    if stays:
        at_edge(s, cell(w, fx, fy)[3])
        x, y, left, _ = cell(w, fx, fy)
        select(w, (stays[0], stays[1] + s.scrolled_by, stays[2]), (x, y, left), False)
    return state(w, boss)


def drop(w, boss):
    to = kept(w).get('to')
    if to and w.screen.has_selection():
        w.screen.update_selection(*to, True)
    return state(w, boss)


def copy(w, boss):
    text = w.text_for_selection()
    w.screen.clear_selection()
    return {'text': text}


def paste(w, boss, how=''):
    from kitty.clipboard import get_clipboard_string
    text = get_clipboard_string()
    if not text:
        return {'empty': True}
    lines = text.rstrip('\n').count('\n') + 1
    if '\n' in text and not w.screen.in_bracketed_paste_mode:
        if how != 'anyway':
            return {'ask': lines}
        # asked already; kitty would ask once more about the line ends only
        if all(c >= ' ' or c in '\r\n\t' for c in text):
            w.paste_text(text)
            return {}
    w.paste_with_actions(text)
    return {}


def key(w, boss, *keys):
    w.send_key(*keys)
    return {}


def clear(w, boss):
    w.screen.clear_selection()
    keep(w)
    return {}


REQUESTS = {f.__name__: f for f in (state, word, extend, grab, drag, drop, copy, paste, key, clear)}


def main(args):
    raise SystemExit('The shell asks kitty for this; it does nothing by itself')


@result_handler(no_ui=True)
def handle_result(args, answer, target_window_id, boss):
    w = boss.window_id_map.get(target_window_id) or boss.active_window
    if w is None or len(args) < 2 or args[1] not in REQUESTS:
        return json.dumps({'error': 'no window, or no such request'})
    return json.dumps(REQUESTS[args[1]](w, boss, *args[2:]))
