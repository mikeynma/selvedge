; turbo.asm: a tape loader, 2.67 times the ROM's speed, that runs your code as it loads.
; SELVEDGE codekit, https://mikeynma.github.io/selvedge/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/demo128/load/loader.asm, games/loader-lab/src/turbo.asm
;
; Why: loading takes minutes, and there's time to spare in it. A bit on tape is two pulses,
; long for a 1 and short for a 0. The loader counts how long the pair takes, so it only has to
; be back in time for the second edge. After seven of a byte's eight bits it calls you.
;
; How: `edge` counts trips of 45 T in B until the tape's level changes. B starts from a
; different number at each place, to make up for how long the code there was away. Your slice
; must therefore take EXACTLY the same time, TB_SLICE_T, whatever it does. No short cuts:
; what mustn't happen, do anyway, somewhere it does no harm. And pad it with DELAY.
;
; The tape comes from tools/mktape.py, which writes a .tzx. Each block is a pilot tone, two
; sync pulses and the bytes: a flag ($FF), the data, and all of them XORed together.
;
; DEFINE before the INCLUDE:
;   TB_SLICE_T   what a call to tb_slice takes: from its first instruction to its RET, both
;                counted. 227 at the most. (Writing to the screen may add 6 T a byte while the
;                ULA draws. Leave that out: there's room for a few.)
; You write:
;   tb_slice     the slice. It may use AF, B, DE and IX, and nothing else: not C, HL, IY, the
;                other registers or interrupts. IX is only yours, so it can say which part of
;                your work comes next: `tb_slice: jp (ix)`.
;   tb_blocks    the blocks, in the tape's order, ended by DW 0:
;                    DW length, address
;                    DB $10 + the bank for $C000 (sent to port $7FFD)
;
; This must run from memory the ULA doesn't hold up ($8000-$BFFF), and so must the slice.

    ASSERT TB_SLICE_T >= 10 && TB_SLICE_T <= 227

    IFNDEF TB_STRIPES
    DEFINE TB_STRIPES 1         ; the border's stripes: black and this
    ENDIF

TB_THRESH   EQU 128             ; a count over this is a 1
; B starts at (4955 + g) / 45 when the code since the last edge took g T: a 0 (640 T) then
; comes out as far below TB_THRESH as a 1 (1,280) does above it.
TB_PILMIN   EQU 37              ; a pilot pulse (1,200 T) counts between these
TB_PILMAX   EQU 55
TB_SYNMAX   EQU 36              ; and a sync pulse (400 T) under this
TB_PILOTS   EQU 64              ; pilot pulses that must follow one another
TB_P1       EQU 20              ; B's start for one pulse

; Load every block of tb_blocks. Interrupts are off when it returns, and:
;   carry set      it's all in
;   carry clear    it isn't. A = 0: BREAK was pressed (CAPS SHIFT and SPACE); 1: a bad block,
;                  or the tape stopped
; Clobbers everything, the other set and IY too (BASIC needs IY = $5C3A and HL' = $2758 back).
tb_load:
    di
    ld (tb_sp), sp
    ld iy, tb_blocks
tb_next:
    ld a, (iy + 0)
    or (iy + 1)
    scf
    ret z                       ; no more: carry set
    ld a, (iy + 4)
    ld bc, $7FFD
    out (c), a
tb_retry:
    ld sp, (tb_sp)
    exx
    ld l, (iy + 2)
    ld h, (iy + 3)
    ld e, (iy + 0)
    ld d, (iy + 1)
    exx
    ld a, $47                   ; the pilot's stripes: every colour's other
    ld (tb_mask + 1), a
    in a, ($FE)
    and $40
    ld c, a
tb_pilot:
    ld a, $7F                   ; BREAK?
    in a, ($FE)
    ld e, a
    ld a, $FE
    in a, ($FE)
    or e
    rra
    jp nc, tb_break
    ld h, TB_PILOTS
.pulse:
    ld b, TB_P1
    call tb_edge
    ld a, b
    cp TB_PILMIN
    jr c, tb_pilot
    cp TB_PILMAX
    jr nc, tb_pilot
    dec h
    jr nz, .pulse
.sync:
    ld b, TB_P1
    call tb_edge
    ld a, b
    cp TB_SYNMAX
    jr c, .synced
    cp TB_PILMAX
    jr c, .sync
    jr tb_pilot
.synced:
    ld b, TB_P1                 ; the second sync pulse
    call tb_edge
    ld a, $40 | TB_STRIPES
    ld (tb_mask + 1), a
    ld a, c
    and $40
    ld c, a
    ld b, (4955 + 73) / 45              ; 73: from here back to the edge, and into tb_byte
    call tb_byte
    ld a, l
    cp $FF                      ; the flag
    jp nz, tb_bad
    ld h, a                     ; H = the checksum
    ld b, (4955 + 72) / 45

tb_data:
    DUP 7                       ; seven bits with a slice after each
    call tb_edge
    call tb_edge
    ld a, TB_THRESH
    cp b
    rl l
    call tb_slice
    ld b, (4955 + 43 + (TB_SLICE_T)) / 45
    EDUP
    call tb_edge                ; the eighth has this instead
    call tb_edge
    ld a, TB_THRESH
    cp b
    rl l
    ld a, $7F                   ; BREAK?
    in a, ($FE)
    ld e, a
    ld a, $FE
    in a, ($FE)
    or e
    rra
    jr nc, tb_break
    ld a, l
    xor h
    ld h, a
    ld a, l
    exx
    ld (hl), a
    inc hl
    dec de
    ld a, d
    or e
    exx
    ld b, (4955 + 142) / 45
    jp nz, tb_data
    ld b, (4955 + 173) / 45
    call tb_byte
    ld a, h
    xor l
    jr nz, tb_bad
    ld de, 5
    add iy, de
    jp tb_next

tb_bad:
    ld a, 1
    jr tb_stop
tb_break:
    xor a
tb_stop:
    ld sp, (tb_sp)
    or a                        ; carry clear
    ret

; Wait for the tape's level to change: 45 T a trip, counted in B.
tb_edge:
    inc b
    jr z, tb_quiet
    in a, ($FE)
    xor c
    and $40
    jr z, tb_edge
    ld a, c
tb_mask:
    xor $40
    ld c, a
    and 7
    out ($FE), a
    ret
; None for 11,000 T. Before a block's flag that's only a gap; after it, the tape has stopped.
tb_quiet:
    pop de                      ; who was waiting?
    ld hl, tb_byte - 1
    or a
    sbc hl, de
    jr nc, .who
    pop de                      ; tb_byte: then who called that?
.who:
    ld hl, tb_data - 1
    or a
    sbc hl, de
    jp nc, tb_retry
    jr tb_bad

tb_byte:                        ; a byte with no slices, into L
    ld l, 1
.bit:
    call tb_edge
    call tb_edge
    ld a, TB_THRESH
    cp b
    rl l
    ld b, (4955 + 38) / 45
    jr nc, .bit
    ret

tb_sp:      DW 0
