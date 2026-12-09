; Palaces in the top-down engine: stairs for the elevators, blocks the sword breaks, locked
; doors and keys, and the items the original places in its pages (keys, the palace's
; treasure). Item and door state is the original's own: four flags per area, one per page
; ($C2A6 tests, $C295 clears; they live in the save data at $06xx), so a key taken or a door
; opened stays that way, in the top-down game and the original alike.
.include "z2.inc"
.include "td.inc"

ObjActive   = $B6
ObjX        = $4E
ObjY        = $2A       ; side-view y of a spawned object
ObjType     = $A1
ObjPage     = $3C
ObjItem     = $AF       ; item objects (type 1): item id
Keys        = $0793
Inventory   = $0785     ; ,item 0-7: bit 0 = have it
SndReq      = $EF
SndReq3     = $EB
Links       = $6AFC     ; area * 4: left, down, up, right (area * 4 + entry page)
SHADOW_HP   = 64        ; Dark Link
ObjHP       = $C2
GP_SKIP_DOWN = $28 * 4 + 0
GP_SKIP_UP  = $1E * 4 + 3
PageFlag    = $C2A6     ; X = page -> A nonzero while its item / door is still there
PageClear   = $C295     ; X = page: taken / opened
PAL_PALACE_ = 1         ; td_pal of palace areas
MT_FLOOR    = 139       ; tools/tilesets.py PALACE: paving
MT_CRYSTAL  = 140       ; crystal statue
Crystals    = $0794     ; crystals Link carries
ObjListIdx  = $BC       ; object's index in the enemy list
SOLID_BREAK = 4
SOLID_DOOR  = 8
SOLID_DOWN  = $10
SOLID_UP    = $20
K_ITEM      = 8         ; enemy.s

.segment "BANK8"

; ---------------------------------------------------------------- area start
; TD_Init, before the first room spawns: the original's page decoder has put the area's
; items in the object slots (type 1, $AF = item, $3C = page). Keep them for their rooms.
CaptureItems:
    ldx #NITEMS * 4 - 1
    lda #$FF
:   sta td_items,x
    dex
    bpl :-
    lda td_pal
    cmp #PAL_PALACE_
    bne @r
    ldy #0
    ldx #5
@l: lda ObjActive,x
    beq @next
    lda ObjType,x
    cmp #1
    bne @next
    lda ObjPage,x
    sta td_items,y
    lda ObjX,x
    and #$F0
    sta td_items + 1,y
    lda ObjY,x              ; side-view rows sit two below the room's (palace_import.py)
    and #$F0
    sec
    sbc #32
    bcs :+
    lda #0
:   sta td_items + 2,y
    lda ObjItem,x
    and #$7F
    sta td_items + 3,y
    iny
    iny
    iny
    iny
    cpy #NITEMS * 4
    bcs @r
@next:
    dex
    bpl @l
@r: rts

; LoadRoom, before spawning: a door the original says is open is open here too.
PalaceRoom:
    lda #0
    sta td_opening
    lda td_pal
    cmp #PAL_PALACE_
    bne @r
    lda RegionIndex         ; the Great Palace: the stairs between areas $1E and $28 skip
    cmp #5                  ; area $21, which the original can't load here
    bne :+
    lda #GP_SKIP_DOWN
    sta Links + $1E * 4 + 1
    lda #GP_SKIP_UP
    sta Links + $28 * 4 + 2
:
    ldx td_room
    jsr PageFlag
    bne @r
    ldy #PF_ROWS * 16
@l: dey
    ldx td_map,y
    lda MtSolid,x
    and #SOLID_DOOR
    beq :+
    lda #MT_FLOOR
    sta td_map,y
:   cpy #0
    bne @l
@r: rts

; After the room's enemies are placed: its items go in free slots.
PlaceItems:
    lda td_pal
    cmp #PAL_PALACE_
    bne @r
    ldy #0
