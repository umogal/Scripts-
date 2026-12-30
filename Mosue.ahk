#Requires AutoHotkey v2.0
#SingleInstance Force
#MaxThreadsPerHotkey 1

; ==========================================================
; ARMA 3 - AUTOMATIC FOV RESTORATION (AutoHotkey v2.0)
; ==========================================================
;
; Features:
; - Automatic zoom restoration ({NumpadSub} x2) after ADS.
; - Supports HOLD and TOGGLE ADS configurations.
; - RMB passes through to Arma 3 regardless of held modifiers.
; - Cancels stale restoration timers using generation tokens.
; - Revalidates game focus and physical mouse state.
; - Prevents interrupted or repeating restoration sequences.
;
; F10: Enable / Disable automation (when Arma 3 is active)
; F11: Cancel pending restoration (when Arma 3 is active)
;
; ==========================================================


; ================= CONFIGURATION ==========================

; "hold"   = ADS activates while RMB is held.
; "toggle" = Each RMB click toggles ADS on/off.
; Match this to your Arma 3 key bindings.
global ADS_MODE := "hold"

; Delay after releasing RMB (milliseconds). Must be >= 0.
global RESTORE_DELAY_MS := 600

; Delay after completion of the first keypress (milliseconds). Must be >= 0.
global RESTORE_GAP_AFTER_FIRST_MS := 150

; Synthetic key hold duration (milliseconds). Must be >= 0.
global KEY_PRESS_DURATION_MS := 25

; Status tooltip duration (milliseconds). Must be > 0.
global STATUS_DURATION_MS := 1200


; ================= INITIALIZATION ========================

; v2.0 uses a function call instead of the removed #InstallMouseHook directive.
InstallMouseHook()

SendMode "Event"
SetKeyDelay -1, KEY_PRESS_DURATION_MS

; Normalize and validate configuration before registering runtime state.
ADS_MODE := StrLower(Trim(ADS_MODE))
ValidateConfig()

global RestoreEnabled := true
global RestoreToken := 0

; Active one-shot timer closure references.
global FirstRestoreTimer := 0
global SecondRestoreTimer := 0

; Mouse input tracking.
global RButtonStartedInGame := false

; Used only in TOGGLE mode.
global ToggleAdsActive := false

; Ensure timers and tooltips are released cleanly on exit/reload.
OnExit(CleanupOnExit)


; ==========================================================
; F10 / F11 - AUTOMATION CONTROLS (ARMA 3 ONLY)
; ==========================================================

#HotIf IsArmaActive()

F10:: {
    global RestoreEnabled

    Critical "On"
    RestoreEnabled := !RestoreEnabled
    CancelPendingRestoration()
    Critical "Off"

    ShowStatus("FOV Automation: " . (RestoreEnabled ? "ON" : "OFF"))
}

F11:: {
    Critical "On"
    CancelPendingRestoration()
    Critical "Off"

    ShowStatus("Pending restoration cancelled")
}

#HotIf


; ==========================================================
; RMB INPUT (GLOBAL, PASSTHROUGH, MODIFIER-AGNOSTIC)
; ==========================================================
;
; The tilde (~) passes RMB through to Arma 3.
; The wildcard (*) ensures presses and releases are tracked
; even while Shift (sprint), Ctrl (crouch), or Alt (free look)
; are held, preventing missed restorations and stuck state.
;
; No synthetic input is ever sent outside Arma 3.
;
; ==========================================================

*~RButton:: {
    HandleRButtonDown()
}

*~RButton Up:: {
    HandleRButtonUp()
}


; ==========================================================
; RMB DOWN
; ==========================================================

HandleRButtonDown() {
    global RButtonStartedInGame, ADS_MODE, ToggleAdsActive

    Critical "On"

    ; Record where this physical press began.
    RButtonStartedInGame := IsArmaActive()

    ; Immediately invalidate any pending restoration sequence.
    CancelPendingRestoration()

    ; A mouse click outside the game resets tracked toggle state.
    if (!RButtonStartedInGame && ADS_MODE = "toggle")
        ToggleAdsActive := false
}


; ==========================================================
; RMB UP
; ==========================================================

HandleRButtonUp() {
    global RButtonStartedInGame
    global ADS_MODE, ToggleAdsActive, RestoreEnabled

    Critical "On"

    ; Ignore releases whose corresponding press did not begin inside Arma 3.
    if !RButtonStartedInGame
        return

    RButtonStartedInGame := false

    ; Never schedule restoration if focus left Arma 3 before release.
    if !IsArmaActive() {
        CancelPendingRestoration()
        if (ADS_MODE = "toggle")
            ToggleAdsActive := false
        return
    }

    ; Handle click-to-toggle ADS.
    if (ADS_MODE = "toggle") {
        ToggleAdsActive := !ToggleAdsActive
        ; ADS was just activated; do not zoom out yet.
        if ToggleAdsActive
            return
    }

    ; Automation may have been disabled while RMB was held.
    if !RestoreEnabled
        return

    ScheduleRestore()
}


; ==========================================================
; SCHEDULE RESTORATION
; ==========================================================

