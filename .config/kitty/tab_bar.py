# pyright: reportMissingImports=false
import os
import re
from collections import Counter
from contextlib import suppress
from functools import lru_cache
from pathlib import Path
from time import monotonic
from kitty.boss import get_boss
from kitty.child import cmdline_of_pid, cwd_of_process
from kitty.fast_data_types import (
    Screen,
    add_timer,
    get_options,
    truncate_point_for_length,
    wcswidth,
)
from kitty.utils import color_as_int
from kitty.tab_bar import (
    DrawData,
    ExtraData,
    Formatter,
    TabBarData,
    TabAccessor,
    apply_title_template,
    as_rgb,
    draw_attributed_string,
    draw_title,
)

opts = get_options()
icon_fg = as_rgb(0x000000)  # not opts.color16: it's None unless kitty.conf sets it
icon_bg = as_rgb(color_as_int(opts.color8))
bat_text_color = as_rgb(color_as_int(opts.color15))
folder_color = as_rgb(color_as_int(opts.color8))
background_icon_color = as_rgb(color_as_int(opts.color8))  # easier to see than the names
# SEPARATOR_SYMBOL, SOFT_SEPARATOR_SYMBOL = ("", "")
SEPARATOR_SYMBOL, SOFT_SEPARATOR_SYMBOL = ("", "")
# SEPARATOR_SYMBOL, SOFT_SEPARATOR_SYMBOL = ("|", "|")
RIGHT_MARGIN = 1
REFRESH_TIME = 1  # so that a tab follows what kitty isn't told about, such as /color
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

# Each tab starts with an icon for what its focused split is running. Programs that aren't
# listed get the shell's. .zshrc sets in_claude and in_agent while those run.
SHELL_ICON = ""
# The Claude logo, from the font in claude-logo. The characters after it are the frames of its
# animation, in which one arm after another shoots out and then shrinks back.
CLAUDE_LOGO = "\U000fc000"
CLAUDE_FRAMES = [chr(ord(CLAUDE_LOGO) + i) for i in range(1, 25)]
SESSION_ICONS = {"in_claude": CLAUDE_LOGO, "in_agent": "󰚩"}
PROGRAM_ICONS = {
    "nvim": "",
    "vim": "",
    "git": "",
    "python": "",
    "ssh": "",
}
# Folder names longer than this become their initials: Some-Long-Project is SLP
LONGEST_FOLDER = 16
# Names to show instead, for folders whose initials say too little
FOLDER_NAMES: dict[str, str] = {
    # "some-long-project": "project",
}
# A tab that's about a pull request shows only its number. This finds it in "PR 12", "pull request
# #12", a link, or the name of a worktree, such as repo-pr12-fix.
PULL_REQUEST = re.compile(
    r"(?:(?<![a-z0-9])(?:pr|pull request)[\W_]{0,3}|/pull/)(\d+)(?![a-z0-9])", re.IGNORECASE
)
# The part of Claude Code's own logo with the version, which is at the top of a conversation.
CONVERSATION_START = re.compile(r"^ ?[▐╭][^\w\n]*Claude Code v\d.*", re.MULTILINE)
labels: dict[int, tuple[str, str]] = {}  # tab id -> icon and name, in the OS window being drawn
# The repository with the most tabs, or the folder if it isn't in one. Its name is shown once at
# the right end, and only tabs that are somewhere else start with theirs. Both are empty if no
# two tabs have one in common.
shared_repository = ""
shared_folder = ""
FOLDER_ICON = ""
# Programs such as Claude Code report a status, and kitty's symbol for it replaces the icon.
# The Claude logo stays while Claude is working, but moves.
WORKING = ""
FRAME_TIME = 0.08
frame = 0
frame_timer = None