@l: lda td_items,y
    cmp td_room
    bne @next
    ldx #5                  ; a free slot
:   lda ObjActive,x
    beq @free
    dex
    bpl :-
    rts
@free:
    lda #1
    sta ObjActive,x
    sta ObjType,x
    lda td_items + 1,y
    sta ObjX,x
    lda td_items + 2,y
    sta td_npc_y,x
    lda td_items + 3,y
    sta td_en_st,x
    lda #K_ITEM
    sta td_en_kind,x
    lda #$FF                ; stays (not a drop)
    sta td_en_drop,x
    lda #0
    sta td_en_dead,x
    sta td_en_hit,x
@next:
    iny
    iny
    iny
    iny
    cpy #NITEMS * 4
    bcc @l
@r: rts

; X = slot of a placed item Link took: the original's flag, and out of our list.
ItemTaken:
    lda td_room
    ldy #0
:   cmp td_items,y
    beq @found
    iny
    iny
    iny
    iny
    cpy #NITEMS * 4
    bcc :-
    rts
@found:
    lda #$FF
    sta td_items,y
    ldx td_room
    jsr PageClear
    ldx td_npc_i
    rts

; ---------------------------------------------------------------- every frame
; After Link moved: stairs take him to the area below / above; walking into a locked door
; with a key opens it.
PalaceStep:
    lda td_pal
    cmp #PAL_PALACE_
    beq :+
    rts
:   lda td_opening
    beq :+
    jmp Opening
:   jsr CrystalStep
    bcc :+
    rts
:   lda td_px               ; stairs under his feet
    clc
    adc #8
    pha
    lda td_py
    clc
    adc #12
    tay
    pla
    jsr TileAt
    tax
    lda MtSolid,x
    and #SOLID_DOWN | SOLID_UP
    beq @door
    ldx #1                  ; the original's exit slots: 1 down, 2 up
    and #SOLID_DOWN
    bne :+
    inx
:   lda #1
    sta td_elev
    txa
    jmp ExitArea
@door:
    lda Keys
    bne :+
    rts
:   ldy td_dir              ; the tile just ahead
    lda td_px
    clc
    adc AheadX,y
    sta tmp2
    lda td_py
    clc
    adc AheadY,y
    cmp #PF_ROWS * 16
    bcs @r
    tay
    lda tmp2
    jsr TileAt
    tax
    lda MtSolid,x
    and #SOLID_DOOR
    beq @r
    dec Keys
    ldx td_room
    jsr PageClear
    lda #8
    sta SndReq
    lda #1                  ; the door slides away a tile a frame (Opening)
    sta td_opening
@r: rts
; One door tile a frame, from the top, turns to floor.
Opening:
    lda td_bufn
    cmp #96 - 16
    bcs @r
    ldy #0
@l: ldx td_map,y
    lda MtSolid,x
    and #SOLID_DOOR
    bne @one
    iny
    cpy #PF_ROWS * 16
    bne @l
    lda #0
    sta td_opening
@r: rts
@one:
    lda #MT_FLOOR
    jmp SetMeta

; a point just past Link's body in each direction (down, up, left, right)
AheadX: .byte 8, 8, <-2, 17
AheadY: .byte 17, 6, 12, 12

; The sword swing: a breakable block at the blade's tip crumbles.
SwordBlocks:
    lda td_pal
    cmp #PAL_PALACE_
    bne @r
    lda td_atk
    cmp #ATK_TIME - 3       ; once per swing
    bne @r
    ldy td_dir
    lda td_px
    clc
    adc TipX,y
    sta tmp2
    lda td_py
    clc
    adc TipY,y
    cmp #PF_ROWS * 16
    bcs @r
    tay
    lda tmp2
    jsr TileAt
    stx tmp4                ; (TileAt left the map index in X)
    tax
    lda MtSolid,x
    and #SOLID_BREAK
    beq @r
    lda #$10
    sta SndReq3
    ldy tmp4
    lda #MT_FLOOR
    jmp SetMeta
