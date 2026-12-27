; letters.asm: a line of giant letters scrolling through the bottom border.
; SELVEDGE codekit, https://mikeynma.github.io/selvedge/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/demo128/opening/opening.asm, ending/ending.asm
;
; Why: there are no pixels in the border. All you can do is change its colour. But OUT (C),r
; takes 12 T, and in 12 T the beam draws 24 pixels: so a run of them, with a colour waiting
; in every register, draws a line of blocks.
;
; How: each of the letters' five rows is one long run of OUTs, the whole text. Where you jump
; into it is where the text stands, and a RET written into it 16 blocks on is where the line
; ends. That moves the text by a block, 24 pixels. For 8 pixels, start 4 T later. SP walks a
; list, so each RET goes straight on to the next line. A line comes to 228 T.
;
; The letters are 3 blocks by 5, 72 pixels wide: about four of them show at a time.
;
; Needs delay.asm, im2.asm, beam.asm and lock.asm, INCLUDEd before this. Without lock the
; letters shake by up to 6 pixels. A frame:
;
;       halt
;       di
;       call beam_sync
;       ld a, 1                 ; 7 T
;       call bt_scroll          ; exactly BT_SCROLL_T T
;       call lock               ; DEFINE LOCK_LINE 188, just above the letters,
;       call bt_show            ; and LOCK_USED BT_SCROLL_T + 7
;       ei                      ; 2,700 T from here to the next HALT
;
; The letters are drawn near the end of the frame, so there's little time after them. The 54,000
; T between bt_scroll and lock are yours, if you always use exactly as many as LOCK_USED says.
;
; DEFINE before the INCLUDE, to change them:
;   BT_TOP     the border's line where the letters start, 0 under the paper (default 4)
;   BT_HEIGHT  lines for each of their five rows (default 8; 40 lines in all)
;   BT_CHARS   the longest text (default 48). Ten times (33 + 4 for each) bytes
;   BT_AT      the T-state in the frame at which CALL bt_show starts (default LOCK_T)

    IFNDEF BT_TOP
    DEFINE BT_TOP 4
    ENDIF
    IFNDEF BT_HEIGHT
    DEFINE BT_HEIGHT 8
    ENDIF
    IFNDEF BT_CHARS
    DEFINE BT_CHARS 48
    ENDIF
    IFNDEF BT_AT
    DEFINE BT_AT LOCK_T
    ENDIF
BT_ROW      EQU (16 + 4 * (BT_CHARS) + 17) * 2    ; bytes in a row's run
BT_START    EQU BEAM_PIXEL + (192 + (BT_TOP)) * BEAM_LINE - 32    ; the first block: 64 pixels left of the paper
BT_WAIT     EQU BT_START - (BT_AT) - 17 - 20 - 20 - 20 - 16 - 13 - 7 - 4 - 10 - 10 - 10 - 9
BT_SCROLL_T EQU 1149 + 255 * (BT_HEIGHT)                        ; what bt_scroll takes, CALL and RET counted
    ASSERT BT_WAIT >= 45
    ASSERT (BT_TOP) + 5 * (BT_HEIGHT) <= 48

; HL = the text, ended by 0: capitals, digits, space and . , ! ? - ' (anything else is a
; space). Makes its runs. Clobbers AF, BC, DE, HL, IX.
bt_init:
    ld (.text + 1), hl
    ld ix, bt_inks
    ld de, bt_runs
    ld c, 0                     ; the row
.row:
    push de
    ld b, 16
    call .blanks
.text:
    ld hl, 0
.char:
    ld a, (hl)
    inc hl
    or a
    jr z, .ended
    push hl
    push bc
    call .glyph                 ; HL = its five rows
    ld b, 0
    add hl, bc
    ld a, (hl)                  ; three blocks in the top bits, and the gap
    ld b, 4
.block:
    add a, a
    ld l, $41                   ; OUT (C),B: the paper's colour
    jr nc, .put
    ld l, (ix)                  ; OUT (C),r: the row's
