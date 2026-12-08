; Top-down engine (PRG bank 8).
; Runs in place of the side-view modes $0A/$0B. Each side-view "page" of an area is one
; top-down room (16x12 metatiles). Leaving through the west edge of room 0 or the east edge
; of the last room hands control back to the original area-exit logic (mode $10), so the
; game's own area links and overworld returns keep working.
.include "z2.inc"
.export TD_Play

TD_CHR      = 26        ; CHR 4 KB bank pair 26/27 (8 KB mode value)
PF_Y        = 48        ; playfield top on screen, pixels
PF_ROWS     = 12
ROOM_W_PX   = 240       ; max Link x inside a room
ROOM_H_PX   = 176       ; max Link y
ATK_TIME    = 14

; ---- variables (work RAM never written by the original game in testing)
td_px       = $7A00
td_py       = $7A01
td_dir      = $7A02     ; 0 down, 1 up, 2 left, 3 right
td_anim     = $7A03
td_atk      = $7A04
td_room     = $7A05
td_nrooms   = $7A06
td_pal      = $7A07
td_list     = $7A08     ; 2 bytes: pointer to this area's room-pointer list
td_listlen  = $7A0A
td_moving   = $7A0B
td_inited   = $7A0C     ; 0 until TD_Init has run for the current area (cleared by the mode $09 hook)
td_hop      = $7A0D     ; hop frames left
td_hop_ext  = $7A0E
td_hop_sx   = $7A0F
td_hop_sy   = $7A11
td_hop_sr   = $7A12
td_cmask    = $7A13     ; MetaSolid bits that block: 1 on foot, 2 mid-hop
td_attr     = $7A40     ; 64-byte attribute buffer
td_map      = $7B00     ; 192 bytes: current room metatiles
td_hud      = $7BC0     ; 64 bytes: HUD rows 2-3 as the original drew them

; zero-page scratch (free while a mode handler runs)
ptr         = $00       ; 2 bytes
tmp0        = $02
tmp1        = $03
tmp2        = $04
tmp3        = $05
tmp4        = $06

.segment "BANK8"
; ---------------------------------------------------------------- init (first frame of mode $0B)
TD_Init:
    lda #$00
    sta $2001
    lda #1
    sta RenderOff
    lda #TD_CHR
    jsr SetChrBank
    lda #$B0                ; NMI on, 8x16 sprites, BG at $1000
    sta PpuCtrl
    lda #0
    sta NtSelect
    sta ScrollX
    sta ScrollY
    sta td_atk
    sta td_anim
    sta td_hop
    lda #1
    sta td_cmask
    lda #$F8
    sta OamBuf              ; sprite 0 (side-view split marker) hidden

    jsr SaveHud
    jsr FindArea
    lda AreaLastPage
    clc
    adc #1
    sta td_nrooms
    ; start room = entry page chosen by the original mode $0A
    lda EntryPage
    cmp td_nrooms
    bcc :+
    lda td_nrooms
    sbc #1
:   sta td_room
    sta LinkPage
    ; page 0: arrived from the west, otherwise from the east
    lda #88
    sta td_py
    lda td_room
    bne @east
    lda #8
    sta td_px
    lda #3
    sta td_dir
    bne @placed
@east:
    lda #ROOM_W_PX - 8
    sta td_px
    lda #2
    sta td_dir
@placed:
    jsr LoadRoom
    jsr DrawRoom
    lda #0
    sta RenderOff
    lda #1
    sta td_inited
    jmp DrawLink

; ---------------------------------------------------------------- per frame (mode $0B)
HOP_TIME    = 22
HOP_EXTRA   = 16            ; extra frames a hop may stretch to find dry land

TD_Play:
    lda td_inited
    bne :+
    jmp TD_Init
:   lda #$F8
    sta OamBuf
    lda #0
    sta td_moving
    lda td_hop
    beq @nohop
    jmp HopStep
@nohop:
    lda td_atk
    beq @noatk
    dec td_atk
    jmp DrawLink
@noatk:
    lda JoyPressed
    and #BTN_B
    beq @nob
    lda #ATK_TIME
    sta td_atk
    jmp DrawLink
