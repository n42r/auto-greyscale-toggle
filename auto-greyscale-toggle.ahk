#Requires AutoHotkey v2.0
; =============================================================================
;  Auto Greyscale Toggle
; =============================================================================
;  Automatically turns the Windows colour filter (greyscale) OFF while you are
;  working in your chosen "dev" applications, and back ON everywhere else.
;
;  The idea: run a monochrome desktop to cut visual noise, but keep full colour
;  exactly where it carries meaning — syntax highlighting, diff markers
;  (red/green), and error/warning states in your editor and terminal.
;
;  ---------------------------------------------------------------------------
;  HOW IT WORKS
;  ---------------------------------------------------------------------------
;  Windows toggles its colour filter with Win+Ctrl+C and stores the on/off
;  state in this registry value (1 = on, 0 = off):
;      HKCU\Software\Microsoft\ColorFiltering\Active
;
;  On every poll the script reads that value as the single source of truth,
;  compares it to what the *current* window should have, and sends Win+Ctrl+C
;  only when the two disagree. There is no internally-tracked on/off flag, so
;  the script cannot drift out of sync: if anything (you, or Windows itself)
;  changes the filter behind its back, it just corrects on the next cycle.
;  This "read reality, then correct" loop is what makes it self-healing.
;
;  ---------------------------------------------------------------------------
;  REQUIREMENTS
;  ---------------------------------------------------------------------------
;  - AutoHotkey v2.0 or newer            https://www.autohotkey.com/
;  - Windows 10/11 with Settings > Accessibility > Colour filters available,
;    and the Win+Ctrl+C shortcut working. Confirm that shortcut toggles
;    greyscale manually BEFORE relying on this script.
;
;  ---------------------------------------------------------------------------
;  SETUP
;  ---------------------------------------------------------------------------
;  1. Save this file as auto-greyscale-toggle.ahk
;  2. (Optional) Auto-start it: press Win+R, type  shell:startup , press Enter,
;     and drop a copy (or shortcut) of this file into that folder.
;  3. Start with greyscale ON — the script manages it from there.
;
;  ---------------------------------------------------------------------------
;  CONFIGURATION
;  ---------------------------------------------------------------------------
;  Edit the DevApps array below — that is all most people need to touch.
;  Add the executable name of any app you want to keep in full colour.
;  To find an app's exact process name: open Task Manager > Details, or use
;  "Window Spy" (bundled with AutoHotkey) and read the ahk_exe value.
;
;  License: MIT — replace with your own preference before publishing.
; =============================================================================


; ============================== CONFIGURATION ================================

; Apps that should stay in FULL COLOUR (greyscale off while focused).
; Matching is case-insensitive. Add or remove entries freely.
global DevApps := [
    "zed.exe",                  ; Zed editor
    "Code.exe",                 ; VS Code
    "WindowsTerminal.exe"       ; Windows Terminal (covers WSL + PowerShell)
]

; System "switcher" surfaces to ignore, so a momentary focus change (Alt+Tab,
; Start-menu search, shell overlays) doesn't flip the filter. See the note in
; the main loop for why these three need careful handling.
global SwitcherProcesses := [
    "Explorer.EXE",             ; Alt+Tab / taskbar / shell surfaces
    "ShellExperienceHost.exe",  ; assorted shell overlays
    "SearchHost.exe"            ; Start-menu search
]

global PollInterval   := 500    ; how often to check the active window (ms)
global ToggleCooldown := 1000   ; minimum gap between our own toggles (ms)

; ============================================================================


; ----------------------------- internal state -------------------------------
; (No need to edit anything below this line for normal use.)
global lastToggleTime := 0      ; timestamp (A_TickCount) of our last toggle
global manualOverride := false  ; true while honouring a user's manual toggle
global overrideProcess := ""    ; window focused when the manual toggle happened


; Case-insensitive "is this process name in this list?" helper.
; Note: '=' is a case-insensitive comparison in AHK v2 ('==' is exact-case),
; which is why "Explorer.EXE" and "zed.exe" can be matched in any casing.
ProcessInList(name, list) {
    for index, item in list {
        if (name = item)
            return true
    }
    return false
}


; Respect a MANUAL Win+Ctrl+C press instead of instantly reverting it.
; The leading '~' lets the keystroke still reach Windows (so the filter really
; toggles) while ALSO running this handler. We record which window you were on;
; the main loop then leaves the filter alone until you move to another window.
;
; Keystrokes the script SENDS itself (Send "#^c") do NOT trigger this hotkey —
; AutoHotkey does not, by default, fire its own hotkeys from sent input — so an
; automatic correction is never mistaken for a manual override.
~#^c:: {
    global manualOverride, overrideProcess
    try
        overrideProcess := WinGetProcessName("A")
    catch
        overrideProcess := "__desktop__"   ; focus was on the bare desktop
    manualOverride := true
}


SetTimer(CheckActiveWindow, PollInterval)

CheckActiveWindow() {
    global lastToggleTime, manualOverride, overrideProcess
    global DevApps, SwitcherProcesses, ToggleCooldown

    ; Identify the active window. When the bare desktop has focus,
    ; WinGetProcessName can throw — treat that as a sentinel value.
    try {
        activeProcess := WinGetProcessName("A")
        activeClass   := WinGetClass("A")
    } catch {
        activeProcess := "__desktop__"
        activeClass   := ""
    }

    ; --- Disambiguate the three things that all run under explorer.exe -------
    ; The desktop, File Explorer windows, and the Alt+Tab switcher share the
    ; "explorer.exe" process name, so we can't tell them apart by process name
    ; alone. The window CLASS distinguishes them:
    ;     Progman / WorkerW  -> the desktop (e.g. after Win+D)
    ;     CabinetWClass      -> a File Explorer window
    ;     (other classes)    -> genuine switcher surfaces, skipped below
    isDesktop := (activeClass = "Progman"
              || activeClass = "WorkerW"
              || activeProcess = "__desktop__")

    isFileExplorer := (activeClass = "CabinetWClass")

    ; Skip ONLY genuine switcher surfaces — never the desktop or a File Explorer
    ; window, both of which are real places we want greyscale to apply.
    ; "Skip" here means: leave the current filter state untouched this cycle.
    if (!isDesktop && !isFileExplorer && ProcessInList(activeProcess, SwitcherProcesses))
        return

    ; --- Honour a manual toggle until focus moves elsewhere ------------------
    if manualOverride {
        if (activeProcess = overrideProcess)
            return                  ; still on that window — respect the choice
        manualOverride := false     ; moved on — resume automatic behaviour
    }

    ; Is the focused app one we want kept in full colour?
    isDevApp := ProcessInList(activeProcess, DevApps)

    ; Read the ACTUAL filter state from the registry (the source of truth).
    try
        actualGreyOn := RegRead("HKCU\Software\Microsoft\ColorFiltering", "Active") = 1
    catch
        return                      ; can't read state — do nothing this cycle

    ; Desired state: colour in dev apps, greyscale everywhere else.
    shouldBeGrey := !isDevApp

    ; Correct only on a genuine mismatch. The cooldown guards a race condition:
    ; after we Send Win+Ctrl+C, Windows may not have written the new registry
    ; value before the next poll fires, which could cause a double-toggle.
    ; Waiting ToggleCooldown ms lets the state settle before we act again.
    if (shouldBeGrey != actualGreyOn) && (A_TickCount - lastToggleTime > ToggleCooldown) {
        Send "#^c"
        lastToggleTime := A_TickCount
    }
}