def _prompt_lines(screen: Screen) -> tuple[int, int]:
    """Where the lines above and below Claude Code's prompt are, 0 while a dialog hides them."""
    below = 0
    for y in range(screen.lines - 1, 0, -1):
        row = str(screen.line(y))
        if row.startswith("──"):
            below = y
        elif below and row.startswith("❯") and str(screen.line(y - 1)).startswith("──"):
            return y - 1, below
    return 0, 0


def _prompt_line_color(screen: Screen) -> int:
    """The color of the line above Claude Code's prompt, 0 while a dialog hides it."""
    above, below = _prompt_lines(screen)
    return screen.line(above).cursor_from(0).fg if below else 0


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


def _running_program(window) -> tuple[str, str]:
    """The program started in a split, and the folder it's in."""
    # Not window.get_exe_of_child: that can return a helper which the program has started.
    with suppress(Exception):  # It may have just exited, or belong to another user.
        pid = os.tcgetpgrp(window.child.child_fd)
        return cmdline_of_pid(pid)[0], cwd_of_process(pid)
    return "", window.get_cwd_of_child() or ""


def _requested_review(prompt: str) -> str:
    """The pull request that a prompt wants reviewed, for example with /code-review high 12."""
    if "review" not in prompt.lower():
        return ""
    option = r"(?:low|medium|high|xhigh|max|ultra|--max-findings \S+|--(?!max-findings)\S+) "
    found = PULL_REQUEST.search(prompt) or re.search(rf"(?:#|^/\S+ (?:{option})*)(\d+)\b", prompt)
    return found[1] if found else ""


def _note_pull_request(window) -> None:
    """Remember the pull requests that Claude Code's screen mentions, as they can scroll away."""
    notes = window.user_vars
    if "in_claude" not in notes:
        for note in ("reviewed_pr", "first_pr", "branch_pr"):
            notes.pop(note, None)
        return
    above, below = _prompt_lines(window.screen)
    if not below:
        return
    rows = [str(window.screen.line(y)).rstrip() for y in range(window.screen.lines)]
    # A conversation starts with the logo. Sent prompts have the same symbol as the one being
    # typed, and their other lines are indented.
    *before, conversation = CONVERSATION_START.split("\n".join(rows[:above]))
    prompts = re.findall(r"^❯ (.+(?:\n  \w.*)*)", conversation, re.MULTILINE)
    prompts = [" ".join(prompt.split()) for prompt in prompts]
    reviews = [number for prompt in prompts if (number := _requested_review(prompt))]
    if reviews:
        notes["reviewed_pr"] = reviews[-1]
    first = next((prompt for prompt in prompts if prompt[0] != "/"), "") if before else ""
    if found := PULL_REQUEST.search(first):
        notes["first_pr"] = found[0]
    if before and not re.search(r"^[❯⏺✻]|⎿", conversation, re.MULTILINE):  # after /clear
        notes.pop("reviewed_pr", None)
        notes.pop("first_pr", None)
    # Below the prompt, next to the mode, is the open pull request of the current branch.
    footer = next((row for row in rows[below:] if re.match(r"\s*(⏵⏵|⏸)", row)), "")
    if found := re.search(r"PR #(\d+)(?!\S)", footer):
        notes["branch_pr"] = found[1]
    elif footer:
        notes.pop("branch_pr", None)


def _pull_request(window, session: str, repository: str, checkout: str) -> str:
    """The number of the pull request that a tab is about, if it is about one."""
    notes = window.user_vars if session else {}
    number = notes.get("reviewed_pr") or notes.get("branch_pr")
    if not number:
        texts = [window.title, window.last_cmd_cmdline, notes.get("first_pr", "")] * bool(session)
        if os.path.basename(checkout) != os.path.basename(repository):
            texts.append(os.path.basename(checkout))
        found = PULL_REQUEST.search("\n".join(texts))
        number = found[1] if found else ""
    return f"#{number}" if number else ""