@nob:
    lda JoyPressed
    and #BTN_A
    beq @move
    jmp HopStart
@move:
    jsr ReadDir
    bcc @done
    jsr MoveDir
    lda FrameCount          ; 1.5 px/frame: an extra step every other frame
    lsr a
    bcc @done
    jsr MoveDir
@done:
    lda td_moving
    beq :+
    inc td_anim
:   jmp DrawLink

; held d-pad -> td_dir, C=1 if any direction held (vertical wins)
ReadDir:
    lda JoyHeld
    ldx #1
    and #BTN_UP
    bne @set
    lda JoyHeld
    ldx #0
    and #BTN_DOWN
    bne @set
    lda JoyHeld
    ldx #2
    and #BTN_LEFT
    bne @set
    lda JoyHeld
    ldx #3
    and #BTN_RIGHT
    bne @set
    clc
    rts
@set:
    stx td_dir
    sec
    rts

MoveDir:
    lda td_dir
    beq @d
    cmp #1
    beq @u
    cmp #2
    beq @l
    jmp MoveRight
@d: jmp MoveDown
@u: jmp MoveUp
@l: jmp MoveLeft

; ---------------------------------------------------------------- hop (A button)
; Zelda II's jump, reworked for top-down: a committed hop in the facing direction that
; clears low obstacles (water, later pits). Tiles with MetaSolid bit1 clear are hoppable.
HopStart:
    lda td_px
    sta td_hop_sx
    lda td_py
    sta td_hop_sy
    lda td_room
    sta td_hop_sr
    lda #HOP_TIME
    sta td_hop
    lda #HOP_EXTRA
    sta td_hop_ext
    lda #2
    sta td_cmask
    jmp DrawLink

HopStep:
    jsr MoveDir
    lda FrameCount
    lsr a
    bcc :+
    jsr MoveDir
:   lda td_moving
    bne :+
    lda #1                  ; blocked mid-air: stop hopping forward
    sta td_hop
:   dec td_hop
    bne @draw
    ; landing: need ground that is walkable on foot
    lda #1
    sta td_cmask
    lda td_px
    ldy td_py
    jsr HitboxAt
    bcc @landed
    dec td_hop_ext
    beq @fail
    lda #2
    sta td_cmask
    lda #1
    sta td_hop
    bne @draw
@fail:
    lda td_room             ; could not land: back to the take-off point
    cmp td_hop_sr
    bne @landed             ; (room changed; just stay)
    lda td_hop_sx
    sta td_px
    lda td_hop_sy
    sta td_py
@landed:
    lda #0
    sta td_hop
@draw:
    jmp DrawLink

; ---------------------------------------------------------------- movement
; Hitbox: x+2..x+13, y+8..y+15 (lower half, so Link can stand "in front of" tall tiles).
hx = $07
hy = $08

MoveLeft:
    jsr AlignY
    lda td_px
    bne :+
    jmp GoWest
:   sec
    sbc #1
    ldy td_py
    jsr HitboxAt
    bcs :+
    dec td_px
    inc td_moving
:   rts

MoveRight:
    jsr AlignY
    lda td_px
    cmp #ROOM_W_PX
    bcc :+
    jmp GoEast
:   adc #1
    ldy td_py
    jsr HitboxAt
    bcs :+
    inc td_px
    inc td_moving
:   rts

MoveUp:
    jsr AlignX
    ldy td_py
    beq :+
    dey
    lda td_px
    jsr HitboxAt
    bcs :+
    dec td_py
    inc td_moving
:   rts

MoveDown:
    jsr AlignX
    ldy td_py
    cpy #ROOM_H_PX
    bcs :+
    iny
    lda td_px
    jsr HitboxAt
    bcs :+
    inc td_py
    inc td_moving
:   rts

