; Top-down engine (PRG bank 8).
; Runs in place of the side-view modes $0A/$0B. Each side-view "page" of an area is one
; top-down room (16x12 metatiles). Leaving through the west edge of room 0 or the east edge
; of the last room hands control back to the original area-exit logic (mode $10), so the
; game's own area links and overworld returns keep working.
.include "z2.inc"
.export TD_Play

.include "td.inc"

.segment "BANK8"
; ---------------------------------------------------------------- init (first frame of mode $0B)
TD_Init:
    lda #$00
    sta $2001
    lda #1
    sta RenderOff
    lda #$B0                ; NMI on, 8x16 sprites, BG at $1000
    sta PpuCtrl
    lda #0
    sta NtSelect
    sta ScrollX
    sta ScrollY
    sta td_atk
    sta td_anim
    sta td_hop
    sta td_scroll
    sta td_sync
    sta td_sx
    sta td_nt
    sta td_bufn
    lda #1
    sta td_cmask
    jsr SetSprite0

    lda #0
    sta td_house
    sta td_dooropen
    lda DoorDepth
    beq :+
    lda #1
:   sta td_interior
    beq :+
    lda AreaIndex           ; one-room houses
    cmp #FIRST_CELLAR
    bcs :+
    lda #1
    sta td_house
:
    jsr SaveHud
    jsr FindArea
    ldx td_pal              ; the area's tileset: CHR pair
    lda PalChr,x
    cpx #PAL_PALACE         ; palaces 3, 4 and 6 and the Great Palace have their own
    bne :+                  ; sprite banks
    ldy RegionIndex
    cpy #3
    bcc :+
    lda PalaceChr-3,y
:   jsr SetChrBank
    jsr SpellPalette
    jsr CaptureItems
    lda AreaLastPage
    clc
    adc #1
    sta td_nrooms
    lda td_pal              ; palace areas are always four pages wide
    cmp #PAL_PALACE
    bne :+
    lda #4
    sta td_nrooms
