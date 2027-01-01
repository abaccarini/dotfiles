# pyright: reportMissingImports=false
from datetime import datetime
from kitty.boss import get_boss
from kitty.fast_data_types import Screen, add_timer, get_options
from kitty.utils import color_as_int
from kitty.tab_bar import (
    DrawData,
    ExtraData,
    Formatter,
    TabBarData,
    TabAccessor,
    as_rgb,
    draw_attributed_string,
    draw_title,
)

opts = get_options()
icon_fg = as_rgb(0x000000)  # not opts.color16: it's None unless kitty.conf sets it
icon_bg = as_rgb(color_as_int(opts.color8))
bat_text_color = as_rgb(color_as_int(opts.color15))
clock_color = as_rgb(color_as_int(opts.color8))
date_color = as_rgb(color_as_int(opts.color8))
# SEPARATOR_SYMBOL, SOFT_SEPARATOR_SYMBOL = ("", "")
SEPARATOR_SYMBOL, SOFT_SEPARATOR_SYMBOL = ("", "")
# SEPARATOR_SYMBOL, SOFT_SEPARATOR_SYMBOL = ("|", "|")
RIGHT_MARGIN = 1
REFRESH_TIME = 1
ICON = "  "
UNPLUGGED_ICONS = {
    10: "",
    20: "",
    30: "",
    40: "",
    50: "",
    60: "",
    70: "",
    80: "",
    90: "",
    100: "",
}
PLUGGED_ICONS = {
    1: "",
}
UNPLUGGED_COLORS = {
    15: as_rgb(color_as_int(opts.color1)),
    16: as_rgb(color_as_int(opts.color15)),
}
PLUGGED_COLORS = {
    15: as_rgb(color_as_int(opts.color1)),
    16: as_rgb(color_as_int(opts.color6)),
    99: as_rgb(color_as_int(opts.color6)),
    100: as_rgb(color_as_int(opts.color2)),
}
# The Claude Code sessions in an OS window each get their own color, for the prompt and the
# tab's text alike. ~/.claude/themes/kitty-tabs.json draws the lines around the prompt in
# palette color 141, which is set here separately for every kitty window. /color draws them
# in a fixed color instead, and the tab follows. .zshrc sets in_claude while claude runs.
PROMPT_COLOR = 141
# Dracula's purple, green, orange, cyan, pink, yellow and red
ACCENTS = (0xBD93F9, 0x50FA7B, 0xFFB86C, 0x8BE9FD, 0xFF79C6, 0xF1FA8C, 0xFF5555)
# Mixes of two of those, for an OS window with more than seven sessions
MIXES = (0xA4BEFB, 0xA0FA83, 0xDE86E0, 0x6DF1BC, 0xFF678D, 0xF8D97C, 0xFF8660)
CLAUDE_COLORS = ACCENTS + MIXES
slash_colors: dict[int, int] = {}  # window id -> color picked with /color
claude_colors: dict[int, int] = {}  # window id -> color, in the OS window being drawn


def _prompt_line_color(screen: Screen) -> int:
    """The color of the line above Claude Code's prompt, 0 while a dialog hides it."""
    line_below = False
    for y in range(screen.lines - 1, 0, -1):
        row = str(screen.line(y))
        if row.startswith("──"):
            line_below = True
        elif line_below and row.startswith("❯"):
            above = screen.line(y - 1)
            if str(above).startswith("──"):
                return above.cursor_from(0).fg
    return 0


def _palette_color(window) -> int:
    color = window.screen.color_profile.as_color(PROMPT_COLOR << 8 | 1)
    return color_as_int(color)


def _color_claude_sessions(tab_manager) -> dict[int, int]:
    """Give the sessions in this OS window different colors: window id -> color."""
    sessions = []
    for window in (w for tab in tab_manager for w in tab):
        if "in_claude" not in window.user_vars:
            slash_colors.pop(window.id, None)
            if _palette_color(window) in CLAUDE_COLORS:
                window.screen.color_profile.reset_color(PROMPT_COLOR)
            continue
        sessions.append(window)
        line = _prompt_line_color(window.screen)
        rgb = (line >> 8).to_bytes(3, "big")
        if line & 0xFF == 2 and len(set(rgb)) > 1:  # not gray, Claude's default
            slash_colors[window.id] = line >> 8
        elif line:
            slash_colors.pop(window.id, None)

    colors = {w.id: slash_colors[w.id] for w in sessions if w.id in slash_colors}
    for window in sessions:  # Sessions keep their color unless it became a repeat.
        color = _palette_color(window)
        if window.id not in colors and color in CLAUDE_COLORS:
            if color not in colors.values():
                colors[window.id] = color
    for window in sessions:
        if window.id not in colors:
            in_use = list(colors.values())
            color = min(CLAUDE_COLORS, key=in_use.count)
            window.screen.color_profile.set_color(PROMPT_COLOR, color)
            window.refresh()
            colors[window.id] = color
    return colors


def _with_claude_color(tab: TabBarData, index: int) -> TabBarData:
    global claude_colors
    kitty_tab = get_boss().tab_for_id(tab.tab_id)
    if kitty_tab is None:
        return tab
    if index == 1:
        claude_colors = _color_claude_sessions(kitty_tab.tab_manager_ref())
    # With splits, the focused session's color, as the title is the focused one's too.
    windows = sorted(kitty_tab, key=lambda w: w is not kitty_tab.active_window)
    color = next((claude_colors[w.id] for w in windows if w.id in claude_colors), None)
    if color is None:
        return tab
    return tab._replace(active_fg=color, inactive_fg=color)


