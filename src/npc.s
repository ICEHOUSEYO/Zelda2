; Townspeople for the top-down engine.
; Objects are spawned by the original spawner (so every type gets its own init, text ids and
; flags), then moved and drawn here in top-down. Talking reuses the original dialogue system:
; we set the same variables the side-view NPC code sets, and the NMI runs the text box.
.include "z2.inc"
.include "td.inc"

ObjActive   = $B6       ; ,x  slot 0-5 (object 1-6) in use
ObjX        = $4E       ; ,x
ObjType     = $A1       ; ,x
ObjBusy     = $AF       ; ,x  nonzero: not ready to talk
ObjTalked1  = $05C3     ; ,x  counters the NPC scripts read
ObjTalked2  = $05A5
TalkSlot    = $048B

DialogFlag  = $DE

TypeFigure  = $6DD5     ; towns: original figure (frame offset into bank 3 $95D4) per type
FACE_BACK   = $80       ; td_npc_face: walking away (into a doorway)

.segment "BANK8"

; ---------------------------------------------------------------- spawning
; Fill the object slots with the current room's (= page's) objects.
NpcSpawnRoom:
    ldx #5
    lda #0
:   sta ObjActive,x
    dex
    bpl :-
    ; forget which list entries were spawned, so a room repopulates when re-entered
    ldy #0
    lda ($D6),y
    sta tmp4
    ldy #1
@clr:
    cpy tmp4
    bcs @spawn
    lda ($D6),y
    and #$7F
    sta ($D6),y
    iny
    iny
    bne @clr
@spawn:
    lda #<ORIG_SPAWN
    sta td_far
    lda #>ORIG_SPAWN
    sta td_far+1
    lda td_room
    sta td_npc_i            ; page to spawn from
    lda RegionIndex         ; field battles: a page holds only one or two of the area's
    bne @page               ; enemies, so a top-down room gets the whole area's (up to 6)
    sta td_npc_i
@page:
    lda #0
    sta td_col
@col:
    ldx #0
@find:
    lda ObjActive,x
    beq @free
    inx
    cpx #6
    bne @find
    beq @place              ; all slots full
@free:
    stx $10
    lda td_npc_i
    sta $00
    lda td_col
    sta $01
    jsr FarCall
    ldx $10
    lda ObjActive,x
    bne @col                ; spawned: look for another at this column
    inc td_col
    lda td_col
    cmp #16
    bne @col
    lda RegionIndex
    bne @place
    inc td_npc_i
    lda td_npc_i
    cmp #4
    bcc @page
@place:
    lda RegionIndex
    cmp #1
    beq :+
    jsr CrystalFind
    jsr EnemyPlace          ; anywhere but towns: enemies, and a palace room's items
    jmp PlaceItems