:
    lda td_interior         ; a wise man's house: front room, then the room whose east
    beq :+                  ; side leads down to his cellar (page 1's exit)
    lda AreaIndex
    cmp #FIRST_HALL
    bcc :+
    lda #2
    sta td_nrooms
:
    ; start room = entry page chosen by the original mode $0A
    lda EntryPage
    cmp td_nrooms
    bcc :+
    lda td_nrooms
    sbc #1
:   sta td_room
    sta LinkPage
    jsr LoadRoom            ; (PlaceLink looks for stairs in td_map)
    jsr PlaceLink
    jsr DrawRoom
    lda #0
    sta RenderOff
    lda #1
    sta td_inited
    jmp DrawAll

; Where Link appears when an area starts.
PlaceLink:
    lda td_house
    beq @outside
    lda #112                ; in a house: at the doorway, facing in
    sta td_px
    lda #160
    sta td_py
    lda #1
    sta td_dir
    rts
@outside:
    lda td_interior
    bne @edge
    lda td_ret_ok           ; back out of a house: in front of its door
    beq @edge
    lda #0
    sta td_ret_ok
    lda ReturnPage
    cmp #4
    bcc @edge
    lda AreaIndex
    cmp td_ret_area
    bne @edge
    lda td_ret_room
    cmp td_nrooms
    bcs @edge
    sta td_room
    sta LinkPage
    lda td_ret_px
    sta td_px
    lda td_ret_py
    sta td_py
    lda #0
    sta td_dir
    rts
@edge:
    jsr StairsArrive        ; came up / down the stairs of a palace
    bcc :+
    rts
:   ; page 0: arrived from the west, otherwise from the east
    lda #88
    sta td_py
    lda td_room
    bne @east
    lda #8
    sta td_px
    lda #3
    sta td_dir
    jmp EdgeRow
@east:
    lda #ROOM_W_PX - 8
    sta td_px
    lda #2
    sta td_dir
    jmp EdgeRow

; ---------------------------------------------------------------- per frame (mode $0B)
HOP_TIME    = 22
HOP_EXTRA   = 16            ; extra frames a hop may stretch to find dry land

TD_Play:
    jsr TD_Frame
    jmp FlushQueue

TD_Frame:
    lda td_inited
    bne :+
    jmp TD_Init
:   jsr Split
    jsr SetSprite0
    lda td_scroll
    beq :+
    jmp ScrollStep
:   jsr SyncStep
    jsr HudFrame
    lda td_dooropen
    beq :+
    dec td_dooropen
:
    lda #0
    sta td_moving
    ; The NMI runs the original dialogue box, level-up menu and Start's spell menu while
    ; $0729 is set; side-view play sets it every frame.
    inc NmiTick
    lda MenuOpen            ; spell menu: play stops, sprites stay hidden
    beq :+
    lda #1
    sta td_dialog
    rts
:   lda DialogState
    beq @nodlg
    lda #1
    sta td_dialog
    jmp DrawAll
@nodlg:
    lda td_dialog
    beq :+
    lda #0                  ; box closed: repaint what it covered
    sta td_dialog
    sta td_sync
    sta $2001
    jsr DrawRoom
:   jsr NpcUpdate
    jsr LinkHurtStep        ; knockback, invincibility, game over
    bcc :+
    rts
:   jsr LavaCheck
    lda td_kb
    beq :+
    jmp DrawAll
:   lda td_hop
    beq @nohop
    jmp HopStep
@nohop:
    lda td_atk
    beq @noatk
    jsr SwordBlocks
    dec td_atk
    jmp DrawAll
@noatk:
    lda JoyPressed
    and #BTN_B
    beq @nob
    lda td_sync             ; (the box needs both nametables up to date)
    bne :+
    jsr NpcTryTalk
    bcc :+
    jmp DrawAll
:   lda #ATK_TIME
    sta td_atk
    jmp DrawAll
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
    jsr PalaceStep          ; stairs, locked doors
    lda td_moving
    beq :+
    inc td_anim
:   jmp DrawAll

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

KbMove:                     ; one step of knockback: no doors, never off the room
    ldx td_dir
    lda td_px
    cpx #2
    bne :+
    cmp #4
    bcc @r
:   cpx #3
    bne :+
    cmp #ROOM_W_PX - 4
    bcs @r
:   lda td_py
    cpx #1
    bne :+
    cmp #4
    bcc @r
    jmp MoveUpPlain
:   cpx #0
    bne MoveDir
    cmp #ROOM_H_PX - 4
    bcs @r
    jmp MoveDown
@r: rts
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
    jmp DrawAll

HopStep:
    jsr MoveDir
    lda td_scroll           ; hopped into the next room
    beq :+
    rts
:   lda FrameCount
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
    jmp DrawAll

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
    jsr CheckDoor
    bcc MoveUpPlain
    rts
MoveUpPlain:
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
    bcc @step
    lda td_interior
    beq @r
    lda td_house            ; a house's front door is on page 0 of multi-room ones
    beq @out
    lda td_room
@out:
    jmp ExitArea
@step:
    iny
    lda td_px
    jsr HitboxAt
    bcs @r
    inc td_py
    inc td_moving
@r: rts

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
    lda MtSolid,x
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
    lda td_scroll           ; (second step of a frame that started a scroll)
    beq :+
    rts
:   lda td_house
    bne @out
    lda td_room
    bne :+
@out:
    lda td_room
    jmp ExitArea
:   dec td_room
    lda #1
    jmp StartScroll

GoEast:
    lda td_scroll
    beq :+
    rts
:   lda td_house
    bne @out
    ldx td_room
    inx
    cpx td_nrooms
    bcc :+
@out:
    lda td_room
    jmp ExitArea
:   stx td_room
    lda #0
    jmp StartScroll

; A = page to leave from. The original mode $10 looks up where that page leads.
ExitArea:
    sta LinkPage
    lda #$F8
    sta OamBuf
    lda #MODE_AREA_EXIT
    sta GameMode
    rts

; ---------------------------------------------------------------- doors
; This room's entry in the region's door table, or 0 (also 0 outside town areas).
DoorDest:
    lda RegionIndex
    cmp #1
    bne @none
    lda AreaIndex
    cmp #FIRST_HOUSE
    bcs @none
    asl a
    asl a
    adc td_room
    tay
    lda #<DoorTable
    sta ptr
    lda #>DoorTable
    sta ptr+1
    jmp ReadRegion
@none:
    lda #0
    rts

; Up held: if Link stands in a doorway that leads somewhere, go in the way the original does
; (count the house level, then mode $16 looks the destination up in the door table).
CheckDoor:
    lda GameMode            ; already going in (second step this frame)
    cmp #MODE_SIDEVIEW
    bne @no
    lda td_hop
    bne @no
    lda td_px
    clc
    adc #8
    pha
    lda td_py
    clc
    adc #8
    tay
    pla
    jsr TileAt
    cmp #META_DOOR
    bne @no
    jsr DoorDest
    beq @no
    lda td_locked
    beq :+
    lda td_dooropen
    beq @no
:   lda #0
    sta td_dooropen
    lda td_room
    sta td_ret_room
    lda td_px
    sta td_ret_px
    lda td_py
    clc
    adc #4
    sta td_ret_py
    lda AreaIndex
    sta td_ret_area
    lda #1
    sta td_ret_ok
    inc DoorDepth
    lda td_room
    sta LinkPage
    lda #$F8
    sta OamBuf
    lda #MODE_DOOR
    sta GameMode
    sec
    rts
@no:
    clc
    rts

; C=1 if the original side-view page td_room has a door tile. The area loader keeps every
; page's tiles in WRAM (16 columns x 13 rows each); the region bank lists the door tile ids.
DOOR_TILES  = $851A         ; 3 ids, compared by the original at $E0C5
PageHasDoor:
    lda #<DOOR_TILES
    sta ptr
    lda #>DOOR_TILES
    sta ptr+1
    ldy #0
    jsr ReadRegion
    sta tmp1
    iny
    jsr ReadRegion
    sta tmp2
    iny
    jsr ReadRegion
    sta tmp3
    ldx td_room
    cpx #4
    bcs @no
    lda PageBufLo,x
    sta ptr
    lda PageBufHi,x
    sta ptr+1
    ldy #$CF
@l: lda (ptr),y
    cmp tmp1
    beq @yes
    cmp tmp2
    beq @yes
    cmp tmp3
    beq @yes
    dey
    cpy #$FF
    bne @l
@no:
    clc
    rts
@yes:
    sec
    rts
PageBufLo:  .byte $00, $D0, $A0, $70
PageBufHi:  .byte $60, $60, $61, $62

; A = x, Y = y (playfield pixels) -> A = metatile id there
TileAt:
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
    lda RegionIndex
    beq @field
    cmp #2
    bcs @palace
    lda AreaIndex
    cmp #FIRST_HOUSE
    bcc @town
    ldx #0
    cmp #FIRST_CELLAR
    bcc @house
    ldx #2
    cmp #FIRST_HALL
    bcc @house
    ldx #4
@house:
    lda #PAL_TOWN
    sta td_pal
    txa
    lsr a
    tay
    lda GenHouseLens,y
    sta td_listlen
    lda GenHouseLists,x
    pha
    lda GenHouseLists+1,x
    tax
    pla
    jmp @set
@town:                      ; a town without its own design yet
    lda #PAL_TOWN
    sta td_pal
    lda #LIST_GEN_TOWN_LEN
    sta td_listlen
    lda #<list_gen_town
    ldx #>list_gen_town
    bne @set
@field:                     ; a battle: dressed like the overworld terrain it started on
    lda #PAL_FIELD
    sta td_pal
    lda Terrain
    sec
    sbc #4
    cmp #FIELD_KINDS
    bcc :+
    lda #1                  ; (grass)
:   tay
    lda FieldLens,y
    sta td_listlen
    tya
    asl a
    tay
    lda FieldLists,y
    ldx FieldLists+1,y
    jmp @set
@palace:
    lda #PAL_PALACE
    sta td_pal
    lda #LIST_GEN_PALACE_LEN
    sta td_listlen
    lda #<list_gen_palace
    ldx #>list_gen_palace
@set:
    sta td_list
    stx td_list+1
    rts

Terrain     = $0563         ; overworld terrain under Link when the battle started
PAL_TOWN    = 0
PAL_PALACE  = 1
PAL_FIELD   = 2
; by terrain - 4: desert, grass, forest, swamp, graveyard, road, lava, mountain, water
FIELD_KINDS = 9
FieldLists: .word list_field_desert, list_field_grass, list_field_forest, list_field_swamp
            .word list_field_grave, list_field_road, list_field_lava, list_field_mountain
            .word list_field_water
FieldLens:  .byte LIST_FIELD_DESERT_LEN, LIST_FIELD_GRASS_LEN, LIST_FIELD_FOREST_LEN
            .byte LIST_FIELD_SWAMP_LEN, LIST_FIELD_GRAVE_LEN, LIST_FIELD_ROAD_LEN
            .byte LIST_FIELD_LAVA_LEN, LIST_FIELD_MOUNTAIN_LEN, LIST_FIELD_WATER_LEN
GenHouseLists:  .word list_gen_house, list_gen_cellar, list_gen_hall
GenHouseLens:   .byte LIST_GEN_HOUSE_LEN, LIST_GEN_CELLAR_LEN, LIST_GEN_HALL_LEN

; Rooms live in PRG bank 9, run-length coded (tools/maps.py). This decoder is copied to work
; RAM and run there, since it maps bank 9 over this bank. Relative branches only, so it runs
; anywhere. ptr = coded room.
ROOM_DECODE = $7880         ; never touched by the original (its overworld map ends at $773A)
MAP_BANK    = 9
TD_BANK     = 8
RoomDecode:
    lda #MAP_BANK
    bit ptr+1               ; $C000+: a room in the second map bank
    bvc :+
    lda ptr+1
    eor #$40
    sta ptr+1
    lda #MAP_BANK + 1
:   jsr SwitchBank
    ldx #0
    ldy #0
@rl:
    lda (ptr),y
    iny
    cmp #$FF
    bne @one
    lda (ptr),y
    iny
    sta tmp0
    lda (ptr),y
    iny
:   sta td_map,x
    inx
    dec tmp0
    bne :-
    beq @next
@one:
    sta td_map,x
    inx
@next:
    cpx #PF_ROWS * 16
    bcc @rl
    lda #TD_BANK
    jmp SwitchBank
RoomDecodeEnd:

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
    ldx #RoomDecodeEnd - RoomDecode - 1   ; the decoder runs from work RAM: it maps bank 9
:   lda RoomDecode,x
    sta ROOM_DECODE,x
    dex
    bpl :-
    jsr ROOM_DECODE
    lda #0
    sta td_locked
    sta td_dooropen
    jsr DoorDest            ; (a door that leads nowhere stays shut: CheckDoor)
    beq @spawn
    jsr PageHasDoor
    bcs @spawn
    inc td_locked           ; shut: opens when its owner goes in ahead of Link
@spawn:
    jsr PalaceRoom
    jmp NpcSpawnRoom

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
    jsr SaveHud             ; the HUD as the original last drew it
    lda #$30                ; +1 increment (side-view leaves +32 set), NMI still masked
    sta $2000
    lda $2002
    ; palettes
    lda #$3F
    sta $2006
    lda #$00
    sta $2006
    jsr PalOffset
    ldy #32
:   lda Palettes,x
    sta $2007
    inx
    dey
    bne :-
    jsr TownMood            ; a town in its own colours: its background palettes
    jsr ComputeAttr
    lda #$20                ; the room goes into both nametables: the original dialogue
    jsr DrawNT              ; box draws into $2400 and shows that nametable while open
    lda #$24
    jmp DrawNT

DrawNT:
    sta td_ntbase
    ; HUD rows 0-5
    lda td_ntbase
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
    lda #16
    sta tmp2
@mcol:
    ldy td_map,x
    lda tmp1
    bne @bot
    lda MtTL,y
    sta $2007
    lda MtTR,y
    jmp @put
@bot:
    lda MtBL,y
    sta $2007
    lda MtBR,y
@put:
    sta $2007
    inx
    dec tmp2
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
    lda td_ntbase
    ora #$03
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

ComputeAttr:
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
    lda MtPal,x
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
    rts

; ---------------------------------------------------------------- sprites
; metasprite ids (tiles 4*id .. 4*id+3)
T_SIDE0  = 0                ; Link's 8x16 tiles (see tools/gfx.py)
T_BACK   = 4
T_FRONT  = 6
T_ATKD   = 8
T_ATKU   = 10
T_ATKS   = 12
MS_SWORDH = 9
TILE_SWORDV = 40

HopArc:     .byte 1,3,5,6,7,8,9,10,10,11,11,11,11,10,10,9,8,7,6,5,3,1
WalkTile:   .byte T_FRONT, T_BACK
SideAttr:   .byte 0, $40
AtkTile:    .byte T_ATKD, T_ATKU, T_ATKS, T_ATKS
AtkAttr:    .byte 0, 0, 0, $40

; Sprite 0 sits invisibly (behind the background) on the HUD, exactly as in the original:
; the dialogue code waits for its hit to split the screen.
SetSprite0:
    lda #$0E
    sta OamBuf
    lda #$C5
    sta OamBuf+1
    lda #$21
    sta OamBuf+2
    lda #$6A
    sta OamBuf+3
    rts

DrawAll:
    lda #4
    sta OamNext
    jsr DrawLink
    lda td_scroll
    bne :+
    jmp NpcDraw
:   rts

DrawLink:
    lda Invincible          ; blink while invincible after a hit
    beq :+
    lda FrameCount
    and #2
    beq :+
    rts
:   lda td_py
    clc
    adc #PF_Y - 1
    ldx td_hop
    beq :+
    cpx #HOP_TIME + 1
    bcs :+
    sec
    sbc HopArc-1,x
:   sta tmp0                ; OAM y
    ; One 8x16 sprite, the overworld Link's: walking down/up flips the same frame, walking
    ; sideways alternates two frames (drawn facing left).
    ldx td_dir
    lda td_atk
    beq @walk
    lda AtkTile,x
    ldy AtkAttr,x
    jmp @put
@walk:
    lda td_anim
    lsr a
    lsr a
    lsr a
    and #1
    cpx #2
    bcs @side
    tay                     ; up/down: flip every 8 frames
    beq :+
    ldy #$40
:   lda WalkTile,x
    jmp @put
@side:
    asl a
    adc #T_SIDE0
    ldy SideAttr-2,x
@put:
    sta tmp1
    tya
    tax
    lda td_px
    clc
    adc #4
    tay
    lda tmp1
    jsr PutSprite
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
    adc #3                  ; blade under the hand (pose column 2)
    tay
    lda #TILE_SWORDV
    ldx #$01
    jmp PutSprite
@up:
    lda tmp0
    sec
    sbc #10
    sta tmp0
    lda td_px
    clc
    adc #7                  ; blade above the raised hand (pose column 6)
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


; ---------------------------------------------------------------- tables
; Towns keep their sprite colours; their background palettes follow the original town's mood
; (tools/tilesets.py TOWN_MOOD). Houses and cellars (areas TOWN_AREAS and up) keep the default.
TownMood:
    lda td_pal
    bne @r
    lda RegionIndex
    cmp #1
    bne @r
    ldx AreaIndex
    cpx #TOWN_AREAS
    bcs @r
    lda TownPal,x
    beq @r
    asl a                   ; mood 1.. -> 16 bytes each
    asl a
    asl a
    asl a
    tax
    lda #$3F
    sta $2006
    lda #$00
    sta $2006
    ldy #16
:   lda TownMoods - 16,x
    sta $2007
    inx
    dey
    bne :-
@r: rts

; The spell-cast flash (bank 0 $9235) ends by writing sprite palette 0 from the side-view
; area's tables: the sky colour ($0751, which lands in the universal background) and Link's
; colours. Point them at the top-down ones.
SpellPalette:
    lda #$0F
    sta $0751
    jsr PalOffset
    lda Palettes+17,x
    sta $69D2
    lda Palettes+18,x
    sta $69D8
    lda Palettes+19,x
    sta $69DE
    rts

; -> X = the area's palette set * 32 (the Great Palace has its own colours)
PalOffset:
    lda td_pal
    cmp #PAL_PALACE
    bne :+
    ldx RegionIndex
    cpx #5
    bne :+
    lda #PAL_GREAT
:   asl a
    asl a
    asl a
    asl a
    asl a
    tax
    rts

.include "gen_tiles.inc"     ; metatile tables, palette sets (tools/tilesets.py)
.include "gen_maps.inc"