@lru_cache
def _repository(path: str, minute: int) -> tuple[str, str, str]:
    """The repository that a folder is in: an id, its main folder, and the worktree's folder.

    All three are the folder itself if it isn't in a repository.
    All worktrees and clones have the same id, so pull requests that each have one do too.
    The minute is there to look again after a while, as a folder can become a repository.
    """
    folder = path
    while not (folder and os.path.exists(os.path.join(folder, ".git"))):
        if folder in ("", "/"):
            return path, path, path
        folder = os.path.dirname(folder)
    checkout = folder
    git = os.path.join(folder, ".git")
    with suppress(OSError, ValueError):  # In a worktree, it's a file that leads to the main one.
        git = os.path.join(folder, Path(git).read_text().removeprefix("gitdir:").strip())
        git = os.path.join(git, Path(git, "commondir").read_text().strip())
        folder = re.sub(r"/?\.(git|bare)$", "", os.path.realpath(git))
    with suppress(OSError, ValueError):
        config = Path(git, "config").read_text()
        url = re.search(r'\[remote "origin"\][^[]*?\surl\s*=\s*(\S+)', config)
        if url:
            return "/".join(re.split("[/:]", url[1].removesuffix(".git"))[-2:]), folder, checkout
    return folder, folder, checkout


def _folder_name(path: str) -> str:
    name = "~" if path == os.path.expanduser("~") else os.path.basename(path) or path
    if name in FOLDER_NAMES or len(name) <= LONGEST_FOLDER:
        return FOLDER_NAMES.get(name, name)
    words = re.findall(r"[A-Z]?[a-z]+|[A-Z]+(?![a-z])|[0-9]+", name)
    if len(words) > 2:
        return "".join(word[0] for word in words)
    return name[: LONGEST_FOLDER - 1] + "…"


def _program_icon(command: str) -> str:
    program = os.path.basename(command).lower().rstrip("0123456789.")  # python3.15
    return PROGRAM_ICONS.get(program, SHELL_ICON)


def _icon_and_name(
    kitty_tab, program: str, path: str, repository: str, main_folder: str, checkout: str
) -> tuple[str, str]:
    """What the tab's focused split is running, and a name for the tab."""
    window = kitty_tab.active_window
    elsewhere = repository not in (shared_repository, "")
    folder = _folder_name(main_folder)
    name = window.title
    session = next((v for v in SESSION_ICONS if v in window.user_vars), "")
    pull_request = _pull_request(window, session, repository, checkout)
    if session:
        icon, program = SESSION_ICONS[session], session.removeprefix("in_")
        # Before a session has a title, it's one of these.
        if pull_request or name in ("Claude Code", window.last_cmd_cmdline):
            name = ""
    else:  # the title is the folder's path at a prompt, and the typed command while one runs
        icon = _program_icon(program)
        command, _, arguments = name.partition(" ")
        if icon != SHELL_ICON and _program_icon(command) == icon:  # the icon says it already
            name = arguments
        name = name.rsplit("/", 1)[-1]
        if name in (_folder_name(path), os.path.basename(path)):
            name = ""
    name = name or pull_request
    if not name and icon == SHELL_ICON and path != main_folder:  # in a subfolder or a worktree
        name = os.path.basename(path)
        if not elsewhere:  # the right end shows the repository's name already
            name = name.removeprefix(os.path.basename(main_folder) + "-")
        name = _folder_name(name)
    elif not name:
        name = folder if elsewhere else os.path.basename(program).lstrip("-").lower()
    elif elsewhere and (session or shared_repository or name == pull_request):
        if not re.match(re.escape(folder) + r"\b", name, re.IGNORECASE):
            name = f"{folder}: {name}"
    return icon, kitty_tab.name or name or window.title


