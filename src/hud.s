; HUD and status upkeep for the top-down engine.
; The side-view play mode ($D3CC) did this every frame; the top-down engine replaces that mode,
; so the same work is done here: magic/life refills (healing ladies set $070C/$070D), XP
; counting, spell casting with Select (bank 0 $8DC3) and redrawing the HUD rows when they
; change (bank 0 $968D, through the PPU buffer into nametable 0).
.include "z2.inc"
.include "td.inc"

Refill      = $070C     ; ,x  0 magic, 1 life: refill steps left
Containers  = $0783     ; ,x
Meter       = $0773     ; ,x  0 magic, 1 life (32 per container)
HudDirty    = $074F
XpGainHi    = $0755
XpGainLo    = $0756
XpHi        = $0775
XpLo        = $0776
XpDrain     = $05E8
SndCur      = $07FB
SndReq      = $EF

ORIG_CAST   = $8DC3     ; bank 0
ORIG_HUD    = $968D     ; bank 0

.segment "BANK8"

HudFrame:
    ; ---- refills: magic on even frames, life on odd (as $D3EF)
    lda FrameCount
    and #1
    tax
    lda Refill,x
    beq @xp
    dec Refill,x
    lda Containers,x
    asl a
    asl a
    asl a
    asl a
    asl a
    sec
    sbc #1
    sta tmp0
    lda Meter,x
    clc
    adc #2
    bcs @full
    cmp tmp0
    bcc @set
@full:
    lda #0
    sta Refill,x
    lda tmp0
@set:
    sta Meter,x
    lda HudDirty
    ora RefillDirty,x
    sta HudDirty
    jsr Chime
    ; ---- XP gained: count it in, 10 at a time while 10 or more are left (as $D433)
@xp:
    lda XpGainLo
    ora XpGainHi
    beq @drain
    ldy #10
    lda XpGainLo
    ldx XpGainHi
    bne :+
    cmp #10
    bcs :+
    ldy #1
:   sty tmp0
    sec
    sbc tmp0
    sta XpGainLo
    bcs :+
    dec XpGainHi
:   lda XpLo
    clc
    adc tmp0
    sta XpLo
    lda XpHi
    adc #0
    sta XpHi
    jsr Chime
    jmp @xpdirty
@drain:                     ; XP being drained (as $D477)
    lda XpDrain
    beq @orig
    dec XpDrain
    lda XpLo
    ora XpHi
    beq @orig
    lda XpLo
    sec
    sbc #1
    sta XpLo
    lda XpHi
    sbc #0
    sta XpHi
    jsr Chime
@xpdirty:
    lda HudDirty
    ora #$40
    sta HudDirty
    ; ---- original bank 0 routines
@orig:
    lda #<ORIG_CAST
    ldx #>ORIG_CAST
    jsr Bank0
    lda #<ORIG_HUD
    ldx #>ORIG_HUD
Bank0:
    sta td_far
    stx td_far+1
    jmp FarCall0

Chime:
    lda SndCur
    cmp #$10
    beq :+
    lda #$10
    sta SndReq
:   rts

RefillDirty: .byte $80, $40
