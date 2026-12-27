; im2.asm: interrupts in mode 2, so the ROM's routine never runs.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; HALT then waits for the next frame and nothing else happens. The interrupt comes 50 times a
; second as the frame starts; everything timed here counts T-states from it.
;
; Memory: a table of 257 bytes at IM2_PAGE * 256 (default $BE00-$BF00) and a JP at
; (IM2_PAGE + 1) * 257 ($BFBF-$BFC1). Keep code and the stack out of both. DEFINE IM2_PAGE
; before the INCLUDE to move them, but never to $3F-$7E, or $BF up with bank 1, 3, 5 or 7
; paged in: I must not point at memory the ULA holds up. There, every instruction that puts
; I and R on the bus is slowed as a screen access is, and timed code goes wrong.

    IFNDEF IM2_PAGE
    DEFINE IM2_PAGE $BE
    ENDIF
IM2_JP      EQU (IM2_PAGE + 1) * 257

; Mode 2 on, with im2_null as the handler, and interrupts on. Clobbers AF, BC, DE, HL.
im2_init:
    di
    ld hl, IM2_PAGE * 256
    ld de, IM2_PAGE * 256 + 1
    ld bc, 256
    ld (hl), IM2_PAGE + 1
    ldir
    ld a, $C3                   ; JP
    ld (IM2_JP), a
    ld a, IM2_PAGE
    ld i, a
    im 2
    ld de, im2_null
    ; fall through

; DE = the routine every interrupt runs from now on. It must keep every register and end
; EI, RET. Interrupts are on afterwards. Keeps everything else.
im2_set:
    di
    ld (IM2_JP + 1), de
    ei
    ret

; The handler that does nothing. beam_sync's timing is with this one.
im2_null:
    ei
    ret