:   ldx #5
@pl:
    lda ObjActive,x
    beq @next
    lda ObjBusy,x           ; $80: waiting behind her door until Link comes near (types
    cmp #$80                ; $13-$18). Top-down shows her outside from the start.
    bne :+
    lda #0
    sta ObjBusy,x
:   txa                     ; alternate the two lanes beside the road
    and #1
    beq :+
    lda #96
    bne :++
:   lda #72
:   sta td_npc_y,x
    lda #0
    sta td_npc_dir,x
    sta td_npc_face,x
    ldy ObjType,x           ; look like the original's figure for this type
    lda TypeFigure,y
    lsr a
    lsr a
    cmp #<FIGURES
    bcc :+
    lda #0
:   tay
    lda FigureDesign,y
    sta td_npc_look,x
    txa
    asl a
    asl a
    asl a
    asl a
    ora #$18
    sta td_npc_t,x
@next:
    dex
    bpl @pl
    rts

; ---------------------------------------------------------------- wandering
NpcUpdate:
    lda RegionIndex
    cmp #1
    beq :+
    jmp EnemyUpdate
:   ldx #5
@l:
    stx td_npc_i
    lda ObjActive,x
    beq @next
    lda ObjLeading,x
    cmp #2
    bne :+
    jsr NpcLead
    jmp @next
:   dec td_npc_t,x
    bne @move
    ; pick idle / left / right
    lda FrameCount
    eor ObjX,x
    eor td_npc_y,x
    and #3
    beq @idle
    cmp #1
    beq @idle
    cmp #2
    beq :+
    lda #1
    bne :++
:   lda #$FF
:   sta td_npc_dir,x
    sta td_npc_face,x
    bne @timer
@idle:
    lda #0
    sta td_npc_dir,x
@timer:
    lda FrameCount
    and #$3F
    ora #$20
    sta td_npc_t,x
@move:
    lda FrameCount
    and #1
    bne @next               ; half Link's speed
    lda td_npc_dir,x
    beq @next
    stx td_npc_i
    bmi @left
    lda ObjX,x
    cmp #224
    bcs @stop
    adc #15
    jsr NpcBlocked
    bcs @stop
    inc ObjX,x
    bne @next
@left:
    lda ObjX,x
    cmp #16
    bcc @stop
    sbc #1
    jsr NpcBlocked
    bcs @stop
    dec ObjX,x
    jmp @next
@stop:
    ldx td_npc_i
    lda #0
    sta td_npc_dir,x
@next:
    ldx td_npc_i
    dex
    stx td_npc_i
    bmi :+
    jmp @l
:   rts

; A townsperson who said "come in" walks to the room's door and goes in, which opens it
; for a while (the original opens the door's tile in the area buffer the same way).
NpcLead:
    ldy #PF_ROWS * 16 - 1
@find:
    lda td_map,y
    cmp #META_DOOR
    beq @found
    dey
    cpy #$FF
    bne @find
    beq @gone
@found:
    tya
    and #$0F
    asl a
    asl a
    asl a
    asl a
    sta tmp0                ; door x
    tya
    and #$F0
    sta tmp1                ; door y
    ldx td_npc_i
    lda ObjX,x
    cmp tmp0
    beq @atx
    bcc @right
    dec ObjX,x
    lda #$FF
    bne @face
@right:
    inc ObjX,x
    lda #1
@face:
    sta td_npc_dir,x
    sta td_npc_face,x
    rts
@atx:
    lda #0
    sta td_npc_dir,x
    lda #FACE_BACK
    sta td_npc_face,x
    lda td_npc_y,x
    cmp tmp1
    beq @gone
    bcc @gone
    dec td_npc_y,x
    rts
@gone:
    ldx td_npc_i
    lda #0
    sta ObjActive,x
    sta ObjLeading,x
    lda #240
    sta td_dooropen
    rts

; A = x to test, slot in td_npc_i. Checks the NPC's feet row. C=1 blocked. Returns X = slot.
NpcBlocked:
    pha
    lda td_npc_y,x
    clc
    adc #12
    tay
    pla
    jsr IsSolid
    ldx td_npc_i
    rts

; ---------------------------------------------------------------- drawing
; One 8x16 sprite per townsperson, at Link's scale: side frames while walking (drawn facing
; left, flipped for right), front when standing, back (flip toggling) when walking away.
NpcDraw:
    lda RegionIndex
    cmp #1
    beq :+
    jsr CrystalDraw
    jmp EnemyDraw
:   ldx #5
@l:
    stx td_npc_i
    lda ObjActive,x
    beq @next
    lda td_npc_y,x
    clc
    adc #PF_Y - 1
    sta tmp0
    ldy td_npc_look,x
    lda DesignPal,y
    sta tmp2                ; attributes
    lda DesignTile,y
    sta tmp1                ; first tile of the design
    lda td_npc_face,x
    cmp #FACE_BACK
    beq @back
    lda td_npc_dir,x
    beq @front
    bmi :+
    lda tmp2
    ora #$40
    sta tmp2
:   lda FrameCount
    lsr a
    lsr a
    and #2                  ; side frame 0 / 1 every 8 frames
    bpl @put
@back:
    lda FrameCount
    asl a
    asl a
    asl a
    and #$40
    ora tmp2
    sta tmp2
    lda #4
    bne @put
@front:
    lda #6
@put:
    clc
    adc tmp1
    pha
    lda ObjX,x
    clc
    adc #4
    tay
    ldx tmp2
    pla
    jsr PutSprite
@next:
    ldx td_npc_i
    dex
    bmi :+
    jmp @l
:   rts

; ---------------------------------------------------------------- talking
; B pressed: talk to a townsperson next to Link, the way the side-view NPC code does it.
; C=1 if a conversation started.
NpcTryTalk:
    lda RegionIndex
    cmp #1
    beq :+
    clc
    rts
:   ldx #5
@l:
    lda ObjActive,x
    beq @next
    lda ObjX,x
    sec
    sbc td_px
    bcs :+
    eor #$FF
    adc #1
:   cmp #22
    bcs @next
    lda td_npc_y,x
    sec
    sbc td_py
    bcs :+
    eor #$FF
    adc #1
:   cmp #22
    bcs @next
    lda ObjBusy,x
    bne @next
    lda ObjType,x           ; only townspeople: the original's dialogue handlers (bank 3
    cmp #$0A                ; $B44E) cover types $0A-$22, anything else would crash it
    bcc @next
    cmp #$23
    bcs @next
    stx TalkSlot
    lda #2
    sta DialogState
    sta DialogFlag
    inc ObjTalked1,x
    lda #0
    sta $0400
    inc ObjTalked2,x
    lda #0
    sta td_npc_dir,x        ; stop and face Link
    sec
    rts
@next:
    dex
    bpl @l
    clc
    rts