@r: rts
TipX:   .byte 8, 8, <-6, 22
TipY:   .byte 26, <-6, 9, 9

; A = metatile, Y = map index (row * 16 + column): change it and queue its four tiles.
SetMeta:
    sta td_map,y
    sty tmp3
    tax
    tya
    and #$0F
    asl a
    sta tmp0                ; tile column
    tya
    lsr a
    lsr a
    lsr a
    and #$1E
    clc
    adc #PF_Y / 8
    sta tmp1                ; tile row
    ldy td_bufn
    jsr @row
    lda MtTL,x
    sta td_buf + 3,y
    lda MtTR,x
    sta td_buf + 4,y
    iny
    iny
    iny
    iny
    iny
    inc tmp1
    jsr @row
    lda MtBL,x
    sta td_buf + 3,y
    lda MtBR,x
    sta td_buf + 4,y
    tya
    clc
    adc #5
    sta tmp0
    ; the attribute byte: (row>>1)*8 + (col>>1) of the screen's metatile grid, 2 bits at
    ; ((row&1)*2 + (col&1))*2
    lda tmp1                ; tile row of the bottom half: metatile row*2+1
    lsr a
    sta tmp1                ; screen metatile row
    lsr a
    asl a
    asl a
    asl a
    sta tmp2
    lda tmp3
    and #$0F
    sta tmp3                ; column
    lsr a
    ora tmp2
    sta tmp2                ; td_attr index
    lda tmp1
    and #1
    asl a
    ora #0
    sta tmp4
    lda tmp3
    and #1
    ora tmp4
    asl a
    sta tmp4                ; shift
    lda MtPal,x
    ldy tmp4
    beq :++
:   asl a
    dey
    bne :-
:   sta tmp1                ; new bits
    lda #$03
    ldy tmp4
    beq :++
:   asl a
    dey
    bne :-
:   eor #$FF
    ldx tmp2
    and td_attr,x
    ora tmp1
    sta td_attr,x
    ldy tmp0
    lda td_nt
    beq :+
    lda #$04
:   ora #$23
    sta td_buf,y
    txa
    ora #$C0
    sta td_buf + 1,y
    lda #1
    sta td_buf + 2,y
    lda td_attr,x
    sta td_buf + 3,y
    tya
    clc
    adc #4
    sta td_bufn
    rts
@row:                       ; Y = queue index: address of (tmp0, tmp1), 2 tiles, +1
    lda tmp1
    lsr a
    lsr a
    lsr a
    ora #$20
    pha
    lda td_nt
    beq :+
    pla
    ora #$04
    pha
:   pla
    sta td_buf,y
    lda tmp1
    asl a
    asl a
    asl a
    asl a
    asl a
    ora tmp0
    sta td_buf + 1,y
    lda #2
    sta td_buf + 2,y
    rts

; ---------------------------------------------------------------- the crystal statue
; The original's type $14 (bank 4 $9AEB): Link touches the statue holding a crystal ($0794): it
; goes in, the palace is marked done ($078C + world offset + 1 + $056C), life and magic refill and
; Link gets the XP for his next level. Its enemy-list entry becomes type $15 (placed) and page 3's
; flag is cleared. NpcSpawnRoom calls CrystalFind before the room's enemies are placed.
CrystalFind:
    lda RegionIndex         ; Dark Link: the original's set-up moves him into slot 0 and
    cmp #5                  ; clears the slot he spawned in, which here is the same one
    bne :++
    ldx #5
:   lda ObjType,x
    cmp #$23
    bne @nx
    lda ObjActive,x
    bne @nx
    lda #1
    sta ObjActive,x
    lda #SHADOW_HP
    sta ObjHP,x
@nx:
    dex
    bpl :-
