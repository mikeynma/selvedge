; beam.asm: find where this machine's beam is, and stay in step with it.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: src/sync.asm beamFind
;
; Why: code that changes colours down the screen is timed from the frame's interrupt. But
; emulators don't agree on how long after the interrupt the picture starts: one draws it 30
; T-states earlier than another, and every colour lands on the wrong line, or halfway along
; one. So ask the ULA, once, at the start.
;
; How: a port that nothing answers ($xxFF) reads whatever byte the ULA is fetching from the
; screen at that moment, $FF if it's fetching nothing: the "floating bus". beam_find fills
; the screen so that the byte says how far along its line the ULA was (column c's bitmap is
; $40 + c), then reads the port sixteen times, each a line and one T-state after the last.
; The ULA works in a cycle of 8 T, so sixteen reads meet every phase of it, and the first to
; catch a bitmap byte says where the beam is to the T-state. The difference from the standard
; 128K, s, is then written into beam_sync as real instructions that take s T longer.
;
; For the 128K and +2 (228 T a line). It finds beams from 47 T early to 60 late. Where there
; is no floating bus to read (the +2A and +3), s is 0 and beam_sync is a plain fixed wait.
;
; Needs delay.asm and im2.asm, with im2_null the handler whenever either is used.

BEAM_PIXEL  EQU 14364           ; T from the interrupt to the first pixel of the paper
BEAM_LINE   EQU 228             ; T a line
BEAM_FRAME  EQU 70908           ; T a frame
BEAM_T0     EQU 164             ; T from the interrupt to beam_sync's return (and 0-3 more: HALT wakes on a multiple of 4)
BEAM_P0     EQU 75              ; what beam_find reads on the standard machine (measured)
BM_READS    EQU 16
BM_WAIT     EQU (BEAM_PIXEL + 32 * BEAM_LINE - 212) / 26
BM_NOM      EQU 80              ; the filler for s = 0
BM_MAX      EQU 48              ; its bytes at the most

; In step with the beam. Use it as
;       halt
;       di
;       call beam_sync
; and the next instruction starts BEAM_T0 T into the standard machine's frame, whichever
; machine this is. Everything after it can count from there. Keeps BC, DE; clobbers AF, HL.
beam_sync:
bm_fill:
    DS BM_MAX, 0                ; beam_find writes the wait here
bm_end:
    ret

; Find the beam. Interrupts on, mode 2, im2_null. Uses the screen and leaves it black; draw
; yours afterwards. Out: beam_s = how many T later than standard this beam is (signed).
; Takes under three frames. Clobbers AF, BC, DE, HL.
beam_find:
    ld hl, $4000                ; column c's bitmap byte is $40 + c, on every line
    ld b, 32
.pattern:
    ld a, l
    and 31
    add a, $40
    ld (hl), a
    inc l
    djnz .pattern
    ld hl, $4000
    ld de, $4020
    ld bc, 6144 - 32
    ldir
    ld hl, $5800                ; under black on black
    ld de, $5801
    ld bc, 767
    ld (hl), 0
    ldir
    ei
    halt
    halt                        ; from the start of a frame
    di
    ld bc, BM_WAIT              ; to line 32 of the paper
.wait:
    dec bc
    ld a, b
    or c
    jr nz, .wait
    ld hl, bm_reads
    ld bc, BM_READS * 256 + $FF ; ports $10FF down to $01FF: nothing answers
.read:
    in a, (c)
    ld (hl), a
    inc hl
    DELAY BEAM_LINE + 1 - 38    ; 38 for the rest: a line and one T a turn
    djnz .read
    ei
    ld hl, bm_reads             ; the first that caught a bitmap byte
    ld e, 0
.look:
    ld a, (hl)
    sub $40
    cp 32
    jr c, .got
    inc hl
    inc e
    ld a, e
    cp BM_READS
    jr nz, .look
    xor a                       ; none did: no floating bus here
    jr .fill
.got:
    ld d, a                     ; column c is fetched (c / 2) x 8 + 3 T along, + 5 if c is odd
    and $FE
    add a, a
    add a, a
    add a, 3
    bit 0, d
    jr z, .even
    add a, 2
.even:
    sub e                       ; less the read's own number: the same for every read
    ld (beam_x), a
    ld b, a
    ld a, BEAM_P0
    sub b
    jp p, .late
    cp -60
    jr nc, .fill
    ld a, -60
    jr .fill
.late:
    cp 61
    jr c, .fill
    ld a, 60
.fill:                          ; write BM_NOM + s T of filler, then JP bm_end
    ld (beam_s), a
    add a, BM_NOM
    ld c, a
    ld hl, bm_fill
    and 3
    jr z, .nops                 ; 4k: NOPs alone
    dec a
    jr nz, .not1
    ld (hl), $ED                ; 4k + 1: LD A,I (9)
    inc hl
    ld (hl), $57
    inc hl
    ld a, c
    sub 9
    jr .some
.not1:
    dec a
    jr nz, .not2
    ld (hl), $23                ; 4k + 2: INC HL (6)
    inc hl
    ld a, c
    sub 6
    jr .some
.not2:
    ld (hl), $3E                ; 4k + 3: LD A,0 (7)
    inc hl
    ld (hl), 0
    inc hl
    ld a, c
    sub 7
.some:
    ld c, a
.nops:
    ld a, c
    rrca
    rrca
    and $3F
    jr z, .jump
    ld b, a
.nop:
    ld (hl), 0                  ; NOP (4)
    inc hl
    djnz .nop
.jump:
    ld (hl), $C3                ; JP bm_end
    inc hl
    ld (hl), bm_end & $FF
    inc hl
    ld (hl), bm_end >> 8
    ld hl, $4000                ; the screen, black and empty
    ld de, $4001
    ld bc, $1AFF
    ld (hl), 0
    ldir
    ret

bm_reads:   DS BM_READS
beam_x:     DB 0                ; what was read, for the curious
beam_s:     DB 0                ; s: T later than the standard machine, -60 to 60
