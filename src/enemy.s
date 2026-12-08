; Enemies for the top-down engine (every region but towns).
; The original spawner fills the object slots and sets each enemy's hit points from the
; region's tables ($C2,x). The numbers stay the original's: sword damage ($E66C by attack
; level), contact damage (the fixed bank's own routine at $E2EF, by the enemy's damage class
; and Link's life level) and XP ($DDC0/$DDDC by the enemy's XP class). Movement is new: a
; generic top-down behaviour per enemy, chosen from its hit points for now.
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

EN_PAL      = 3
MS_SLIME    = 15
MS_BRUTE    = 17
MS_PUFF     = 19
KIND_NONE   = 0
KIND_SLIME  = 1
KIND_BRUTE  = 2
HIT_TIME    = 16        ; flash / no-repeat-hit frames after a sword hit
DEAD_TIME   = 16
KB_TIME     = 8

; box scratch (zero page, free while the engine runs)
bx0 = $09
bx1 = $0A
by0 = $0B
by1 = $0D

.segment "BANK8"

; ---------------------------------------------------------------- spawning
; After the spawner ran for the room: drop objects with no top-down behaviour yet and give
; the rest a free spot.
EnemyPlace:
    ldx #5
@l: stx td_npc_i
    lda #0
    sta td_en_hit,x
    sta td_en_dead,x
    lda ObjActive,x
    beq @next
    jsr Kind
    bne :+
    lda #0                  ; not handled yet (spawners, items, ...)
    sta ObjActive,x
    beq @next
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
@next:
    ldx td_npc_i
    dex
    bpl @l
    rts

; X = slot -> A = kind (Z set for none). Keeps X.
Kind:
    lda ObjHP,x
    beq @none
    cmp #4
    bcc @slime
    lda #KIND_BRUTE
    rts
@slime:
    lda #KIND_SLIME
    rts
@none:
    lda #KIND_NONE
    rts

; ---------------------------------------------------------------- per frame
EnemyUpdate:
    ldx #5
@l: stx td_npc_i
    lda ObjActive,x
    beq @next
    lda td_en_dead,x
    beq :+
    dec td_en_dead,x
    bne @next
    lda #0                  ; puff finished
    sta ObjActive,x
    beq @next
:   lda td_en_hit,x
    beq :+
    dec td_en_hit,x
:   jsr Kind
    cmp #KIND_SLIME
    bne :+
    jsr SlimeAI
    jmp @hits
:   jsr BruteAI
@hits:
    ldx td_npc_i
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
    rts

; Brute: walks steadily, turns toward Link now and then, turns away from walls.
BruteAI:
    dec td_npc_t,x
    bne @move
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
    lda FrameCount
    and #$1F
    ora #$20
    sta td_npc_t,x
@move:
    lda FrameCount
    and #3
    beq @r                  ; 3 px every 4 frames
    lda td_npc_dir,x
    jsr Step
    bcs Turn
@r: rts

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

; ---------------------------------------------------------------- combat
; Enemy X's body: bx0..bx1, by0..by1
EnemyBox:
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
SwX0:   .byte 6, 7, <-12, 14
SwX1:   .byte 18, 19, 2, 28
SwY0:   .byte 12, <-13, 4, 4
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
    adc #3
    pha
    adc #10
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

; Every play frame after the enemies moved: Link's knockback and the game-over check (port of
; $D3CC: life ran out and the hit's invincibility has worn off). C=1: stop this frame.
LinkDead    = $0494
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
EnemyDraw:
    ldx #5
@l: stx td_npc_i
    lda ObjActive,x
    beq @next
    lda td_npc_y,x
    clc
    adc #PF_Y - 1
    sta tmp0
    lda td_en_dead,x
    beq :+
    lda #MS_PUFF * 4
    ldx #EN_PAL
    jmp @put
:   jsr Kind
    cmp #KIND_SLIME
    bne @brute
    lda td_npc_dir,x        ; hopping: squashed frame
    bmi :+
    lda #(MS_SLIME + 1) * 4
    bne @pal
:   lda #MS_SLIME * 4
    bne @pal
@brute:
    lda FrameCount
    lsr a
    lsr a
    lsr a
    and #1
    clc
    adc #MS_BRUTE
    asl a
    asl a
@pal:
    pha
    lda td_en_hit,x         ; flash while hurt
    and #2
    lsr a
    eor #EN_PAL
    tax
    pla
@put:
    sta tmp1
    stx tmp4
    ldx td_npc_i
    ldy ObjX,x
    ldx tmp4
    jsr PutSprite
    ldx td_npc_i
    lda ObjX,x
    clc
    adc #8
    tay
    lda tmp1
    clc
    adc #2
    ldx tmp4
    jsr PutSprite
@next:
    ldx td_npc_i
    dex
    bmi :+
    jmp @l
:   rts