; Would Link's hitbox at (A, Y) overlap a solid metatile?  C=1 yes.
HitboxAt:
    sta hx
    sty hy
    clc
    adc #2
    pha
    tya
    adc #8
    tay
    pla
    jsr IsSolid             ; top-left
    bcs @r
    lda hy
    clc
    adc #15
    tay
    lda hx
    adc #2
    jsr IsSolid             ; bottom-left
    bcs @r
    lda hy
    clc
    adc #8
    tay
    lda hx
    adc #13
    jsr IsSolid             ; top-right
    bcs @r
    lda hy
    clc
    adc #15
    tay
    lda hx
    adc #13
    jmp IsSolid             ; bottom-right
@r: rts

; A = x, Y = y (playfield pixels). C=1 if the metatile there is solid.
IsSolid:
    cpy #PF_ROWS * 16
    bcs @yes
    lsr a
    lsr a
    lsr a
    lsr a
    sta tmp0
    tya
    and #$F0
    ora tmp0
    tax
    lda td_map,x
    tax
    lda MetaSolid,x
    and td_cmask
    cmp #1                  ; C=1 if any selected bit set
    rts
@yes:
    sec
    rts

; Nudge toward the 8-pixel grid on the other axis (makes gaps and doorways easy to enter).
AlignY:
    lda td_py
    and #7
    beq @ok
    ldy td_py
    cmp #4
    bcs :+
    dey
    bcc @try
:   iny
@try:
    sty tmp2
    lda td_px
    jsr HitboxAt
    bcs @ok
    lda tmp2
    sta td_py
@ok:
    rts

AlignX:
    lda td_px
    and #7
    beq @ok
    ldx td_px
    cmp #4
    bcs :+
    dex
    bcc @try
:   inx
@try:
    stx tmp2
    txa
    ldy td_py
    jsr HitboxAt
    bcs @ok
    lda tmp2
    sta td_px
@ok:
    rts

; ---------------------------------------------------------------- room changes / exits
GoWest:
    lda td_room
    bne :+
    lda #0
    jmp ExitArea
:   dec td_room
    lda #ROOM_W_PX
    sta td_px
    jmp ChangeRoom

GoEast:
    ldx td_room
    inx
    cpx td_nrooms
    bcc :+
    lda td_room
    jmp ExitArea
:   stx td_room
    lda #0
    sta td_px
ChangeRoom:
    lda #0
    sta $2001
    jsr LoadRoom
    jmp DrawRoom

; A = page to leave from. The original mode $10 looks up where that page leads.
ExitArea:
    sta LinkPage
    lda #$F8
    sta OamBuf
    lda #MODE_AREA_EXIT
    sta GameMode
    rts

; ---------------------------------------------------------------- area / room data
FindArea:
    lda #<AreaTable
    sta ptr
    lda #>AreaTable
    sta ptr+1
@loop:
    ldy #0
    lda (ptr),y
    cmp #$FF
    beq @generic
    cmp RegionIndex
    bne @next
    iny
    lda (ptr),y
    cmp AreaIndex
    bne @next
    iny
    lda (ptr),y
    sta td_pal
    iny
    lda (ptr),y
    sta td_listlen
    lda ptr
    clc
    adc #4
    sta td_list
    lda ptr+1
    adc #0
    sta td_list+1
    rts
@next:
    ldy #3
    lda (ptr),y
    asl a
    clc
    adc #4
    adc ptr
    sta ptr
    bcc @loop
    inc ptr+1
    bne @loop
@generic:
    lda #1
    sta td_listlen
    lda RegionIndex
    cmp #2
    bcs @palace
    lda #0
    sta td_pal
    lda #<GenFieldList
    ldx #>GenFieldList
    bne @set
@palace:
    lda #1
    sta td_pal
    lda #<GenPalaceList
    ldx #>GenPalaceList
@set:
    sta td_list
    stx td_list+1
    rts

GenFieldList:   .word room_gen_field
GenPalaceList:  .word room_gen_palace

; copy room (td_room, clamped to the list length) into td_map
LoadRoom:
    lda td_room
    cmp td_listlen
    bcc :+
    lda td_listlen
    sec
    sbc #1
:   asl a
    tay
    lda td_list
    sta ptr
    lda td_list+1
    sta ptr+1
    lda (ptr),y
    tax
    iny
    lda (ptr),y
    sta ptr+1
    stx ptr
    ldy #0
