"""Collects app icon names from the installed .desktop files, by executable name"""

import configparser
import glob
import os
import shlex
import warnings

# The user's folder first: its entries override the system's.
DESKTOP_FOLDERS = [
    "~/.local/share/applications",
    "/usr/share/applications",
    "/var/lib/flatpak/exports/share/applications",
]
DESKTOP_SECTION = "Desktop Entry"
# Launchers and interpreters: the app they run has another name.
GENERIC_COMMANDS = {
    "sh",
    "bash",
    "zsh",
    "fish",
    "env",
    "python",
    "python3",
    "perl",
    "java",
    "flatpak",
    "sudo",
    "pkexec",
    "xdg-open",
    "gtk-launch",
}


def list_desktop_files() -> list[str]:
    paths: list[str] = []
    for folder in DESKTOP_FOLDERS:
        pattern = os.path.join(os.path.expanduser(folder), "*.desktop")
        paths.extend(sorted(glob.glob(pattern)))
    return paths


def read_desktop_file(path: str) -> str:
    with open(path, "r", errors="replace") as raw:
        return raw.read()


def try_read_desktop_file(path: str) -> str | None:
    try:
        text = read_desktop_file(path)
    except OSError as error:
        warnings.warn(f"Received {error} while reading {path}")
        return None
    return text


def parse_desktop_entry(text: str) -> tuple[str, str] | None:
    # Exec and Icon of the [Desktop Entry] group; None if either is missing.
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    parser.read_string(text)
    if DESKTOP_SECTION not in parser:
        return None
    entry = parser[DESKTOP_SECTION]
    command = entry.get("Exec", "")
    icon = entry.get("Icon", "")
    if not command or not icon:
        return None
    return command, icon


def parse_exec_name(command: str) -> str | None:
    # "/usr/bin/kitty --single-instance %U" -> "kitty"; None for a launcher.
    words = shlex.split(command)
    if not words:
        return None
    name = os.path.basename(words[0])
    if name in GENERIC_COMMANDS:
        return None
    return name


def get_app_icons() -> dict[str, str]:
    icons: dict[str, str] = {}
    # Names taken by the app's own entry (kitty.desktop for kitty): an entry
    # that only runs it (yazi.desktop runs "kitty yazi") never replaces it.
    own_entry: set[str] = set()
    for path in list_desktop_files():
        text = try_read_desktop_file(path)
        if text is None:
            continue
        try:
            entry = parse_desktop_entry(text)
            name = parse_exec_name(entry[0]) if entry else None
        except (configparser.Error, ValueError) as error:
            warnings.warn(f"Skipped {path}: {error}")
            continue
        if not entry or not name or name in own_entry:
            continue
        if name == os.path.basename(path).removesuffix(".desktop"):
            icons[name] = entry[1]
            own_entry.add(name)
        else:
            _ = icons.setdefault(name, entry[1])
    return icons


if __name__ == "__main__":
    for exec_name, icon_name in sorted(get_app_icons().items()):
        print(f"{exec_name} -> {icon_name}")
