
#Requires AutoHotkey v2.0
#SingleInstance Force
#InstallMouseHook

SendMode "Event"
SetKeyDelay 25, 25

; ==========================================
; ARMA 3 FOV AUTOMATION - HOLD MODE
; ==========================================

global RestoreEnabled := true
global RestoreToken := 0

; Timing (milliseconds)
global RESTORE_DELAY_MS := 600
global RESTORE_KEY_INTERVAL_MS := 150


; ==========================================
; F10: ENABLE / DISABLE AUTOMATION
; ==========================================

F10:: {
    global RestoreEnabled, RestoreToken

    RestoreEnabled := !RestoreEnabled

    ; Invalidate pending restoration.
    RestoreToken += 1

    ShowStatus("FOV Automation: " (RestoreEnabled ? "ON" : "OFF"))
}


; ==========================================
; F11: CANCEL PENDING RESTORATION
; ==========================================

F11:: {
    global RestoreToken

    RestoreToken += 1

    ShowStatus("Pending restoration cancelled")
}


; ==========================================
; RMB INPUT - ARMA 3 ONLY
; ==========================================

#HotIf IsArmaActive()

; RMB DOWN:
; Cancel any scheduled FOV restoration.
; The ~ prefix passes RMB through to Arma.
~RButton:: {
    global RestoreToken

    RestoreToken += 1
}

; RMB UP:
; Schedule FOV restoration after ADS is released.
~RButton Up:: {
    global RestoreEnabled

    if !RestoreEnabled
        return

    ScheduleRestore()
}

#HotIf


; ==========================================
; SCHEDULE RESTORATION
; ==========================================

ScheduleRestore() {
    global RestoreToken, RESTORE_DELAY_MS

    RestoreToken += 1
    token := RestoreToken

    SetTimer(() => RestoreFirstPress(token), -RESTORE_DELAY_MS)
}


; ==========================================
; FIRST NUMPAD MINUS PRESS
; ==========================================

RestoreFirstPress(token) {
    global RESTORE_KEY_INTERVAL_MS

    if !CanRestore(token)
        return

    SendEvent "{NumpadSub}"

    ; Schedule second press independently.
    SetTimer(() => RestoreSecondPress(token),
        -RESTORE_KEY_INTERVAL_MS)
}


; ==========================================
; SECOND NUMPAD MINUS PRESS
; ==========================================

RestoreSecondPress(token) {
    if !CanRestore(token)
        return

    SendEvent "{NumpadSub}"
}


; ==========================================
; VALIDATION
; ==========================================

CanRestore(token) {
    global RestoreEnabled, RestoreToken

    if (token != RestoreToken)
        return false

    if !RestoreEnabled
        return false

    if !IsArmaActive()
        return false

    ; Never restore while RMB is physically held.
    if GetKeyState("RButton", "P")
        return false

    return true
}


; ==========================================
; HELPER FUNCTIONS
; ==========================================

IsArmaActive() {
    return WinActive("ahk_exe arma3_x64.exe")
        || WinActive("ahk_exe arma3.exe")
}

ShowStatus(message) {
    ToolTip(message)
    SetTimer(ClearToolTip, 0)
    SetTimer(ClearToolTip, -1200)
}

ClearToolTip() {
    ToolTip()
}

