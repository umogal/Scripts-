
#Requires AutoHotkey v2.0
#SingleInstance Force
#InstallMouseHook
#MaxThreadsPerHotkey 1

; ==========================================================
; ARMA 3 - AUTOMATIC FOV RESTORATION
; ==========================================================
;
; Features:
; - Automatic zoom restoration after ADS.
; - Supports HOLD and TOGGLE ADS configurations.
; - RMB passes through to Arma 3.
; - Cancels stale restoration timers.
; - Revalidates game focus and physical mouse state.
; - Prevents interrupted restoration sequences.
;
; F10: Enable / Disable automation
; F11: Cancel pending restoration
;
; ==========================================================


; ================= CONFIGURATION ==========================

; "hold"   = ADS activates while RMB is held.
; "toggle" = Each RMB click toggles ADS on/off.
;
; IMPORTANT: Match this to your Arma 3 key bindings.

global ADS_MODE := "hold"

; Delay after releasing RMB (milliseconds).
global RESTORE_DELAY_MS := 600

; Delay after completion of the first keypress.
global RESTORE_GAP_AFTER_FIRST_MS := 150

; Synthetic key hold duration.
global KEY_PRESS_DURATION_MS := 25

; Status tooltip duration.
global STATUS_DURATION_MS := 1200


; ================= INITIALIZATION ========================

SendMode "Event"
SetKeyDelay -1, KEY_PRESS_DURATION_MS

global RestoreEnabled := true
global RestoreToken := 0

; Active timer references.
global FirstRestoreTimer := 0
global SecondRestoreTimer := 0

; Mouse input tracking.
global RButtonStartedInGame := false

; Used only in TOGGLE mode.
global ToggleAdsActive := false

if (ADS_MODE != "hold" && ADS_MODE != "toggle")
    throw Error("ADS_MODE must be 'hold' or 'toggle'.")


; ==========================================================
; F10 - ENABLE / DISABLE AUTOMATION
; ==========================================================

#HotIf IsArmaActive()

F10:: {
    global RestoreEnabled

    Critical "On"

    RestoreEnabled := !RestoreEnabled

    ; Invalidate and cancel all pending restoration.
    CancelPendingRestoration()

    ShowStatus(
        "FOV Automation: "
        (RestoreEnabled ? "ON" : "OFF")
    )
}


; ==========================================================
; F11 - CANCEL PENDING RESTORATION
; ==========================================================

F11:: {
    Critical "On"

    CancelPendingRestoration()

    ShowStatus("Pending restoration cancelled")
}

#HotIf


; ==========================================================
; RMB INPUT
; ==========================================================
;
; The tilde (~) ensures RMB is passed through.
;
; These hotkeys are intentionally global so a release
; outside the game cannot leave stale input state behind.
;
; No synthetic input is sent outside Arma 3.
;
; ==========================================================

~RButton:: {
    HandleRButtonDown()
}

~RButton Up:: {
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

    ; Immediately invalidate previous restoration.
    CancelPendingRestoration()

    ; A mouse click outside the game invalidates our
    ; tracked toggle state.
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

    ; Ignore releases whose corresponding press did not
    ; begin inside Arma 3.
    if !RButtonStartedInGame {
        return
    }

    RButtonStartedInGame := false

    ; Never schedule restoration outside Arma.
    if !IsArmaActive() {
        CancelPendingRestoration()

        if (ADS_MODE = "toggle")
            ToggleAdsActive := false

        return
    }

    ; Handle click-to-toggle ADS.
    if (ADS_MODE = "toggle") {

        ToggleAdsActive := !ToggleAdsActive

        ; ADS has just been activated.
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

    ; Validate before scheduling.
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

    ; Clear any previous restoration sequence.
    CancelPendingRestoration()

    ; Capture the current generation token.
    token := RestoreToken

    ; Schedule the first restoration press.
    FirstRestoreTimer := () => RestoreFirstPress(token)

    SetTimer(
        FirstRestoreTimer,
        -RESTORE_DELAY_MS
    )
}


; ==========================================================
; FIRST NUMPAD MINUS PRESS
; ==========================================================

RestoreFirstPress(token) {
    global FirstRestoreTimer, SecondRestoreTimer
    global RESTORE_GAP_AFTER_FIRST_MS

    Critical "On"

    FirstRestoreTimer := 0

    ; Validate immediately before injection.
    if !CanRestore(token)
        return

    ; First zoom-out press.
    SendEvent "{NumpadSub}"

    ; Revalidate after the first press.
    if !CanRestore(token)
        return

    ; Schedule second press independently.
    SecondRestoreTimer := () => RestoreSecondPress(token)

    SetTimer(
        SecondRestoreTimer,
        -RESTORE_GAP_AFTER_FIRST_MS
    )
}


; ==========================================================
; SECOND NUMPAD MINUS PRESS
; ==========================================================

RestoreSecondPress(token) {
    global SecondRestoreTimer

    Critical "On"

    SecondRestoreTimer := 0

    ; Final validation.
    if !CanRestore(token)
        return

    ; Second zoom-out press.
    SendEvent "{NumpadSub}"
}


; ==========================================================
; RESTORATION VALIDATION
; ==========================================================

CanRestore(token) {
    global RestoreEnabled, RestoreToken
    global ADS_MODE, ToggleAdsActive
    global RButtonStartedInGame

    ; Reject obsolete callbacks.
    if (token != RestoreToken)
        return false

    if !RestoreEnabled
        return false

    ; Game must remain active.
    if !IsArmaActive()
        return false

    ; Never restore during physical RMB input.
    if RButtonStartedInGame
        return false

    if GetKeyState("RButton", "P")
        return false

    ; Never restore while tracked toggle ADS is active.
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

    ; Stop the first timer if it still exists.
    if IsObject(FirstRestoreTimer)
        SetTimer(FirstRestoreTimer, 0)

    ; Stop the second timer if it still exists.
    if IsObject(SecondRestoreTimer)
        SetTimer(SecondRestoreTimer, 0)

    FirstRestoreTimer := 0
    SecondRestoreTimer := 0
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

    SetTimer(ClearToolTip, 0)

    SetTimer(
        ClearToolTip,
        -STATUS_DURATION_MS
    )
}


ClearToolTip() {
    ToolTip()
}