:   lda (ptr),y
    sta td_map,y
    iny
    cpy #PF_ROWS * 16
    bne :-
    rts

; ---------------------------------------------------------------- HUD
; Keep the status rows the original area loader drew (nametable rows 2-3).
SaveHud:
    lda #$30                ; +1 increment, NMI still masked (we are inside the NMI)
    sta $2000
    lda $2002
    lda #$20
    sta $2006
    lda #$40
    sta $2006
    lda $2007               ; dummy read
    ldx #0
:   lda $2007
    sta td_hud,x
    inx
    cpx #64
    bne :-
    rts

; ---------------------------------------------------------------- drawing (rendering must be off)
DrawRoom:
    lda #$30                ; +1 increment (side-view leaves +32 set), NMI still masked
    sta $2000
    lda $2002
    ; palettes
    lda #$3F
    sta $2006
    lda #$00
    sta $2006
    lda td_pal
    asl a
    asl a
    asl a
    asl a
    asl a
    tax
    ldy #32
:   lda Palettes,x
    sta $2007
    inx
    dey
    bne :-
    ; nametable 0: HUD rows 0-5
    lda #$20
    sta $2006
    lda #$00
    sta $2006
    lda #$F4
    ldx #64
:   sta $2007
    dex
    bne :-
    ldx #0
:   lda td_hud,x
    sta $2007
    inx
    cpx #64
    bne :-
    lda #$F4
    ldx #64
:   sta $2007
    dex
    bne :-
    ; playfield: 12 metatile rows x 2 tile rows
    lda #0
    sta tmp0                ; metatile row start index (0,16,32..)
@mrow:
    lda #0
    sta tmp1                ; 0 = top tile row, 2 = bottom
@trow:
    ldx tmp0
    ldy #16
@mcol:
    lda td_map,x
    asl a
    asl a
    ora tmp1
    sta $2007
    clc
    adc #1
    sta $2007
    inx
    dey
    bne @mcol
    lda tmp1
    eor #2
    sta tmp1
    bne @trow
    lda tmp0
    clc
    adc #16
    sta tmp0
    cmp #PF_ROWS * 16
    bne @mrow
    ; attributes
    ldx #63
    lda #0
:   sta td_attr,x
    dex
    bpl :-
    ldx #0                  ; map index
@attr:
    txa
    lsr a
    lsr a
    lsr a
    lsr a
    clc
    adc #3                  ; screen metatile row (HUD = rows 0-2)
    sta tmp0
    txa
    and #$0F
    sta tmp1                ; column
    ; byte index = (row>>1)*8 + (col>>1)
    lda tmp0
    lsr a
    asl a
    asl a
    asl a
    sta tmp2
    lda tmp1
    lsr a
    ora tmp2
    sta tmp2
    ; shift = ((row&1)*2 + (col&1)) * 2
    lda tmp0
    and #1
    asl a
    sta tmp3
    lda tmp1
    and #1
    ora tmp3
    asl a
    tay
    lda td_map,x
    stx tmp4
    tax
    lda MetaPal,x
:   dey
    bmi :+
    asl a
    jmp :-
:   ldx tmp2
    ora td_attr,x
    sta td_attr,x
    ldx tmp4
    inx
    cpx #PF_ROWS * 16
    bne @attr
    lda #$23
    sta $2006
    lda #$C0
    sta $2006
    ldx #0
:   lda td_attr,x
    sta $2007
    inx
    cpx #64
    bne :-
    rts

; ---------------------------------------------------------------- sprites
; metasprite ids (tiles 4*id .. 4*id+3)
MS_DOWN0 = 0
MS_UP0   = 2
MS_SIDE0 = 4
MS_ATKD  = 6
MS_ATKU  = 7
MS_ATKS  = 8
MS_SWORDH = 9
TILE_SWORDV = 40

HopArc:     .byte 1,3,5,6,7,8,9,10,10,11,11,11,11,10,10,9,8,7,6,5,3,1
WalkFrame:  .byte MS_DOWN0, MS_UP0, MS_SIDE0, MS_SIDE0
AtkFrame:   .byte MS_ATKD, MS_ATKU, MS_ATKS, MS_ATKS