ScheduleRestore() {
    global RestoreEnabled, ADS_MODE, ToggleAdsActive
    global RButtonStartedInGame
    global RestoreToken, FirstRestoreTimer
    global RESTORE_DELAY_MS

    Critical "On"

    ; Validate all preconditions before scheduling.
    if !RestoreEnabled
        return
    if !IsArmaActive()
        return
    if RButtonStartedInGame
        return
    if GetKeyState("RButton", "P")
        return
    if (ADS_MODE = "toggle" && ToggleAdsActive)
        return

    ; Clear any previous restoration sequence and advance token.
    CancelPendingRestoration()

    ; Capture the current generation token for this sequence.
    token := RestoreToken

    ; Guard against 0 ms delay producing immediate synchronous behavior edge cases.
    delay := RESTORE_DELAY_MS > 0 ? -RESTORE_DELAY_MS : -1

    FirstRestoreTimer := () => RestoreFirstPress(token)
    SetTimer(FirstRestoreTimer, delay)
}


; ==========================================================
; FIRST NUMPAD MINUS PRESS
; ==========================================================

RestoreFirstPress(token) {
    global FirstRestoreTimer, SecondRestoreTimer
    global RESTORE_GAP_AFTER_FIRST_MS

    Critical "On"

    ; Release closure reference immediately on entry.
    FirstRestoreTimer := 0

    ; Validate immediately before synthetic key injection.
    if !CanRestore(token)
        return

    ; Send plain NumpadSub (intentionally without {Blind} so Arma 3
    ; receives the un-modified zoom-out key binding).
    SendEvent "{NumpadSub}"

    ; Revalidate after the first press completes (checks token and physical RMB).
    if !CanRestore(token)
        return

    gap := RESTORE_GAP_AFTER_FIRST_MS > 0 ? -RESTORE_GAP_AFTER_FIRST_MS : -1

    SecondRestoreTimer := () => RestoreSecondPress(token)
    SetTimer(SecondRestoreTimer, gap)
}


; ==========================================================
; SECOND NUMPAD MINUS PRESS
; ==========================================================

RestoreSecondPress(token) {
    global SecondRestoreTimer

    Critical "On"

    ; Release closure reference immediately on entry.
    SecondRestoreTimer := 0

    ; Final validation before second zoom-out press.
    if !CanRestore(token)
        return

    SendEvent "{NumpadSub}"
}


; ==========================================================
; RESTORATION VALIDATION
; ==========================================================

CanRestore(token) {
    global RestoreEnabled, RestoreToken
    global ADS_MODE, ToggleAdsActive
    global RButtonStartedInGame

    if (token != RestoreToken)
        return false
    if !RestoreEnabled
        return false
    if !IsArmaActive()
        return false
    if RButtonStartedInGame
        return false
    if GetKeyState("RButton", "P")
        return false
    if (ADS_MODE = "toggle" && ToggleAdsActive)
        return false

    return true
}


; ==========================================================
; CANCEL / INVALIDATE RESTORATION
; ==========================================================

CancelPendingRestoration() {
    global RestoreToken
    global FirstRestoreTimer, SecondRestoreTimer

    Critical "On"

    ; Invalidate every previously captured token.
    RestoreToken += 1

    if IsObject(FirstRestoreTimer)
        SetTimer(FirstRestoreTimer, 0)

    if IsObject(SecondRestoreTimer)
        SetTimer(SecondRestoreTimer, 0)

    FirstRestoreTimer := 0
    SecondRestoreTimer := 0
}


; ==========================================================
; CONFIGURATION VALIDATION
; ==========================================================

ValidateConfig() {
    global ADS_MODE
    global RESTORE_DELAY_MS, RESTORE_GAP_AFTER_FIRST_MS
    global KEY_PRESS_DURATION_MS, STATUS_DURATION_MS

    if (ADS_MODE != "hold" && ADS_MODE != "toggle")
        throw ValueError("ADS_MODE must be 'hold' or 'toggle'.", -1, ADS_MODE)

    if (!IsInteger(RESTORE_DELAY_MS) || RESTORE_DELAY_MS < 0)
        throw ValueError("RESTORE_DELAY_MS must be a non-negative integer.", -1, RESTORE_DELAY_MS)

    if (!IsInteger(RESTORE_GAP_AFTER_FIRST_MS) || RESTORE_GAP_AFTER_FIRST_MS < 0)
        throw ValueError("RESTORE_GAP_AFTER_FIRST_MS must be a non-negative integer.", -1, RESTORE_GAP_AFTER_FIRST_MS)

    if (!IsInteger(KEY_PRESS_DURATION_MS) || KEY_PRESS_DURATION_MS < 0)
        throw ValueError("KEY_PRESS_DURATION_MS must be a non-negative integer.", -1, KEY_PRESS_DURATION_MS)

    if (!IsInteger(STATUS_DURATION_MS) || STATUS_DURATION_MS <= 0)
        throw ValueError("STATUS_DURATION_MS must be a positive integer.", -1, STATUS_DURATION_MS)
}


; ==========================================================
; GAME DETECTION
; ==========================================================

IsArmaActive() {
    return WinActive("ahk_exe arma3_x64.exe")
        || WinActive("ahk_exe arma3.exe")
}


; ==========================================================
; STATUS DISPLAY
; ==========================================================

ShowStatus(message) {
    global STATUS_DURATION_MS

    ToolTip(message)
    SetTimer(ClearToolTip, -STATUS_DURATION_MS)
}


ClearToolTip() {
    ToolTip()
}


; ==========================================================
; EXIT CLEANUP
; ==========================================================

CleanupOnExit(ExitReason, ExitCode) {
    CancelPendingRestoration()
    SetTimer(ClearToolTip, 0)
    ToolTip()
}