def _draw_icon(screen: Screen, index: int) -> int:
    if index != 1:
        return 0
    fg, bg = screen.cursor.fg, screen.cursor.bg
    screen.cursor.fg = icon_fg
    screen.cursor.bg = icon_bg
    screen.draw(ICON)
    screen.cursor.fg, screen.cursor.bg = fg, bg
    screen.cursor.x = len(ICON)
    return screen.cursor.x


def _draw_left_status(
    draw_data: DrawData,
    screen: Screen,
    tab: TabBarData,
    before: int,
    max_title_length: int,
    index: int,
    is_last: bool,
    extra_data: ExtraData,
) -> int:
    if screen.cursor.x >= screen.columns - right_status_length:
        return screen.cursor.x
    tab_bg = screen.cursor.bg
    tab_fg = screen.cursor.fg
    default_bg = as_rgb(int(draw_data.default_bg))
    if extra_data.next_tab:
        next_tab_bg = as_rgb(draw_data.tab_bg(extra_data.next_tab))
        needs_soft_separator = next_tab_bg == tab_bg
    else:
        next_tab_bg = default_bg
        needs_soft_separator = False
    # if screen.cursor.x <= len(ICON):
    #     screen.cursor.x = len(ICON)
    screen.draw(" ")
    screen.cursor.bg = tab_bg
    draw_title(draw_data, screen, tab, index)
    if not needs_soft_separator:
        screen.draw(" ")
        screen.cursor.fg = tab_bg
        screen.cursor.bg = next_tab_bg
        screen.draw(SEPARATOR_SYMBOL)
    else:
        prev_fg = screen.cursor.fg
        if tab_bg == tab_fg:
            screen.cursor.fg = default_bg
        elif tab_bg != default_bg:
            c1 = draw_data.inactive_bg.contrast(draw_data.default_bg)
            c2 = draw_data.inactive_bg.contrast(draw_data.inactive_fg)
            if c1 < c2:
                screen.cursor.fg = default_bg
        screen.cursor.fg = default_bg
        # screen.draw(" " + SOFT_SEPARATOR_SYMBOL)
        screen.draw(" ")
    end = screen.cursor.x
    return end


def _draw_right_status(screen: Screen, is_last: bool, cells: list) -> int:
    if not is_last:
        return 0
    draw_attributed_string(Formatter.reset, screen)
    screen.cursor.x = screen.columns - right_status_length
    screen.cursor.fg = 0
    for color, status in cells:
        screen.cursor.fg = color
        screen.draw(status)
    screen.cursor.bg = 0
    return screen.cursor.x


def _redraw_tab_bar(_):
    tm = get_boss().active_tab_manager
    if tm is not None:
        tm.mark_tab_bar_dirty()


# def get_battery_cells() -> list:
#     try:
#         with open("/sys/class/power_supply/BAT0/status", "r") as f:
#             status = f.read()
#         with open("/sys/class/power_supply/BAT0/capacity", "r") as f:
#             percent = int(f.read())
#         if status == "Discharging\n":
#             # TODO: declare the lambda once and don't repeat the code
#             icon_color = UNPLUGGED_COLORS[
#                 min(UNPLUGGED_COLORS.keys(), key=lambda x: abs(x - percent))
#             ]
#             icon = UNPLUGGED_ICONS[
#                 min(UNPLUGGED_ICONS.keys(), key=lambda x: abs(x - percent))
#             ]
#         elif status == "Not charging\n":
#             icon_color = UNPLUGGED_COLORS[
#                 min(UNPLUGGED_COLORS.keys(), key=lambda x: abs(x - percent))
#             ]
#             icon = PLUGGED_ICONS[
#                 min(PLUGGED_ICONS.keys(), key=lambda x: abs(x - percent))
#             ]
#         else:
#             icon_color = PLUGGED_COLORS[
#                 min(PLUGGED_COLORS.keys(), key=lambda x: abs(x - percent))
#             ]
#             icon = PLUGGED_ICONS[
#                 min(PLUGGED_ICONS.keys(), key=lambda x: abs(x - percent))
#             ]
#         percent_cell = (bat_text_color, str(percent) + "% ")
#         icon_cell = (icon_color, icon)
#         return [percent_cell, icon_cell]
#     except FileNotFoundError:
#         return []


timer_id = None
right_status_length = -1


def draw_tab(
    draw_data: DrawData,
    screen: Screen,
    tab: TabBarData,
    before: int,
    max_title_length: int,
    index: int,
    is_last: bool,
    extra_data: ExtraData,
) -> int:
    global timer_id
    global right_status_length
    if timer_id is None:
        timer_id = add_timer(_redraw_tab_bar, REFRESH_TIME, True)
    clock = datetime.now().strftime(" %-I:%M%p").lower()  # macOS has no %P
    # date = datetime.now().strftime(" %d.%m.%Y")
    # cells = get_battery_cells()
    cells = []
    cells.append((clock_color, clock))
    # cells.append((date_color, date))
    right_status_length = RIGHT_MARGIN
    for cell in cells:
        right_status_length += len(str(cell[1]))

    tab = _with_claude_color(tab, index)
    screen.cursor.fg = as_rgb(draw_data.tab_fg(tab))
    _draw_icon(screen, index)
    _draw_left_status(
        draw_data,
        screen,
        tab,
        before,
        max_title_length,
        index,
        is_last,
        extra_data,
    )
    _draw_right_status(
        screen,
        is_last,
        cells,
    )
    return screen.cursor.x