:   lda #0
    sta td_crys
    lda td_pal
    cmp #PAL_PALACE_
    bne @r
    ldx #5
@l: lda ObjActive,x
    beq @next
    lda ObjType,x
    cmp #$14
    beq @found
    cmp #$15
    beq @found
@next:
    dex
    bpl @l
@r: rts
@found:
    sta td_crys
    lda ObjListIdx,x
    sta td_crys_i
    rts

CrystalStep:                ; from PalaceStep: C=1 if the statue took the crystal
    lda td_crys
    cmp #$14
    bne @no
    lda Crystals
    beq @no
    ldy td_dir              ; the tile just ahead
    lda td_px
    clc
    adc AheadX,y
    sta tmp2
    lda td_py
    clc
    adc AheadY,y
    cmp #PF_ROWS * 16
    bcs @no
    tay
    lda tmp2
    jsr TileAt
    cmp #MT_CRYSTAL
    beq :+
@no:
    clc
    rts
:   lda #$15
    sta td_crys
    lda WorldIndex          ; this palace's "done" flag
    beq :+
    adc #1                  ; (C=1 here: +2)
:   sec
    adc $056C
    tay
    sta $078C,y
    dec Crystals
    lda #$80
    sta SndReq3
    lda #8
    sta SndReq
    lda #$FF                ; refill
    sta $070C
    sta $070D
    lda $0771               ; the XP for the next level
    sec
    sbc $0776
    sta $0756
    lda $0770
    sbc $0775
    sta $0755
    ldy td_crys_i           ; the list entry: page 3, type $15
    iny
    lda #$D5
    sta ($D6),y
    ldx #3
    jsr PageClear
    sec
    rts

; a placed crystal sits on top of the statue
CrystalDraw:
    lda td_crys
    cmp #$15
    bne @r
    ldy #PF_ROWS * 16
@l: dey                     ; the statue's top tile
    lda td_map,y
    cmp #MT_CRYSTAL
    beq :+
    cpy #0
    bne @l
@r: rts
:   ldy #0                  ; first statue tile from the top
@f: lda td_map,y
    cmp #MT_CRYSTAL
    beq @at
    iny
    cpy #PF_ROWS * 16
    bne @f
    rts
@at:
    tya
    and #$F0
    clc
    adc #PF_Y - 9
    sta tmp0
    tya
    asl a
    asl a
    asl a
    asl a
    clc
    adc #12
    tay
    lda #<ITEM_CRYSTAL
    ldx #3
    jmp PutSprite

; ---------------------------------------------------------------- arriving
; PlaceLink: came by stairs? Put Link beside this room's stairs. C=1 if placed.
StairsArrive:
    lda td_elev
    beq @no
    lda #0
    sta td_elev
    ldy #PF_ROWS * 16
@l: dey
    ldx td_map,y
    lda MtSolid,x
    and #SOLID_DOWN | SOLID_UP
    bne @found
    cpy #0
    bne @l
@no:
    clc
    rts
@found:
    and #SOLID_DOWN
    sta tmp0
    tya
    and #$0F
    asl a
    asl a
    asl a
    asl a
    sta td_px
    tya
    and #$F0
    ldx tmp0
    bne @above              ; stairs down sit at the bottom: step out above them
    clc
    adc #16
    ldx #0                  ; facing down, away from the stairs
    beq @set
@above:
    sec
    sbc #16
    ldx #1
@set:
    sta td_py
    stx td_dir
    sec
    rts

; The west / east edge Link arrives at: if the middle row is walled, the lowest open row.
EdgeRow:
    lda td_px
    ldy td_py
    jsr HitboxAt
    bcc @r
    lda #160
    sta tmp3
@l: lda td_px
    ldy tmp3
    jsr HitboxAt
    bcc @ok
    lda tmp3
    sec
    sbc #8
    sta tmp3
    bne @l
    rts
@ok:
    lda tmp3
    sta td_py
@r: rts
