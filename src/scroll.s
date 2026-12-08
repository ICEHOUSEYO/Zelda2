; Smooth scrolling between rooms, Zelda style.
; Nametables 0 and 1 sit side by side. The visible room is in nametable td_nt; the other one
; holds a copy (the original dialogue box draws into $2400 and shows it while open). Moving to
; the next room streams that room into the hidden nametable one tile column per frame while
; the playfield scrolls 4 px per frame, with a sprite-0 split keeping the HUD still. When the
; scroll ends, the old nametable is refreshed with the new room in the background.
.include "z2.inc"
.include "td.inc"

SCROLL_SPEED = 4

.segment "BANK8"

; Called once per frame, first thing: wait for sprite 0 (bottom of the HUD), then point the
; playfield at the scrolled nametable. The original side-view code does the same at $D4B2.
Split:
    lda DialogState         ; the dialogue box does its own split
    cmp #2
    bcs @r
    lda RenderOff
    bne @r
    lda PpuMask
    and #$18
    beq @r
@w: bit $2002
    bvc @w
    lda PpuCtrl             ; the NMI rebuilds $FF from $0747 (0: HUD from nametable 0)
    and #$FC                ; at the start of each frame and rewrites PPUCTRL from it at the
    ora td_nt               ; end, so the playfield nametable has to go into $FF too
    sta PpuCtrl
    ldx td_sx
    ldy #$10                ; wait for horizontal blank, as the original does
:   dey
    bne :-
    sta $2000
    stx $2005
    sty $2005
@r: rts

; A = 0 east, 1 west. td_room is already the new room.
StartScroll:
    sta td_sdir
    lda #1
    sta td_scroll
    sta td_cmask
    lda #0
    sta td_hop
    sta td_atk
    sta td_scol
    sta td_sync
    lda #$F8                ; hide the old room's people
    ldx #4
:   sta OamBuf,x
    inx
    bne :-
    jsr LoadRoom
    jsr ComputeAttr
    lda td_nt               ; the new room goes into the hidden nametable
    eor #1
    jsr NtHi
    sta td_snt
    lda td_sdir
    beq ScrollStep
    lda td_nt               ; west: view the new nametable from its right edge
    eor #1
    sta td_nt
    lda #0
    sta td_sx
    ; fall through

; One frame of the scroll.
ScrollStep:
    lda td_sdir
    bne @west
    lda td_scol
    cmp #32
    bcs :+
    ldx #0
    jsr StreamColumn
    inc td_scol
:   lda td_px
    cmp #SCROLL_SPEED
    bcc :+
    sbc #SCROLL_SPEED
    sta td_px
:   lda td_sx
    clc
    adc #SCROLL_SPEED
    sta td_sx
    bne @draw
    lda td_nt               ; reached the new nametable
    eor #1
    sta td_nt
    jmp @end
@west:
    lda td_scol
    cmp #32
    bcs :+
    lda #31
    sec
    sbc td_scol
    ldx #3
    jsr StreamColumn
    inc td_scol
:   lda td_px
    cmp #ROOM_W_PX - SCROLL_SPEED + 1
    bcs :+
    adc #SCROLL_SPEED
    sta td_px
:   lda td_sx
    sec
    sbc #SCROLL_SPEED
    sta td_sx
    bne @draw
@end:
    lda #0
    sta td_scroll
    lda #32                 ; now copy the room into the other nametable
    sta td_sync
    lda td_nt
    eor #1
    jsr NtHi
    sta td_snt
@draw:
    inc td_anim
    jmp DrawAll

; Background copy into the hidden nametable after a scroll. Call once per frame.
SyncStep:
    lda td_sync
    beq @r
    lda #32
    sec
    sbc td_sync
    ldx #0
    jsr StreamColumn
    dec td_sync
@r: rts

; A = 0/1 -> nametable address high byte
NtHi:
    beq :+
    lda #$24
    rts
:   lda #$20
    rts

; Queue tile column A (0-31) of the playfield into nametable td_snt. The attribute column it
; belongs to is queued too when (A & 3) == X.
StreamColumn:
    sta tmp2
    stx tmp4
    ldx td_bufn
    lda td_snt
    sta td_buf,x
    lda tmp2
    clc
    adc #PF_Y / 8 * 32      ; first playfield tile row
    sta td_buf+1,x
    lda #$80 | (PF_ROWS * 2) ; +32 increment
    sta td_buf+2,x
    inx
    inx
    inx
    lda tmp2
    and #1
    sta tmp1                ; right half of the metatile
    lda tmp2
    lsr a
    tay                     ; td_map index: row * 16 + column
@row:
    sty tmp3
    lda td_map,y
    tay
    lda tmp1
    bne @right
    lda MtTL,y
    sta td_buf,x
    lda MtBL,y
    jmp @put
@right:
    lda MtTR,y
    sta td_buf,x
    lda MtBR,y
@put:
    sta td_buf+1,x
    ldy tmp3
    inx
    inx
    tya
    clc
    adc #16
    tay
    cpy #PF_ROWS * 16
    bcc @row
    ; attributes: rows 1-7 of the attribute table (row 0 is all HUD)
    lda tmp2
    and #3
    cmp tmp4
    bne @done
    lda tmp2
    lsr a
    lsr a
    clc
    adc #8
    tay                     ; td_attr index, row 1
@attr:
    lda td_snt
    ora #3
    sta td_buf,x
    tya
    ora #$C0
    sta td_buf+1,x
    lda #1
    sta td_buf+2,x
    lda td_attr,y
    sta td_buf+3,x
    inx
    inx
    inx
    inx
    tya
    clc
    adc #8
    tay
    cpy #64
    bcc @attr
@done:
    stx td_bufn
    rts

; End of every frame: chain our buffer onto the original PPU buffer at $0302. The NMI copies
; it at the start of the next frame.
FlushQueue:
    ldx td_bufn
    beq @r
    lda #$FF
    sta td_buf,x
    ldy $0301
    lda #$4C
    sta $0302,y
    lda #<td_buf
    sta $0303,y
    lda #>td_buf
    sta $0304,y
    lda #0
    sta td_bufn
@r: rts
