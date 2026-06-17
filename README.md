# Auto Greyscale Toggle

Automatically turns the Windows colour filter (greyscale) **off** while you're working in your chosen apps, and **on** everywhere else.

Running a greyscale desktop cuts visual noise and distraction — but colour carries real meaning in development tools: syntax highlighting, red/green diff markers, and error/warning states. This script gives you both: monochrome everywhere by default, full colour exactly where it matters.

A small AutoHotkey v2 utility, no dependencies beyond AutoHotkey itself.

---

## Features

- **Per-application colour** — full colour in the apps you list, greyscale everywhere else.
- **Self-healing** — reads the actual filter state from the registry on every cycle, so it can't drift out of sync. If you (or Windows) change the filter behind its back, it corrects on the next tick.
- **Respects manual toggles** — press `Win+Ctrl+C` yourself and the script honours your choice until you switch to a different window.
- **Handles the Windows shell correctly** — the desktop, File Explorer windows, and the Alt+Tab switcher all run under `explorer.exe`; the script tells them apart so the desktop and File Explorer go greyscale while transient switchers are ignored (no flicker).
- **Easy to configure** — add an app by writing one line: its executable name.

---

## Requirements

- [AutoHotkey v2.0](https://www.autohotkey.com/) or newer
- Windows 10 (tested) or 11 with **Settings → Accessibility → Colour filters** available, and the `Win+Ctrl+C` keyboard shortcut working

> Confirm `Win+Ctrl+C` toggles greyscale manually **before** using this script. Everything here is built on top of that shortcut.

---

## Setup

1. Install AutoHotkey v2.
2. Download [`auto-greyscale-toggle.ahk`](auto-greyscale-toggle.ahk).
3. Double-click to run it. (To confirm it's running, look for the green AutoHotkey **H** icon in your system tray.)
4. **Start with greyscale ON** — the script takes over from there.

### Run it automatically at login (optional)

1. Press `Win+R`, type `shell:startup`, press Enter.
2. Drop a copy of the `.ahk` file — or a shortcut to it — into that folder.

It will now start with Windows.

---

## Configuration

Open the script in any text editor. The only thing most people need to touch is the `DevApps` list near the top:

```ahk
global DevApps := [
    "zed.exe",                  ; Zed editor
    "Code.exe",                 ; VS Code
    "WindowsTerminal.exe"       ; Windows Terminal (covers WSL + PowerShell)
]
```

Add a line for any app you want kept in full colour, for example:

```ahk
global DevApps := [
    "zed.exe",
    "Code.exe",
    "WindowsTerminal.exe",
    "rider64.exe",              ; JetBrains Rider
    "Obsidian.exe"              ; Obsidian
]
```

Save and restart the script (right-click the tray icon → **Reload Script**, or exit and relaunch).

### Finding an app's process name

Match is by **executable name**, not window title — some apps (Zed, for one) don't put their name in the title bar, so the process name is the reliable handle.

- **Task Manager** → **Details** tab → find the app, read the name in the *Name* column, or
- **Window Spy** (bundled with AutoHotkey) → focus the app and read the `ahk_exe` value.

Matching is case-insensitive, so `Code.exe` and `code.exe` both work.

### Other settings

Two secondary values sit in the same configuration block:

| Setting | Default | What it does |
|---|---|---|
| `PollInterval` | `500` | How often (ms) the script checks the active window. |
| `ToggleCooldown` | `1000` | Minimum gap (ms) between the script's own toggles. Prevents a double-toggle while Windows is still writing the new state. |

The defaults are fine for normal use.

---

## How it works

Windows toggles its colour filter with `Win+Ctrl+C` and stores the on/off state in a registry value:

```
HKCU\Software\Microsoft\ColorFiltering\Active     (1 = on, 0 = off)
```

Every `PollInterval` milliseconds the script:

1. Reads that registry value — the **single source of truth** for the current filter state.
2. Works out what the *active window* should have (colour for a configured app, greyscale otherwise).
3. Sends `Win+Ctrl+C` **only if** the two disagree.

Because there's no internally-tracked flag, the script can't get stuck in an inverted state — it always reacts to reality. That's what makes it self-healing.

Two details worth knowing:

- **`explorer.exe` disambiguation.** The desktop, File Explorer, and the Alt+Tab switcher share one process name, so the script checks the *window class* instead: `Progman`/`WorkerW` is the desktop, `CabinetWClass` is a File Explorer window, and genuine switcher surfaces are skipped. This is why showing the desktop (`Win+D`) and opening File Explorer both apply greyscale, while Alt+Tab doesn't cause a flicker.
- **Cooldown.** After the script sends `Win+Ctrl+C`, Windows may not have written the new registry value before the next poll fires. The cooldown gives the state time to settle so a single switch doesn't get toggled twice.

---

## Troubleshooting

**Nothing happens — greyscale never changes.**
Confirm `Win+Ctrl+C` toggles greyscale *manually* first (enable the shortcut under **Settings → Accessibility → Colour filters**). Then check the script is actually running (green **H** in the system tray).

**One specific app won't switch to colour.**
Its process name probably isn't in `DevApps`, or isn't spelled the way you expect. Check the real name via Task Manager → Details or Window Spy, and add it. Remember: match by *process name*, not window title.

**Greyscale flickers briefly during Alt+Tab.**
Expected, and harmless — during the switch animation the focused window's class can read momentarily as something else. The self-healing loop settles it within a cycle once you land on the real window.

**I also use f.lux / Night Light with a colour tint.**
No conflict. This script only controls the *greyscale colour filter*; a warm/red tint from f.lux or Night Light is a separate layer and is left untouched.

---

## License

MIT — see [`LICENSE`](LICENSE).

---

## Contributing

Issues and pull requests welcome. This is a small single-file utility; if you've found a window class or shell surface that needs special handling, that's especially useful to report.
