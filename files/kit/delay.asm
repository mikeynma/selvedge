; delay.asm: code that takes exactly so many T-states.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; Code that races the beam is padded with these. Both must run from memory the ULA doesn't
; hold up: on a 128K, banks 0, 2, 4 and 6 ($8000-$BFFF is bank 2).

; Exactly t T-states: 4, 7, 8, 9, 11 or more (not 10). Changes A, and F when t is 1 mod 4.
    MACRO DELAY tstates
    ASSERT (tstates) == 0 || (tstates) == 4 || (tstates) == 7 || (tstates) == 8 || (tstates) == 9 || (tstates) > 10
    IF (tstates) % 4 == 1
        ld a, i                 ; 9
        DUP ((tstates) - 9) / 4
        nop
        EDUP
    ENDIF
    IF (tstates) % 4 == 2
        ld a, 0                 ; 7 and 7
        ld a, 0
        DUP ((tstates) - 14) / 4
        nop
        EDUP
    ENDIF
    IF (tstates) % 4 == 3
        ld a, 0                 ; 7
        DUP ((tstates) - 7) / 4
        nop
        EDUP
    ENDIF
    IF (tstates) % 4 == 0
        DUP (tstates) / 4
        nop
        EDUP
    ENDIF
    ENDM

; Exactly t T-states, for long waits: 45 to 1,700,000, in 11 to 18 bytes. Changes AF, BC.
    MACRO WAIT_T tstates
    ASSERT (tstates) >= 45
    ld bc, 0 + ((tstates) - 19) / 26
.loop:
    dec bc
    ld a, b
    or c
    jr nz, .loop              ; 10 + 26 a turn - 5
    DELAY (tstates) - 5 - 26 * (((tstates) - 19) / 26)
    ENDM
