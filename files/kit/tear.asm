; tear.asm: one picture torn open on another, at any column, on every line.
; SELVEDGE codekit, https://mikeynma.github.io/selvedge/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/demo128/rift/rift.asm, rift/engine.js
;
; Why: a hole in a picture with another picture behind it means moving a lot of screen, 50
; times a second. There isn't time. So move none of it: a 128K has two screens, in banks 5
; and 7, and one OUT says which is shown. It works at once, even half way along a line.
;
; How: each line shows one screen, swaps to the other where the gap starts and swaps back
; where it ends. Two things make that possible on every line:
;
;   The port is $00FD, not $7FFD. The ULA holds up an OUT to $7FFD while it's drawing, and
;   then the swap can only land on every other column. A 128K decodes just A15 and A1 for
;   paging, so $00FD does the same job, and the ULA leaves that one alone.
;
;   The picture is a list of addresses, and SP walks it with RETs. Two a line:
;       the slide     NOPs, 4 T each: one column. Go in nearer its end and the gap comes sooner
;       the gap       OUT, some NOPs, OUT, RET: there's one of these for every width
;
; tr_make turns your shape into that list, in the top border, just before it's shown.
;
; For the 128K and grey +2 only. A +2A or +3 looks at A14 as well, so there $00FD pages
; nothing (and its paging port holds other things: don't "fix" it with $7FFD).
;
; Needs delay.asm, im2.asm, beam.asm and lock.asm, INCLUDEd before this, with
; LOCK_USED defined as TR_MAKE_T if you call tr_make where the example below does:
;
;       halt
;       di
;       call beam_sync
;       call tr_make            ; exactly TR_MAKE_T T
;       call lock               ; DEFINE LOCK_USED TR_MAKE_T
;       call tr_show
;       ei                      ; 12,700 T from here to the next HALT: yours
;
; The first two lines of the paper are lock's, so they show the one picture whole. (The demo
; tears those as well, by never letting go of the beam: a loop of exactly 70,908 T.)
;
; DEFINE before the INCLUDE, to change it:
;   TR_PAGE   41 pages of memory from TR_PAGE * 256 (default $92: $9200-$BAFF), in bank 2.
;             From byte 64 of each page after the fourth they are free for you to use.

    IFNDEF TR_PAGE
    DEFINE TR_PAGE $92
    ENDIF
TR_WMIN     EQU 3                       ; the narrowest and widest gaps, in columns
TR_WMAX     EQU 40
TR_TOP      EQU LOCK_LINE + 2           ; the first line that tears
TR_LINES    EQU 192 - TR_TOP            ; 190
TR_LIST     EQU TR_PAGE * 256           ; two words a line, and two to finish
TR_END      EQU (TR_PAGE + 3) * 256 + TR_PAGE + 49      ; the slide's RET
    ASSERT TR_PAGE >= $80 && TR_PAGE + TR_WMAX < $C0 && TR_PAGE + 49 < 256
    ASSERT LOCK_LINE == 0               ; tr_make's constants are for this
TR_FROM     EQU 40                      ; where the gap "before" the first line ended

TR_MAKE_T   EQU 17 + 20 + 16 + 6 + 10 + TR_LINES * 60 + 4 + 13 + 10 + 10        ; 11,506, CALL and RET counted
TR_SHOW_T   EQU BEAM_PIXEL + 191 * BEAM_LINE + 239 - LOCK_T      ; 43,479, the CALL and RET too

; Once, at the start: the gaps, the slide and the list. Clobbers AF, BC, DE, HL.
tr_init:
    ld hl, (TR_PAGE + TR_WMIN) * 256    ; the gaps: page TR_PAGE + w is w columns wide
    ld c, 0
.gap:
    ld (hl), $ED                        ; OUT (C),D
    inc l
    ld (hl), $51
    inc l
    ld a, c
    or a
    jr z, .shut
    ld b, a
.wide:
    ld (hl), 0
    inc l
    djnz .wide
.shut:
    ld (hl), $ED                        ; OUT (C),E
    inc l
    ld (hl), $59
    inc l
    ld (hl), $C9
    ld l, 0
    inc h
    inc c
    ld a, c
    cp TR_WMAX - TR_WMIN + 1
    jr nz, .gap
    ld hl, (TR_PAGE + 3) * 256 + 64     ; the slide
.slide:
    ld (hl), 0
    inc l
    ld a, l
    cp TR_END & $FF
    jr nz, .slide
    ld (hl), $C9
    ld hl, TR_LIST                      ; the list: the slides' high bytes, the gaps' low ones
    ld b, TR_LINES
.line:
    inc l
    ld (hl), TR_PAGE + 3
    inc l
    ld (hl), 0
    inc l
    ld (hl), TR_PAGE + 3
    inc hl
    djnz .line
    inc l
    ld (hl), TR_PAGE + 3
    inc l
    ld (hl), tr_done & $FF
    inc l
    ld (hl), tr_done >> 8
    ret

; The list from the shape. tr_shape is the address of two bytes a line, TR_LINES of them:
;   DB left, width      the gap's first column, 0 to 40, and how many columns, 3 to 40
; For a line with no gap: DB 35, 3 (it swaps where there's no picture). left + width can
; be 49 at the most. Nothing checks them: a wrong one crashes. The table must not be in
; contended memory. Takes TR_MAKE_T T whatever is in it. Clobbers AF, BC, HL.
tr_make:
    ld (.sp + 1), sp
    ld hl, (tr_shape)
    ld sp, hl
    ld hl, TR_PAGE * 256 + TR_PAGE + TR_FROM   ; L: TR_PAGE + where the last gap ended
.y = 0
    DUP TR_LINES
    pop bc                              ; C = left, B = width
    ld a, l
    sub c
    ld (TR_LIST + 4 * .y), a            ; the slide
    ld a, b
    add a, h
    ld (TR_LIST + 4 * .y + 3), a        ; the gap
    add a, c
    ld l, a
.y = .y + 1
    EDUP
    ld a, l                             ; and a last slide, to end at the same T every time
    ld (TR_LIST + 4 * TR_LINES), a
.sp:
    ld sp, 0
    ret

; The paper, torn. Straight after CALL lock, interrupts off; back TR_SHOW_T T later.
; Clobbers AF, BC, DE.
tr_show:
    ld (tr_done + 1), sp
    ld bc, $00FD
    ld de, (tr_ports)
    dec sp                              ; (6 T; SP is put back at the end)
    ld sp, TR_LIST
    ret                                 ; into the first slide
tr_done:
    ld sp, 0
    ret

tr_shape:   DW 0
; What to send the paging port: the picture round the gap, then the one in it. Bit 3 is the
; screen (0 is bank 5's, 8 is bank 7's), bits 0-2 the bank at $C000, bit 4 the BASIC ROM.
; Change the bank you use in both. After tr_show the first of them is what's paged in.
tr_ports:   DB $10, $18