DrawLink:
    lda #4
    sta OamNext
    lda td_py
    clc
    adc #PF_Y - 1
    ldx td_hop
    beq :+
    cpx #HOP_TIME + 1
    bcs :+
    sec
    sbc HopArc-1,x
:   sta tmp0                ; OAM y
    ldx td_dir
    lda td_atk
    beq :+
    lda AtkFrame,x
    jmp @have
:   lda td_anim
    lsr a
    lsr a
    lsr a
    and #1
    clc
    adc WalkFrame,x
@have:
    asl a
    asl a
    sta tmp1                ; tile base
    lda td_dir
    cmp #2
    beq @flip
    lda tmp1
    ldx #0
    ldy td_px
    jsr PutSprite
    lda tmp1
    clc
    adc #2
    ldx #0
    pha
    lda td_px
    clc
    adc #8
    tay
    pla
    jsr PutSpriteAt8
    jmp DrawSword
@flip:
    lda tmp1
    clc
    adc #2
    ldx #$40
    ldy td_px
    jsr PutSprite
    lda td_px
    clc
    adc #8
    tay
    lda tmp1
    ldx #$40
    jsr PutSpriteAt8
    ; fall through
DrawSword:
    lda td_atk
    beq @none
    cmp #ATK_TIME - 2
    bcs @none               ; first frames: wind-up, no blade yet
    lda td_dir
    beq @down
    cmp #1
    beq @up
    cmp #2
    beq @left
    ; right
    lda td_px
    clc
    adc #12
    tay
    lda #MS_SWORDH * 4
    ldx #$01
    jsr PutSpriteAt16
    lda td_px
    clc
    adc #20
    tay
    lda #MS_SWORDH * 4 + 2
    ldx #$01
    jmp PutSpriteAt16
@left:
    lda td_px
    sec
    sbc #12
    tay
    lda #MS_SWORDH * 4 + 2
    ldx #$41
    jsr PutSpriteAt16
    lda td_px
    sec
    sbc #4
    tay
    lda #MS_SWORDH * 4
    ldx #$41
    jmp PutSpriteAt16
@down:
    lda tmp0
    clc
    adc #11
    sta tmp0
    lda td_px
    clc
    adc #8
    tay
    lda #TILE_SWORDV
    ldx #$01
    jmp PutSprite
@up:
    lda tmp0
    sec
    sbc #13
    sta tmp0
    lda td_px
    clc
    adc #9
    tay
    lda #TILE_SWORDV
    ldx #$81
    jmp PutSprite
@none:
    rts

; A = tile, X = attributes, Y = x;  y position = tmp0
PutSprite:
PutSpriteAt8:
PutSpriteAt16:
    stx tmp3
    ldx OamNext
    sta OamBuf+1,x
    tya
    sta OamBuf+3,x
    lda tmp0
    sta OamBuf,x
    lda tmp3
    sta OamBuf+2,x
    txa
    clc
    adc #4
    sta OamNext
    rts

OamNext = $7A10

; ---------------------------------------------------------------- tables
; per metatile: void grass path tree wall roof house window door water fence bush flower stone floor
MetaPal:   .byte 0, 1, 2, 1, 2, 2, 2, 2, 2, 3, 2, 1, 1, 3, 2
; bit0: blocks walking, bit1: blocks a hop (water only blocks walking)
MetaSolid: .byte 3, 0, 0, 3, 3, 3, 3, 3, 0, 1, 3, 3, 0, 3, 0

Palettes:
    ; 0: town / field
    .byte $0F,$30,$12,$16, $0F,$1A,$0A,$07, $0F,$37,$27,$17, $0F,$21,$11,$30
    .byte $0F,$18,$36,$2A, $0F,$30,$10,$00, $0F,$16,$36,$12, $0F,$16,$27,$30
    ; 1: palace
    .byte $0F,$30,$12,$16, $0F,$1A,$0A,$07, $0F,$18,$08,$07, $0F,$30,$10,$00
    .byte $0F,$18,$36,$2A, $0F,$30,$10,$00, $0F,$16,$36,$12, $0F,$16,$27,$30

.include "gen_maps.inc"