def _with_label(tab: TabBarData, index: int) -> tuple[str, TabBarData]:
    global labels, shared_repository, shared_folder, frame_timer
    kitty_tab = get_boss().tab_for_id(tab.tab_id)
    if index == 1 and kitty_tab is not None:
        tabs = [t for t in kitty_tab.tab_manager_ref() if t.active_window]
        running = [_running_program(t.active_window) for t in tabs]
        minute = int(monotonic() / 60)
        places = [_repository(path, minute) for _, path in running]
        counts = Counter(repository for repository, *_ in places if repository)
        shared_repository, count = counts.most_common(1)[0] if counts else ("", 0)
        if count == 1 and len(counts) > 1:
            shared_repository = ""
        folders = (folder for repository, folder, _ in places if repository == shared_repository)
        shared_folder = min(folders, key=len, default="")  # a second clone is often named repo-2
        labels = {t.id: _icon_and_name(t, *r, *p) for t, r, p in zip(tabs, running, places)}
    icon, name = labels.get(tab.tab_id, ("", tab.title))
    status = TabAccessor(tab.tab_id).program_status[:1]
    if status == WORKING and icon == CLAUDE_LOGO:
        status = CLAUDE_FRAMES[frame % len(CLAUDE_FRAMES)]
        if frame_timer is None:
            frame_timer = add_timer(_draw_next_frame, FRAME_TIME, False)
    return status or icon, tab._replace(title=name)


def _draw_next_frame(_):
    global frame, frame_timer
    frame += 1
    frame_timer = None
    for tab_manager in get_boss().all_tab_managers:
        if any(TabAccessor(t.id).program_status.startswith(WORKING) for t in tab_manager):
            tab_manager.mark_tab_bar_dirty()


def _shorten(draw_data: DrawData, tab: TabBarData, index: int, room: int) -> TabBarData:
    """Cut the end off a title that doesn't fit, which leaves the folder before it."""
    around = apply_title_template(draw_data, tab._replace(title=""), index)
    room = max(1, room - wcswidth(around))
    if wcswidth(tab.title) <= room:
        return tab
    end = truncate_point_for_length(tab.title, room - 1)
    return tab._replace(title=tab.title[:end].rstrip(" :") + "…")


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
    icon: str,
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
    if icon:
        if not tab.is_active and tab.inactive_fg is None:
            screen.cursor.fg = background_icon_color
        screen.draw(f" {icon} ")  # kitty draws icons up to two cells wide
        screen.cursor.fg = tab_fg
    screen.draw(" ")
    screen.cursor.bg = tab_bg
    after = len(" " + SEPARATOR_SYMBOL) + right_share
    room = before + max_title_length - after - screen.cursor.x
    draw_title(draw_data, screen, _shorten(draw_data, tab, index, room), index)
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
    if not is_last or not cells:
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
    for window in get_boss().all_windows:
        _note_pull_request(window)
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
right_share = 0  # what each tab gives up for it, so the last one doesn't pay for it all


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
    global right_share
    if timer_id is None:
        timer_id = add_timer(_redraw_tab_bar, REFRESH_TIME, True)
    tab = _with_claude_color(tab, index)
    icon, tab = _with_label(tab, index)
    # cells = get_battery_cells()
    cells = []
    if shared_folder:
        cells.append((folder_color, f" {FOLDER_ICON}  {_folder_name(shared_folder)}"))
    right_status_length = RIGHT_MARGIN if cells else 0
    for cell in cells:
        right_status_length += wcswidth(str(cell[1]))
    tabs = max(1, len(labels))
    right_share = (right_status_length + tabs - index) // tabs  # adds up to the whole width

    screen.cursor.fg = as_rgb(draw_data.tab_fg(tab))
    _draw_icon(screen, index)
    _draw_left_status(
        draw_data,
        screen,
        tab,
        icon,
        before,
        max_title_length,
        index,
        is_last,
        extra_data,
    )
    if extra_data.for_layout:  # kitty is only asking how wide the tab would like to be
        screen.cursor.x += right_share
        return screen.cursor.x
    _draw_right_status(
        screen,
        is_last,
        cells,
    )
    return screen.cursor.x