.put:
    ex de, hl
    ld (hl), $ED
    inc hl
    ld (hl), e
    inc hl
    ex de, hl
    djnz .block
    pop bc
    pop hl
    jr .char
.ended:
    ld b, 17
    call .blanks
    pop hl                      ; the next row's place
    ld de, BT_ROW
    add hl, de
    ex de, hl
    inc ix
    inc c
    ld a, c
    cp 5
    jr nz, .row
    ld hl, (.text + 1)          ; how many blocks until it comes round: 16 + 4 a character
    ld de, 32
.count:
    ld a, (hl)
    inc hl
    or a
    jr z, .counted
    ld a, e
    add a, 8
    ld e, a
    jr nc, .count
    inc d
    jr .count
.counted:
    ld (bt_len), de
    ld hl, bt_list              ; the list: a line's run (put in by bt_place), and 26 T
    ld b, 5 * (BT_HEIGHT)
.list:
    inc hl
    inc hl
    ld (hl), bt_pad & $FF
    inc hl
    ld (hl), bt_pad >> 8
    inc hl
    djnz .list
    ld (hl), bt_done & $FF
    inc hl
    ld (hl), bt_done >> 8
    ld hl, 0
    ld (bt_pos), hl
    xor a
    ld (bt_sub), a
    ld hl, bt_runs              ; no RETs to take out yet: these bytes are $ED already
    ld (bt_stop), hl
    jp bt_place
.blanks:
    ld a, $ED
    ld (de), a
    inc de
    ld a, $41
    ld (de), a
    inc de
    djnz .blanks
    ret
.glyph:                         ; A = a character
    ld hl, bt_chars
    push bc
    ld b, bt_font - bt_chars
.look:
    cp (hl)
    jr z, .found
    inc hl
    djnz .look
    ld hl, bt_chars             ; not there: the space
.found:
    ld bc, -bt_chars
    add hl, bc                  ; 5 times that
    ld b, h
    ld c, l
    add hl, hl
    add hl, hl
    add hl, bc
    ld bc, bt_font
    add hl, bc
    pop bc
    ret

; A = 1: the text 8 pixels to the left, and round again at its end. A = 0: it stays. Takes
; BT_SCROLL_T T whichever it is. Clobbers AF, BC, DE, HL.
bt_scroll:
    ld e, a
    ld a, (bt_sub)
    sub e
    ld e, a                     ; under 0? Then it's 2, and a whole block on
    rlca
    sbc a, a
    ld d, a                     ; $FF or 0
    and 3
    add a, e
    ld (bt_sub), a
    ld a, d
    and 2                       ; a block is 2 bytes
    ld e, a
    ld d, 0
    ld hl, (bt_pos)
    add hl, de
    ex de, hl
    ld hl, (bt_len)
    or a
    sbc hl, de                  ; at the end? Then it's 0
    ld a, h
    or l
    sub 1
    sbc a, a
    cpl
    ld l, a                     ; 0 or $FF
    and e
    ld e, a
    ld a, l
    and d
    ld d, a
    ld (bt_pos), de
    ; fall through

; Put the text where bt_pos (bytes into the run) and bt_sub (0-2: 8 pixels right each) say.
; Always takes the same time. Clobbers AF, BC, DE, HL.
bt_place:
    ld a, $ED                   ; the last RETs out
    ld hl, (bt_stop)
    call .stops
    ld hl, bt_runs
    ld de, (bt_pos)
    add hl, de
    push hl
    ld de, 32
    add hl, de
    ld (bt_stop), hl            ; and the new ones in
    ld a, $C9
    call .stops
    ld a, bt_slide_end & $FF    ; the 8-pixel steps
    ld hl, bt_sub
    sub (hl)
    ld (bt_go + 1), a
    pop de                      ; DE = row 0's way in
    ld hl, bt_list
    ld c, 5
.row:
    ld b, BT_HEIGHT
.line:
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    inc hl
    inc hl
    djnz .line
    ex de, hl
    push bc
    ld bc, BT_ROW
    add hl, bc
    pop bc
    ex de, hl
    dec c
    jr nz, .row
    ret
.stops:                         ; A into five rows from HL
    ld de, BT_ROW
    ld b, 5
