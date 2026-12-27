; lock.asm: in step with the beam to the exact T-state, whatever came before.
; SELVEDGE codekit, https://mikeynma.github.io/selvedge/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/demo128/src/part2_sync.asm beam_sync
;
; Why: HALT wakes up 0 to 3 T late, depending on what your program was doing before it. For
; stripes in the border that hardly shows. For anything that has to happen between two
; columns of the picture it does.
;
; How: while the ULA draws the paper it holds up anything that reads the screen, and lets go
; at the same point of its 8 T cycle. So five reads, on two lines of the paper:
;
;   1. two of them, 20 T apart, put us in step with the cycle, though it may be one of two
;      cycles, 8 T apart;
;   2. a third arrives just inside the paper's right edge, or just past it. Inside, it's
;      held 6 T; past it, it isn't. Now the two are 2 T apart;
;   3. two more on the next line, and both come out at one T-state.
;
; It forgives 6 T early to 9 T late: HALT's wobble, and what beam_find can be out by.
;
; Needs delay.asm, im2.asm and beam.asm. DEFINE before the INCLUDE, to change them:
;   LOCK_LINE  the first of the two paper lines it uses, 0 to 190 (default 0)
;   LOCK_USED  the T your own code takes between beam_sync's return and CALL lock (0)

    IFNDEF LOCK_LINE
    DEFINE LOCK_LINE 0
    ENDIF
    IFNDEF LOCK_USED
    DEFINE LOCK_USED 0
    ENDIF
    ASSERT LOCK_LINE >= 0 && LOCK_LINE <= 190

LOCK_READ   EQU BEAM_PIXEL - 3 + (LOCK_LINE) * BEAM_LINE + 46     ; when the first read is to arrive
LOCK_WAIT   EQU LOCK_READ - BEAM_T0 - (LOCK_USED) - 17 - 10 - 4
LOCK_T      EQU BEAM_PIXEL - 3 + ((LOCK_LINE) + 1) * BEAM_LINE + 83   ; when the instruction after CALL lock starts
    ASSERT LOCK_WAIT >= 45

; Call it after beam_sync (and LOCK_USED T of your own), interrupts off. The instruction after
; the CALL starts LOCK_T T into the frame, exactly. Clobbers AF, BC, HL.
lock:
    WAIT_T LOCK_WAIT
    ld hl, $4000
    ld a, (hl)                  ; 1.
    DELAY 13
    ld a, (hl)
    DELAY 43
    ld a, (hl)                  ; 2.
    DELAY 137
    ld a, (hl)                  ; 3.
    DELAY 13
    ld a, (hl)
    ret
