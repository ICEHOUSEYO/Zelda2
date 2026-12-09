; Enemies for the top-down engine (every region but towns).
; The original spawner fills the object slots and sets each enemy's hit points from the
; region's tables ($C2,x). The numbers stay the original's: sword damage ($E66C by attack
; level), contact damage (the fixed bank's own routine at $E2EF, by the enemy's damage class
; and Link's life level) and XP ($DDC0/$DDDC by the enemy's XP class). Movement and art are
; new: tools/enemies.py gives each west Hyrule type a behaviour, a design and a projectile.
.include "z2.inc"
.include "td.inc"

ObjActive   = $B6
ObjX        = $4E
ObjType     = $A1
ObjHP       = $C2

TypeXp      = $6DD5     ; region table: low nibble = XP class
XpLoTab     = $DDC0
XpHiTab     = $DDDC
SwordDmg    = $E66C     ; by attack level ($0777)
AttackLevel = $0777
XpGainLo    = $0756
XpGainHi    = $0755
Knocked     = $0518     ; nonzero: the damage routine is still knocking Link back
ORIG_HURT   = $E2EF     ; X = enemy slot: damage Link by its class, C=1 if hurt
SndReq2     = $ED

K_NONE      = 0         ; behaviours (tools/enemies.py KINDS)
K_SLIME     = 1
K_WALKER    = 2
K_SHOOTER   = 3
K_FLYER     = 4
K_CRAWLER   = 5
K_SPIDER    = 6
K_BURROW    = 7
PK_ROCK     = 0         ; projectiles (tools/enemies.py PROJ_KINDS)
PK_FIRE     = 1
PK_AXE      = 2
PK_SPEAR    = 3
PK_MACE     = 4
PK_HELMET   = 5
RegionBank  = $0769     ; the region's PRG bank (field: 1 west Hyrule, 2 east)
TopState    = $076C     ; 1 in game, 3 the ending
PageFlag    = $C2A6     ; X = page -> A nonzero while its boss / item / door is still there
PageClear   = $C295
HIT_TIME    = 16        ; flash / no-repeat-hit frames after a sword hit
DEAD_TIME   = 16
KB_TIME     = 8
HIDDEN      = $80       ; td_en_st of a burrower that is underground
K_BOSS      = 9         ; a 32x32 palace boss (td_en_look = tools/enemies.py BOSSES index)
K_ITEM      = 8         ; a dropped item (td_en_st = item id, td_npc_t = time left / 2)
TypeDrop    = $6DF9     ; region table: bits 6-7 = drop group (0 none)
DropCount   = $05DE     ; ,group: kills toward the next drop (the original's counters)
DropItems   = $E870     ; 8 items for groups 1 and 3, 8 for group 2 (bit 7 set)
IT_BAG50    = $0A       ; item ids: $0A-$0D P-bags, $10 blue jar, $11 red jar
IT_BLUE     = $10
IT_RED      = $11

; box scratch (zero page, free while the engine runs)
bx0 = $09
bx1 = $0A
by0 = $0B
by1 = $0D

.segment "BANK8"

; ---------------------------------------------------------------- spawning
; After the spawner ran for the room: give each enemy its behaviour and look, drop objects
; with none (items, generators, ...) and put the rest on a free spot.
EnemyPlace:
    ldx #NPROJ - 1
    lda #0
:   sta td_pr_k,x
    dex
    bpl :-
    ldx #5
@l: stx td_npc_i
    lda #0
    sta td_en_hit,x
    sta td_en_dead,x
    sta td_en_st,x
    sta td_npc_face,x
    sta td_en_drop,x
    lda ObjActive,x
    bne :+
    jmp @next
:   jsr Classify
    bne :+
    lda #0                  ; nothing to do with it top-down
    sta ObjActive,x
    beq @next
:   lda ObjHP,x             ; a few types have 0 hit points: one hit kills them
    bne :+
    inc ObjHP,x
:   ; start in a column near where the original put it, on a row that is free
    lda ObjX,x
    cmp #ROOM_W_PX - 16
    bcc :+
    lda #ROOM_W_PX - 16
:   cmp #16
    bcs :+
    lda #16
:   and #$F0
    sta ObjX,x
    txa
    asl a
    asl a
    asl a
    asl a
    asl a                   ; slot * 32: spread rows
    clc
    adc #32
    sta tmp2
    lda #8                  ; try up to 8 rows
    sta tmp4
@try:
    lda tmp2
    cmp #ROOM_H_PX - 16
    bcc :+
    sbc #ROOM_H_PX - 32
    sta tmp2
:   ldx td_npc_i
    lda ObjX,x
    ldy tmp2
    jsr HitboxAt
    bcc @ok
    lda tmp2
    clc
    adc #16
    sta tmp2
    dec tmp4
    bne @try
@ok:
    ldx td_npc_i
    lda tmp2
    sta td_npc_y,x
    txa
    asl a
    asl a
    asl a
    adc #20
    sta td_npc_t,x
    lda #$FF                ; resting
    sta td_npc_dir,x
    lda td_en_kind,x
    cmp #K_BOSS
    bne :+
    jsr BossPlace
    jmp @next
:   cmp #K_BURROW
    bne @next
    lda #HIDDEN             ; burrowers start underground
    sta td_en_st,x
@next:
    ldx td_npc_i
    dex
    bmi :+
    jmp @l
:   rts

; X = slot: set td_en_kind / td_en_look from the type table (west Hyrule) or, for types not
; in it yet, from the hit points. -> A = kind, Z set for none. Keeps X.
Classify:
    ldy ObjType,x
    cpy #<EN_TYPES
    bcc :+
    jmp @hp
:   lda RegionIndex         ; field battles: by the overworld's PRG bank
    beq @field
    cmp #3                  ; palaces 1, 2, 5
    beq @r3
    cmp #5                  ; the Great Palace
    bne :+
    lda GEnKind,y
    beq @hp
    sta td_en_kind,x
    lda GEnLook,y
    jmp @look
:   cmp #4                  ; palaces 3, 4, 6
    bne @hp
    lda QEnKind,y
    beq @hp
    sta td_en_kind,x
    lda QEnLook,y
    jmp @look
@r3:
    lda PEnKind,y
    beq @hp
    sta td_en_kind,x
    lda PEnLook,y
    cpy #$21                ; type $21 past Parapa's areas is palace 2's Helmethead
    bne @look
    ldy AreaIndex
    cpy #$0E
    bcc @look
    lda #<BOSS_HELMETHEAD
@look:
    sta td_en_look,x
    lda td_en_kind,x
    cmp #K_BOSS
    bne @r
    txa                     ; a beaten boss stays beaten: his page's flag is clear
    pha
    ldx td_room
    jsr PageFlag
    sta tmp0
    pla
    tax
    lda tmp0
    beq @none
    lda #K_BOSS
@r: rts
@field:
    lda RegionBank
    cmp #2
    bne @west
    lda EEnKind,y           ; east Hyrule
    beq @hp
    sta td_en_kind,x
    lda EEnLook,y
    sta td_en_look,x
    lda td_en_kind,x
    rts
@west:
    lda EnKind,y
    beq @hp
    sta td_en_kind,x
    lda EnLook,y
    sta td_en_look,x
    lda td_en_kind,x
    rts
@hp:
    lda td_pal              ; palaces: type 0 is the fairy
    cmp #1
    bne :+
    lda ObjType,x
    bne :+
    lda #IT_FAIRY
    sta td_en_st,x
    lda #$FE                ; stays, but isn't one of the page's placed items
    sta td_en_drop,x
    lda #K_ITEM
    sta td_en_kind,x
    rts
:   lda ObjHP,x
    beq @none
    cmp #250                ; can't be killed (palace drips): left out
    bcs @none
    cmp #4
    bcc @slime
    lda #<LOOK_GOBLIN
    ldy td_pal              ; (palaces have no goblin)
    cpy #1
    bne :+
    lda #<LOOK_KNIGHT
:   sta td_en_look,x
    lda #K_WALKER
    bne @set
@slime:
    lda #<LOOK_SLIME
    sta td_en_look,x
    lda #K_SLIME
@set:
    sta td_en_kind,x
    rts
@none:
    lda #K_NONE
    sta td_en_kind,x
    rts

; ---------------------------------------------------------------- per frame
EnemyUpdate:
    jsr ProjUpdate
    ldx #5
@l: stx td_npc_i
    lda ObjActive,x
    beq @next
    lda td_en_dead,x
    beq :+
    dec td_en_dead,x
    bne @next
    jsr EndCheck            ; Dark Link is gone: the ending
    lda td_en_drop,x        ; puff finished: leave its item, or go
    bne @item
    sta ObjActive,x
    beq @next
@item:
    sta td_en_st,x
    lda #0
    sta td_en_drop,x
    lda #K_ITEM
    sta td_en_kind,x
    lda #200                ; about 7 seconds
    sta td_npc_t,x
    bne @next
:   lda td_en_hit,x
    beq :+
    dec td_en_hit,x
:   lda td_en_kind,x
    asl a
    tay
    lda AiTab - 2,y
    sta ptr
    lda AiTab - 1,y
    sta ptr + 1
    jsr @call
    ldx td_npc_i
    lda td_en_kind,x
    cmp #K_ITEM
    beq @next
    lda td_en_st,x          ; underground: can't hit or be hit
    bpl @hits
    lda td_en_kind,x
    cmp #K_BURROW
    beq @next
@hits:
    jsr SwordCheck
    ldx td_npc_i
    lda td_en_dead,x
    bne @next
    jsr TouchCheck
@next:
    ldx td_npc_i
    dex
    bpl @l
    rts
@call:
    jmp (ptr)

AiTab:  .word SlimeAI, WalkerAI, ShooterAI, FlyerAI, CrawlerAI, SpiderAI, BurrowAI, ItemAI
        .word BossAI

; Slime: sits, then hops a short way, mostly toward Link.
SlimeAI:
    dec td_npc_t,x
    bne @move
    lda td_npc_dir,x
    bpl @rest               ; was hopping: rest
    jsr TowardLink
    sta td_npc_dir,x
    lda #12
    sta td_npc_t,x
    rts
@rest:
    lda FrameCount
    and #$1F
    ora #$18
    sta td_npc_t,x
    lda #$FF
    sta td_npc_dir,x
    rts
@move:
    lda td_npc_dir,x
    bmi @r
    jsr Step
    bcs Turn
    lda td_npc_dir,x
    jsr Step
    bcs Turn
@r: rts

; Blocked: turn to a side direction (X = slot)
Turn:
    lda td_npc_dir,x
    and #2
    eor #2
    sta tmp0
    lda FrameCount
    eor ObjX,x
    and #1
    ora tmp0
    sta td_npc_dir,x
    sta td_npc_face,x
    rts

; Walker: walks steadily, turns toward Link now and then, turns away from walls.
WalkerAI:
    dec td_npc_t,x
    bne WalkMove
WalkPick:
    lda FrameCount
    eor ObjX,x
    and #3
    beq @rand
    jsr TowardLink
    jmp @set
@rand:
    lda FrameCount
    lsr a
    lsr a
    and #3
@set:
    sta td_npc_dir,x
    sta td_npc_face,x
    lda FrameCount
    and #$1F
    ora #$20
    sta td_npc_t,x
WalkMove:
    lda FrameCount
    and #3
    beq @r                  ; 3 px every 4 frames
    lda td_npc_dir,x
    bmi @r
    jsr Step
    bcs Turn
@r: rts

; Shooter: a walker that now and then stops, turns to Link and throws.
ShooterAI:
    lda td_en_st,x
    beq @walk
    dec td_en_st,x          ; winding up, standing still
    bne @r
    jmp Fire
@walk:
    dec td_npc_t,x
    bne WalkMove
    lda FrameCount
    eor ObjX,x
    and #2
    beq WalkPick
    jsr TowardLink
    sta td_npc_dir,x
    sta td_npc_face,x
    lda #20
    sta td_en_st,x
    lda #40                 ; then walk on for a while
    sta td_npc_t,x
@r: rts

; X = slot: throw this type's projectile the way the enemy faces (if a slot is free).
Fire:
    ldy #NPROJ - 1
:   lda td_pr_k,y
    beq @free
    dey
    bpl :-
    rts
@free:
    sty tmp4
    ldy ObjType,x
    lda td_en_kind,x
    cmp #K_BOSS
    bne :+
    ldy td_en_look,x
    lda BossProj,y
    bpl @pk
:   lda RegionIndex
    beq @west
    cmp #4
    beq @q
    cmp #5
    beq @g
    lda PEnProj,y
    bpl @pk
@east:
    lda EEnProj,y
    bpl @pk
@q: lda QEnProj,y
    bpl @pk
@g: lda GEnProj,y
    bpl @pk
@west:
    lda RegionBank
    cmp #2
    beq @east
    lda EnProj,y
@pk:
:   sta tmp3
    ldy tmp4
    clc
    adc #1
    sta td_pr_k,y
    txa
    sta td_pr_src,y
    lda td_en_kind,x        ; a boss throws from his middle
    cmp #K_BOSS
    bne :+
    lda #12
    .byte $2C               ; (bit abs: skips the lda #4)
:   lda #4
    clc
    adc ObjX,x
    sta td_pr_x,y
    lda td_en_kind,x
    cmp #K_BOSS
    bne :+
    lda #8
    .byte $2C
:   lda #0
    clc
    adc td_npc_y,x
    sta td_pr_y,y
    lda #90
    sta td_pr_t,y
    lda #0
    sta td_pr_dx,y
    sta td_pr_dy,y
    lda #2                  ; speed
    ldx tmp3
    cpx #PK_SPEAR
    bne :+
    lda #3
:   sta tmp2
    ldx td_npc_i
    lda td_npc_face,x
    lsr a                   ; C = up / right
    bne @h
    lda tmp2
    bcc :+
    eor #$FF
    adc #0                  ; C=1: -speed
:   sta td_pr_dy,y
    rts
@h: lda tmp2
    bcs :+
    eor #$FF
    sec
    adc #0
:   sta td_pr_dx,y
    rts

; Flyer: flutters on diagonals over everything, now toward Link, now off at a slant,
; resting now and then. td_npc_dir bit 0: x going left, bit 1: y going up; $FF resting.
FlyerAI:
    dec td_npc_t,x
    bne @move
    lda FrameCount
    eor ObjX,x
    and #3
    bne :+
    lda #$FF
    sta td_npc_dir,x
    lda #24
    sta td_npc_t,x
    rts
:   lda #0
    sta tmp0
    lda td_px
    cmp ObjX,x
    bcs :+
    inc tmp0
:   lda td_py
    cmp td_npc_y,x
    bcs :+
    lda tmp0
    ora #2
    sta tmp0
:   lda FrameCount
    and #4
    beq :+
    lda tmp0                ; half the time veer off on the other diagonal
    eor #1
    sta tmp0
:   lda tmp0
    sta td_npc_dir,x
    lda FrameCount
    and #$1F
    ora #$18
    sta td_npc_t,x
    rts
@move:
    lda td_npc_dir,x
    bmi @r
    lda FrameCount
    and #3
    beq @r
    lda td_npc_dir,x
    lsr a
    bcs @left
    lda ObjX,x
    cmp #ROOM_W_PX
    bcs @fx
    inc ObjX,x
    jmp @y
@left:
    lda ObjX,x
    beq @fx
    dec ObjX,x
    jmp @y
@fx:
    lda td_npc_dir,x
    eor #1
    sta td_npc_dir,x
@y: lda td_npc_dir,x
    and #2
    bne @up
    lda td_npc_y,x
    cmp #ROOM_H_PX
    bcs @fy
    inc td_npc_y,x
    rts
@up:
    lda td_npc_y,x
    beq @fy
    dec td_npc_y,x
    rts
@fy:
    lda td_npc_dir,x
    eor #2
    sta td_npc_dir,x
@r: rts

; Crawler: creeps in straight lines, turning at walls and now and then on its own.
CrawlerAI:
    lda td_npc_dir,x
    bpl :+
    jsr TowardLink
    sta td_npc_dir,x
:   dec td_npc_t,x
    bne :+
    lda FrameCount
    eor ObjX,x
    lsr a
    and #3
    sta td_npc_dir,x
    lda FrameCount
    and #$3F
    ora #$40
    sta td_npc_t,x
:   lda FrameCount
    and #1
    beq @r
    lda td_npc_dir,x
    jsr Step
    bcc @r
    jmp Turn
@r: rts

; Spider: drops on its thread to Link's row, waits, climbs back to the top, drifts over
; Link's column and drops again. td_en_st: 0 dropping, 1 waiting, 2 climbing, 3 drifting.
SpiderAI:
    lda td_en_st,x
    beq @down
    cmp #2
    beq @up
    bcs @drift
    dec td_npc_t,x          ; 1: waiting
    bne @r
    lda #2
    sta td_en_st,x
    rts
@down:
    lda td_npc_y,x
    cmp td_py
    bcs @stop
    cmp #ROOM_H_PX
    bcs @stop
    inc td_npc_y,x
    lda FrameCount
    and #1
    beq @r
    inc td_npc_y,x
    rts
@stop:
    lda #1
    sta td_en_st,x
    lda #40
    sta td_npc_t,x
    rts
@up:
    lda FrameCount
    and #1
    beq @r
    lda td_npc_y,x
    cmp #2
    bcc :+
    dec td_npc_y,x
    rts
:   lda #3
    sta td_en_st,x
    lda #48
    sta td_npc_t,x
    rts
@drift:
    dec td_npc_t,x
    bne :+
    lda #0
    sta td_en_st,x
    rts
:   lda FrameCount
    and #1
    beq @r
    lda td_px
    cmp ObjX,x
    beq @r
    bcc :+
    inc ObjX,x
    rts
:   dec ObjX,x
@r: rts

; Burrower: underground (hidden, harmless) for a while, then surfaces beside Link, creeps
; after him and sinks again. td_en_st: HIDDEN, or frames left of surfacing (0 = up).
BurrowAI:
    dec td_npc_t,x
    bne @act
    lda td_en_st,x
    bmi @surface
    lda #HIDDEN             ; sink
    sta td_en_st,x
    lda FrameCount
    and #$3F
    ora #$40
    sta td_npc_t,x
    rts
@surface:
    lda #1                  ; if no spot is free, try again next frame
    sta td_npc_t,x
    lda FrameCount
    and #$10
    beq @west
    lda td_px
    clc
    adc #32
    bcs @r
    cmp #ROOM_W_PX
    bcs @r
    bcc @spot
@west:
    lda td_px
    sec
    sbc #32
    bcc @r
@spot:
    sta tmp2
    ldy td_py
    jsr HitboxAt
    ldx td_npc_i
    bcs @r
    lda tmp2
    sta ObjX,x
    lda td_py
    sta td_npc_y,x
    lda #16
    sta td_en_st,x
    lda #120
    sta td_npc_t,x
    rts
@act:
    lda td_en_st,x
    bmi @r
    beq :+
    dec td_en_st,x          ; still coming up
    rts
:   lda FrameCount
    and #3
    bne @r
    jsr TowardLink
    sta td_npc_face,x
    jsr Step
@r: rts

; An item: a drop (blinks out after a while), or one the palace placed (td_en_drop = $FF:
; stays, and taking it clears the original's flag for its page). Link takes it by touch.
ItemAI:
    lda td_en_drop,x
    bne :+                  ; placed: no time limit
    lda FrameCount
    and #1
    bne :+
    dec td_npc_t,x
    bne :+
    lda #0
    sta ObjActive,x
    rts
:   jsr EnemyBox
    jsr LinkBox
    jsr Overlap
    bcs :+
    rts
:   ldx td_npc_i
    lda #0
    sta ObjActive,x
    lda td_en_drop,x
    cmp #$FF
    bne :+
    jsr ItemTaken
:   lda td_en_st,x
    cmp #IT_BLUE
    beq @blue
    cmp #IT_RED
    beq @red
    cmp #IT_FAIRY
    beq @fairy
    cmp #IT_KEY
    beq @key
    bcc @treasure           ; 0-7: candle, glove, raft, boots, flute, cross, hammer, magic key
    cmp #IT_CONT_M
    bcs @container
    sec                     ; P-bag: $0A-$0D = 50, 100, 200, 500 XP
    sbc #IT_BAG50
    cmp #4
    bcs @r
    tay
    lda BagXpLo,y
    clc
    adc XpGainLo
    sta XpGainLo
    lda BagXpHi,y
    adc XpGainHi
    sta XpGainHi
    rts
@blue:
    lda MagicRefill         ; one container's worth (16 refill steps of 2)
    clc
    adc #16
    bcc :+
    lda #$FF
:   sta MagicRefill
    rts
@red:
    lda #$FF                ; all of it
    sta MagicRefill
    rts
@fairy:
    lda #$FF                ; all life back
    sta LifeRefill
    rts
@key:
    inc Keys                ; (as $E7B5)
    lda #8
    sta SndReq
    rts
@treasure:
    tay                     ; (as $E78F)
    lda Inventory,y
    ora #1
    sta Inventory,y
    lda #$10
    sta SndReq3
    rts
@container:
    cmp #IT_CONT_M + 2
    bcs @r
    tay                     ; $0E magic, $0F heart container: $0783 / $0784 (as $E7CD)
    lda $0775,y
    clc
    adc #1
    sta $0775,y
    lda #$FF
    sta MagicRefill - IT_CONT_M,y
    lda #$10
    sta SndReq3
@r: rts
MagicRefill = $070C
LifeRefill  = $070D
Keys        = $0793
Inventory   = $0785
SndReq3     = $EB
IT_KEY      = $08
IT_CONT_M   = $0E
IT_FAIRY    = $FE
BagXpLo: .byte <50, <100, <200, <500
BagXpHi: .byte >50, >100, >200, >500

; X = slot -> A = direction (0 down, 1 up, 2 left, 3 right) toward Link, longer axis first
TowardLink:
    lda td_px
    sec
    sbc ObjX,x
    php
    bcs :+
    eor #$FF
    adc #1
:   sta tmp1                ; |dx|
    lda td_py
    sec
    sbc td_npc_y,x
    php
    bcs :+
    eor #$FF
    adc #1
:   cmp tmp1
    bcc @horiz
    plp                     ; dy sign
    plp
    bcs :+
    lda #1
    rts
:   lda #0
    rts
@horiz:
    plp
    plp                     ; dx sign
    bcs :+
    lda #2
    rts
:   lda #3
    rts

; A = direction, slot in td_npc_i: move one pixel if free. C=1 if blocked. Returns X = slot.
Step:
    ldx td_npc_i
    tay
    lda ObjX,x
    clc
    adc DirDX,y
    cmp #ROOM_W_PX + 1
    bcs @blocked
    sta tmp2
    lda td_npc_y,x
    clc
    adc DirDY,y
    cmp #ROOM_H_PX + 1
    bcs @blocked
    sta tmp3
    tay
    lda tmp2
    jsr HitboxAt
    ldx td_npc_i
    bcs @blocked
    lda tmp2
    sta ObjX,x
    lda tmp3
    sta td_npc_y,x
    clc
    rts
@blocked:
    ldx td_npc_i
    sec
    rts

DirDX:  .byte 0, 0, $FF, 1
DirDY:  .byte 1, $FF, 0, 0

; ---------------------------------------------------------------- projectiles
; Rocks, fire, axes and spears fly straight until they leave the room, hit a wall or time
; out. Link's shield stops rocks and spears coming at his face (as long as he isn't
; swinging); fire and axes get through. They hurt by the thrower's damage class.
ProjUpdate:
    lda td_cmask
    pha
    lda #2                  ; only what blocks a hop (walls, trees) stops them: not water
    sta td_cmask
    ldx #NPROJ - 1
@l: stx td_npc_i
    lda td_pr_k,x
    beq @next
    dec td_pr_t,x
    beq @kill
    lda td_pr_x,x
    clc
    adc td_pr_dx,x
    cmp #ROOM_W_PX + 8      ; also catches going off the left edge (wraps)
    bcs @kill
    sta td_pr_x,x
    lda td_pr_y,x
    clc
    adc td_pr_dy,x
    cmp #ROOM_H_PX + 8
    bcs @kill
    sta td_pr_y,x
    clc
    adc #8
    tay
    lda td_pr_x,x
    clc
    adc #4
    jsr IsSolid
    ldx td_npc_i
    bcs @kill
    jsr ProjTouch
    jmp @next
@kill:
    lda #0
    sta td_pr_k,x
@next:
    ldx td_npc_i
    dex
    bpl @l
    pla
    sta td_cmask
    rts

; X = projectile: hit Link?
ProjTouch:
    lda Invincible
    ora td_kb
    ora td_hop
    bne @r
    lda td_pr_x,x
    clc
    adc #1
    sta bx0
    adc #6
    sta bx1
    lda td_pr_y,x
    clc
    adc #4
    sta by0
    adc #8
    sta by1
    jsr LinkBox
    jsr Overlap
    bcc @r
    ldx td_npc_i
    jsr ProjDir
    sta tmp4
    lda td_pr_k,x
    cmp #PK_FIRE + 1
    beq @hurt
    cmp #PK_AXE + 1
    beq @hurt
    cmp #PK_MACE + 1
    beq @hurt
    lda td_atk              ; shield: facing the projectile, not swinging
    bne @hurt
    lda tmp4
    eor #1
    cmp td_dir
    bne @hurt
    lda #0                  ; blocked
    sta td_pr_k,x
    rts
@hurt:
    lda #0
    sta td_pr_k,x
    sta Knocked
    lda td_pr_src,x
    tax
    jsr ORIG_HURT
    bcc @r
    lda tmp4
    sta td_kbdir
    lda #KB_TIME
    sta td_kb
@r: rts

; X = projectile -> A = the way it flies (0 down, 1 up, 2 left, 3 right)
ProjDir:
    lda td_pr_dx,x
    beq @v
    bmi :+
    lda #3
    rts
:   lda #2
    rts
@v: lda td_pr_dy,x
    bmi :+
    lda #0
    rts
:   lda #1
    rts

; Link's body for contact checks: A = x0, tmp1 = x1, tmp2 = y0, tmp3 = y1
LinkBox:
    lda td_py
    clc
    adc #6
    sta tmp2
    adc #9
    sta tmp3
    lda td_px
    clc
    adc #12
    sta tmp1
    sbc #7                  ; C=0 here: px + 4
    rts

; ---------------------------------------------------------------- combat
; Enemy X's body: bx0..bx1, by0..by1
EnemyBox:
    lda td_en_kind,x
    cmp #K_BOSS
    beq @boss
    lda ObjX,x
    clc
    adc #2
    sta bx0
    adc #12
    sta bx1
    lda td_npc_y,x
    clc
    adc #2
    sta by0
    adc #12
    sta by1
    rts
@boss:
    lda ObjX,x
    clc
    adc #3
    sta bx0
    adc #26
    sta bx1
    lda td_npc_y,x
    clc
    adc #2
    sta by0
    adc #28
    sta by1
    rts

; Is the box (A..tmp1) x (tmp2..tmp3) overlapping the enemy box?  C=1 yes.
Overlap:
    cmp bx1
    bcs @no
    lda tmp1
    cmp bx0
    bcc @no
    beq @no
    lda tmp2
    cmp by1
    bcs @no
    lda tmp3
    cmp by0
    bcc @no
    beq @no
    sec
    rts
@no:
    clc
    rts

; The blade, while it is out.
SwordCheck:
    lda td_atk
    beq @r
    cmp #ATK_TIME - 2
    bcs @r
    lda td_en_hit,x
    bne @r
    jsr EnemyBox
    jsr SwordBox            ; -> A, tmp1, tmp2, tmp3
    jsr Overlap
    bcc @r
    ; hit
    ldx td_npc_i
    lda #HIT_TIME
    sta td_en_hit,x
    lda #$10
    sta SndReq2
    ldy AttackLevel
    lda ObjHP,x
    sec
    sbc SwordDmg,y
    sta ObjHP,x
    beq @kill
    bcc @kill
    lda td_en_kind,x        ; bosses don't budge
    cmp #K_BOSS
    beq @r
    ; knock it back a little
    lda td_dir
    pha
    jsr Step
    pla
    pha
    jsr Step
    pla
    pha
    jsr Step
    pla
    jsr Step
@r: rts
@kill:
    lda #0
    sta ObjHP,x
    lda #DEAD_TIME
    sta td_en_dead,x
    lda td_en_kind,x
    cmp #K_BOSS
    bne :+
    ldx td_room             ; beaten for good (Classify)
    jsr PageClear
    ldx td_npc_i
    lda #DEAD_TIME * 2
    sta td_en_dead,x
:
    lda #4
    sta SndReq
    ldy ObjType,x
    lda TypeXp,y
    and #$0F
    tay
    lda XpLoTab,y
    clc
    adc XpGainLo
    sta XpGainLo
    lda XpHiTab,y
    adc XpGainHi
    sta XpGainHi
    ; every 6th kill in a drop group leaves an item (as the original's $E88A)
    ldx td_npc_i
    ldy ObjType,x
    lda TypeDrop,y
    and #$C0
    beq @r2
    asl a
    rol a
    rol a                   ; group 1-3
    tax
    inc DropCount,x
    lda DropCount,x
    cmp #6
    bne @r2
    lda #0
    sta DropCount,x
    txa
    tay
    ldx td_npc_i
    lda FrameCount
    eor ObjX,x
    and #7
    cpy #2
    bne :+
    ora #8
:   tay
    lda DropItems,y
    and #$7F
    sta td_en_drop,x
@r2:
    rts

SndReq = $EF

; sword box for td_dir -> A=x0, tmp1=x1, tmp2=y0, tmp3=y1
SwordBox:
    ldy td_dir
    lda td_py
    clc
    adc SwY0,y
    bcc :+
    lda #0
:   sta tmp2
    lda td_py
    clc
    adc SwY1,y
    sta tmp3
    lda td_px
    clc
    adc SwX1,y
    bcc :+
    lda #$FF
:   sta tmp1
    lda td_px
    clc
    adc SwX0,y
    bcs :+                  ; wrapped past 0 going left: clamp
    cpy #2
    bne :+
    lda #0
:   rts
; down, up, left, right (offsets from Link's x/y; negatives wrap)
SwX0:   .byte 4, 7, <-12, 14
SwX1:   .byte 11, 14, 2, 28
SwY0:   .byte 12, <-10, 4, 4
SwY1:   .byte 26, 3, 12, 12

; Enemy touching Link: the original damage routine does the rest (life, sound, i-frames).
TouchCheck:
    lda Invincible
    ora td_kb
    ora td_hop              ; hopping over it
    bne @r
    jsr EnemyBox
    lda td_px
    clc
    adc #4
    pha
    adc #8
    sta tmp1
    lda td_py
    clc
    adc #6
    sta tmp2
    adc #9
    sta tmp3
    pla
    jsr Overlap
    bcc @r
    lda #0
    sta Knocked
    ldx td_npc_i
    jsr ORIG_HURT
    bcc @r
    ldx td_npc_i
    jsr TowardLink          ; knock Link away from the enemy
    sta td_kbdir
    lda #KB_TIME
    sta td_kb
@r: rts

; Every play frame: lava (MtSolid bit $40) burns Link when he is up against it, facing it,
; and throws him back the way he came.
LIFE        = $0774
LinkDead    = $0494
LifeLevel   = $0779
LavaCheck:
    lda Invincible
    ora td_kb
    ora td_hop
    bne @r
    lda #$40
    sta td_cmask
    ldy td_dir
    lda td_px
    clc
    adc LavaDx,y
    pha
    lda td_py
    clc
    adc LavaDy,y
    tay
    pla
    jsr HitboxAt
    lda #1
    sta td_cmask
    bcc @r
    ldy LifeLevel
    lda LavaDmg,y
    ldy $070F               ; the shield spell halves it
    beq :+
    lsr a
:   sta tmp0
    lda LIFE
    sec
    sbc tmp0
    bcs :+
    inc LinkDead            ; burnt to death
    lda #0
:   sta LIFE
    lda $074F               ; redraw the life meter
    ora #$40
    sta $074F
    lda #$20
    sta Invincible
    lda #1                  ; the original's hurt sound
    sta $E9
    lda td_dir
    eor #1
    sta td_kbdir
    lda #KB_TIME
    sta td_kb
@r: rts
LavaDx: .byte 0, 0, <-2, 2
LavaDy: .byte 2, <-2, 0, 0
LavaDmg: .byte 16, 14, 12, 10, 9, 8, 7, 6

; Every play frame after the enemies moved: Link's knockback and the game-over check (port of
; $D3CC: life ran out and the hit's invincibility has worn off). C=1: stop this frame.
LinkHurtStep:
    lda LinkDead
    beq @alive
    lda Invincible
    bne @alive
    sta LinkDead
    lda #1
    sta $EC
    lda #2
    sta $076C
    lda #0
    sta $2001
    sta td_kb
    lda #<$E18A
    sta td_far
    lda #>$E18A
    sta td_far+1
    jsr FarCall
    sec
    rts
@alive:
    lda td_kb
    beq @r
    dec td_kb
    lda td_dir
    pha
    lda td_kbdir
    sta td_dir
    lda #0
    sta td_hop
    sta td_atk
    jsr KbMove
    jsr KbMove
    pla
    sta td_dir
@r: clc
    rts
; ---------------------------------------------------------------- drawing
; Each enemy is a 16x16 frame from its design (tools/enemies.py): two 8x16 sprites.
; Four-frame designs: front / back (flipped every 8 frames while walking), side 0 / 1 (drawn
; facing left). Two-frame designs animate on their own.
EnemyDraw:
    jsr ProjDraw
    ldx #5
@l: stx td_npc_i
    lda ObjActive,x
    bne :+
    jmp @next
:
    lda td_npc_y,x
    clc
    adc #PF_Y - 1
    sta tmp0
    lda #0
    sta tmp4                ; flip
    lda td_en_dead,x
    beq :+
    ldy #<LOOK_PUFF
    jsr LookTileY
    sta tmp1
    lda LookPal,y
    sta tmp2
    jmp @put
:   lda td_en_kind,x
    cmp #K_ITEM
    bne :+
    jsr ItemDraw
    jmp @next
:   cmp #K_BOSS
    bne :+
    jsr BossDraw
    jmp @next
:   cmp #K_BURROW
    bne :+
    lda td_en_st,x
    bmi @next               ; underground
:   ldy td_en_look,x
    jsr LookTileY
    sta tmp1
    lda LookPal,y
    sta tmp2
    lda LookFrames,y
    cmp #4
    beq @four
    jsr Frame2
    jmp @addf
@four:
    lda td_npc_face,x
    cmp #2
    bcs @side
    asl a
    asl a                   ; front 0, back 4 (a 16x16 frame is 4 tiles)
    pha
    lda td_npc_dir,x
    bmi :+                  ; standing still
    lda FrameCount
    and #8
    asl a
    asl a
    asl a
    sta tmp4
:   pla
    jmp @addf
@side:
    lsr a                   ; C: facing right
    bcc :+
    lda #$40
    sta tmp4
:   lda FrameCount
    lsr a
    lsr a
    lsr a
    and #4
    clc
    adc #8                  ; side 0 / 1
@addf:
    clc
    adc tmp1
    sta tmp1
    lda td_en_hit,x         ; flash while hurt
    and #2
    beq @put
    lda tmp2
    eor #1
    sta tmp2
@put:
    lda tmp2
    ora tmp4
    sta tmp2
    ldx td_npc_i
    lda ObjX,x
    sta tmp4
    jsr Put16
@next:
    ldx td_npc_i
    dex
    bmi :+
    jmp @l
:   rts

; X = slot: a dropped item, one 8x16 sprite in the middle of the slot's 16x16 square.
; Blinks in its last two seconds.
ItemDraw:
    lda td_en_drop,x        ; placed items don't blink
    bne :+
    lda td_npc_t,x
    cmp #60
    bcs :+
    lda FrameCount
    and #4
    bne @r
:   lda td_en_st,x
    ldy #7
:   cmp ItemIds,y
    beq @put
    dey
    bpl :-
    ldy #8                  ; other treasures
    cmp #IT_BAG50
    bcc @put
    cmp #IT_CONT_M
    bcs @put
    ldy #2                  ; P-bags
@put:
    lda ItemTiles,y
    sta tmp1
    lda ItemPals,y
    sta tmp2
    ldx td_npc_i
    lda ObjX,x
    clc
    adc #4
    tay
    lda tmp1
    ldx tmp2
    jmp PutSprite
@r: rts
ItemIds:   .byte IT_BLUE, IT_RED, IT_BAG50, IT_KEY, 0, IT_FAIRY, IT_CONT_M, IT_CONT_M + 1
ItemTiles: .byte <ITEM_JAR, <ITEM_JAR, <ITEM_BAG, <ITEM_KEY, <ITEM_CANDLE, <ITEM_FAIRY
           .byte <ITEM_JAR, <ITEM_TREASURE, <ITEM_TREASURE
ItemPals:  .byte 3, 2, 2, 2, 2, 2, 3, 2, 1

; X = slot, two-frame design -> A = 0 or 8 (frame offset)
Frame2:
    lda td_en_kind,x
    cmp #K_SLIME
    bne :+
    lda td_npc_dir,x        ; hopping: squashed
    bmi @f0
    bpl @f1
:   cmp #K_BURROW
    bne :+
    lda td_en_st,x          ; coming up: head only
    bne @f0
    beq @f1
:   cmp #K_FLYER
    bne :+
    lda td_npc_dir,x        ; resting: wings down
    bmi @f1
    lda FrameCount
    and #4
    rts
:   lda FrameCount
    lsr a
    lsr a
    and #4
    rts
@f0:
    lda #0
    rts
@f1:
    lda #4
    rts

; 16x16 frame: tiles tmp1 (left column), tmp1+2 (right), at x tmp4, y tmp0, attributes tmp2
; (bit $40: mirrored, the columns swap).
Put16:
    lda tmp2
    and #$40
    beq @n
    lda tmp1
    clc
    adc #2
    sta bx0                 ; left column
    lda tmp1
    sta bx1                 ; right column
    jmp @go
@n: lda tmp1
    sta bx0
    clc
    adc #2
    sta bx1
@go:
    lda bx0
    ldy tmp4
    ldx tmp2
    jsr PutSprite
    lda tmp4
    clc
    adc #8
    tay
    lda bx1
    ldx tmp2
    jmp PutSprite

; Projectiles: one 8x16 sprite (rock, fire, spinning axe, upright spear), or two for a
; spear flying sideways.
ProjDraw:
    ldx #NPROJ - 1
@l: stx td_npc_i
    lda td_pr_k,x
    beq @next
    lda td_pr_y,x
    clc
    adc #PF_Y - 1
    sta tmp0
    ldy td_pr_k,x
    dey
    lda ProjTile,y
    sta tmp1
    lda #1                  ; grey
    sta tmp2
    cpy #PK_FIRE
    bne :+
    lda #2                  ; red
    sta tmp2
:   cpy #PK_HELMET
    bne :+
    lda #3                  ; blue
    sta tmp2
:   cpy #PK_AXE
    bne @spear
    lda FrameCount          ; spin: two frames, flipped every other turn
    and #4
    beq :+
    lda #<PROJ_AXE1
    sta tmp1
:   lda FrameCount
    and #8
    asl a
    asl a
    asl a
    asl a
    ora tmp2
    sta tmp2
    jmp @one
@spear:
    cpy #PK_SPEAR
    bne @one
    lda td_pr_dx,x
    beq @vert
    bmi :+                  ; drawn pointing left
    lda tmp2
    ora #$40
    sta tmp2
:   lda #<PROJ_SPEAR_H
    sta tmp1
    lda td_pr_x,x
    sec
    sbc #4
    bcs :+
    lda #0
:   sta tmp4
    jsr Put16
    jmp @next
@vert:
    lda td_pr_dy,x          ; drawn pointing up
    bmi @one
    lda tmp2
    ora #$80
    sta tmp2
@one:
    ldy td_pr_x,x
    lda tmp1
    ldx tmp2
    jsr PutSprite
@next:
    ldx td_npc_i
    dex
    bmi :+
    jmp @l
:   rts

; ---------------------------------------------------------------- bosses
; Y = design -> A = its first tile in this area's sprite bank (palaces have their own).
LookTileY:
    lda td_pal
    cmp #1
    beq :+
    lda LookTile,y
    rts
:   lda RegionIndex
    cmp #4
    beq :+
    cmp #5
    beq :++
    lda LookTileP,y
    rts
:   lda LookTileQ,y
    rts
:   lda LookTileG,y
    rts

; Horsehead: plods toward Link; now and then stops, winds up and hurls his mace at him.
BossAI:
    lda td_en_st,x
    beq @walk
    dec td_en_st,x          ; winding up
    bne @r
    jsr BossToward
    sta td_npc_face,x
    jmp Fire
@walk:
    dec td_npc_t,x
    bne @move
    lda #24
    sta td_en_st,x
    ldy td_en_look,x
    lda BossMove,y
    cmp #2
    bcc @slow
    bne :+
    jsr BossVanish
:   lda FrameCount          ; casters and fire-breathers attack more often
    and #$1F
    ora #$20
    bne :+
@slow:
    lda FrameCount
    and #$1F
    ora #$40
:   sta td_npc_t,x
@r: rts
@move:
    ldy td_en_look,x
    lda BossMove,y
    beq :+
    cmp #1
    beq @go                 ; charges at Link's speed
    rts                     ; stays put
:   lda FrameCount
    and #1
    beq @r                  ; half Link's speed
@go:
    jsr BossToward
    sta td_npc_dir,x
    jsr BossStep
    bcc @r
    lda td_npc_dir,x        ; blocked: try the other axis
    eor #2
    jmp BossStep

; TowardLink from the boss's middle
BossToward:
    lda ObjX,x
    pha
    clc
    adc #8
    sta ObjX,x
    lda td_npc_y,x
    pha
    clc
    adc #8
    sta td_npc_y,x
    jsr TowardLink
    sta tmp4
    ldx td_npc_i
    pla
    sta td_npc_y,x
    pla
    sta ObjX,x
    lda tmp4
    rts

; What the original does once Link has woken Zelda (bank 5 $9BBA): top state 3 plays the
; Triforce scene and the credits.
EndCheck:
    lda ObjType,x
    cmp #$23
    bne @no
    lda RegionIndex
    cmp #5
    beq StartEnding
@no:
    rts
StartEnding:
    lda #3
    sta TopState
    lda #0
    sta $2001
    inc $0726
    rts

; X = slot: reappear on a clear spot picked from the frame counter (stays if it's blocked).
BossVanish:
    lda FrameCount
    asl a
    asl a
    adc FrameCount          ; * 5
    and #$70
    clc
    adc #48
    sta tmp2
    lda FrameCount
    lsr a
    lsr a
    and #7
    tay
    lda BossRows,y
    sta tmp3
    jsr BossFits
    bcs :+
    lda tmp2
    sta ObjX,x
    lda tmp3
    sta td_npc_y,x
:   rts

; X = slot: the first clear 32x32 spot, from the middle of the hall's east side outward.
BossPlace:
    lda #0
    sta tmp4
@row:
    ldy tmp4
    lda BossRows,y
    beq @none
    sta tmp3
    lda #ROOM_W_PX - 40
    sta tmp2
@col:
    jsr BossFits
    bcc @put
    lda tmp2
    sec
    sbc #16
    sta tmp2
    cmp #64
    bcs @col
    inc tmp4
    bne @row
@none:
    lda #ROOM_W_PX - 40     ; nowhere clear: the old spot
    sta tmp2
    lda #80
    sta tmp3
@put:
    ldx td_npc_i
    lda tmp2
    sta ObjX,x
    lda tmp3
    sta td_npc_y,x
    rts
BossRows: .byte 80, 64, 96, 48, 112, 32, 128, 16, 0

; One pixel in direction A for a 32x32 body. C=1 if blocked.
BossStep:
    tay
    lda ObjX,x
    clc
    adc DirDX,y
    cmp #ROOM_W_PX - 15
    bcs @no
    sta tmp2
    lda td_npc_y,x
    clc
    adc DirDY,y
    cmp #ROOM_H_PX - 15
    bcs @no
    sta tmp3
    jsr BossFits
    bcs @no
    ldx td_npc_i
    lda tmp2
    sta ObjX,x
    lda tmp3
    sta td_npc_y,x
    clc
    rts
@no:
    ldx td_npc_i
    sec
    rts

; tmp2, tmp3 = x, y of a 32x32 body: C=1 if any corner is blocked.
BossFits:
    ldy tmp3
    lda tmp2
    jsr HitboxAt
    bcs @no
    ldy tmp3
    lda tmp2
    clc
    adc #16
    jsr HitboxAt
    bcs @no
    lda tmp3
    clc
    adc #16
    tay
    lda tmp2
    jsr HitboxAt
    bcs @no
    lda tmp3
    clc
    adc #16
    tay
    lda tmp2
    clc
    adc #16
    jsr HitboxAt
@no:
    ldx td_npc_i
    rts

; X = slot: eight 8x16 sprites; the right half mirrors the left. Frame 1 while winding up
; and every other 16 frames while walking.
BossDraw:
    ldy td_en_look,x
    lda BossTile,y
    sta tmp1
    lda BossPal,y
    sta tmp2
    lda td_en_hit,x         ; flash while hurt
    and #2
    beq :+
    lda tmp2
    eor #1
    sta tmp2
:   lda td_en_st,x
    bne @f1
    lda FrameCount
    and #16
    beq @f0
@f1:
    lda tmp1
    clc
    adc #8
    sta tmp1
@f0:
    lda tmp2
    ora #$40
    sta bx0                 ; mirrored half
    lda td_npc_y,x
    clc
    adc #PF_Y - 1
    sta tmp0
    lda ObjX,x
    sta tmp4
    jsr @row
    lda tmp0
    clc
    adc #16
    sta tmp0
    lda tmp1
    clc
    adc #4
    sta tmp1
    jsr @row
    ldx td_npc_i
    rts
@row:
    lda tmp1
    ldy tmp4
    ldx tmp2
    jsr PutSprite
    lda tmp4
    clc
    adc #8
    tay
    lda tmp1
    clc
    adc #2
    ldx tmp2
    jsr PutSprite
    lda tmp4
    clc
    adc #16
    tay
    lda tmp1
    clc
    adc #2
    ldx bx0
    jsr PutSprite
    lda tmp4
    clc
    adc #24
    tay
    lda tmp1
    ldx bx0
    jmp PutSprite