.stop:
    ld (hl), a
    add hl, de
    djnz .stop
    ret

; The letters. CALL it BT_AT T into the frame exactly, interrupts off. What comes after it
; isn't timed. Leaves the border bt_colours' first. Clobbers AF, BC, DE, HL.
bt_show:
    ld (bt_end + 1), sp
    WAIT_T BT_WAIT
    ld bc, (bt_colours - 1)     ; B the paper; C is put right below
    ld de, (bt_colours + 1)
    ld hl, (bt_colours + 3)
    ld a, (bt_colours + 5)
    ld c, $FE
    nop
    ld sp, bt_list
bt_go:
    jp bt_slide_end
bt_pad:                         ; 26 T with the RET: the rest of a line
    DS 4, 0
    ret
    ALIGN 4                     ; (so that the slide never crosses a page)
bt_slide:
    DS 2, 0
bt_slide_end:
    ret
bt_done:
    out (c), b
bt_end:
    ld sp, 0
    ret

; The colours, 0-7: behind the letters, then their five rows from the top (in the order D, E,
; H, L, A). Change them any time before bt_show. The byte before must stay there.
            DB 0                ; C, for a moment
bt_colours: DB 1                ; B
            DB 6, 2             ; E, D: LD DE takes the low one first
            DB 5, 4             ; L, H
            DB 7                ; A
bt_inks:    DB $51, $59, $61, $69, $79  ; OUT (C),D  E  H  L  A

bt_chars:   DB " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,!?-'"
bt_font:    ; five rows a character, three blocks in the top bits of each
    DB $00,$00,$00,$00,$00, $40,$A0,$E0,$A0,$A0, $C0,$A0,$C0,$A0,$C0, $E0,$80,$80,$80,$E0   ;  ABC
    DB $C0,$A0,$A0,$A0,$C0, $E0,$80,$C0,$80,$E0, $E0,$80,$C0,$80,$80, $E0,$80,$A0,$A0,$E0   ; DEFG
    DB $A0,$A0,$E0,$A0,$A0, $E0,$40,$40,$40,$E0, $20,$20,$20,$A0,$E0, $A0,$A0,$C0,$A0,$A0   ; HIJK
    DB $80,$80,$80,$80,$E0, $A0,$E0,$E0,$A0,$A0, $C0,$A0,$A0,$A0,$A0, $E0,$A0,$A0,$A0,$E0   ; LMNO
    DB $E0,$A0,$E0,$80,$80, $E0,$A0,$A0,$E0,$20, $C0,$A0,$C0,$A0,$A0, $E0,$80,$E0,$20,$E0   ; PQRS
    DB $E0,$40,$40,$40,$40, $A0,$A0,$A0,$A0,$E0, $A0,$A0,$A0,$A0,$40, $A0,$A0,$E0,$E0,$A0   ; TUVW
    DB $A0,$A0,$40,$A0,$A0, $A0,$A0,$E0,$40,$40, $E0,$20,$40,$80,$E0                        ; XYZ
    DB $E0,$A0,$A0,$A0,$E0, $C0,$40,$40,$40,$E0, $E0,$20,$E0,$80,$E0, $E0,$20,$60,$20,$E0   ; 0123
    DB $A0,$A0,$E0,$20,$20, $E0,$80,$E0,$20,$E0, $E0,$80,$E0,$A0,$E0, $E0,$20,$20,$40,$40   ; 4567
    DB $E0,$A0,$E0,$A0,$E0, $E0,$A0,$E0,$20,$E0                                             ; 89
    DB $00,$00,$00,$00,$40, $00,$00,$00,$40,$80, $40,$40,$40,$00,$40, $E0,$20,$60,$00,$40   ; .,!?
    DB $00,$00,$E0,$00,$00, $40,$40,$00,$00,$00                                             ; -'

bt_pos:     DW 0
bt_len:     DW 0
bt_stop:    DW 0
bt_sub:     DB 0
bt_list:    DS 5 * (BT_HEIGHT) * 4 + 2
bt_runs:    DS 5 * BT_ROW
