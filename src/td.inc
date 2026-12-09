; Shared constants, variables and routine names of the top-down engine (bank 8).
PF_Y        = 48        ; playfield top on screen, pixels
PF_ROWS     = 12
ROOM_W_PX   = 240       ; max Link x inside a room
ROOM_H_PX   = 176       ; max Link y
ATK_TIME    = 14
Invincible  = $050C     ; Link's invincibility frames (set by $E2EF, counted down by the NMI)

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
td_far      = $7A14     ; 2 bytes: target for FarCall
td_col      = $7A16
td_dialog   = $7A17     ; 1 while an original dialogue box is open
td_npc_i    = $7A18
td_ntbase   = $7A19
td_interior = $7A1A     ; 1 inside a house (entered through a door)
td_ret_ok   = $7A1B     ; 1 while td_ret_* hold where to put Link back after a house
td_ret_room = $7A1C
td_ret_px   = $7A1D
td_ret_py   = $7A1E
td_ret_area = $7A1F
td_npc_y    = $7A20     ; 6 bytes each, indexed by object slot 0-5
td_npc_dir  = $7A26     ; 0 idle, 1 right, $FF left
td_npc_t    = $7A2C
td_npc_face = $7A32     ; last walking direction (for drawing)
td_scroll   = $7A38     ; 1 while scrolling to the next room
td_sdir     = $7A39     ; 0 east, 1 west
td_scol     = $7A3A     ; columns streamed so far
td_sync     = $7A3B     ; columns still to copy into the hidden nametable
td_snt      = $7A3C     ; nametable being streamed into ($20/$24)
td_sx       = $7A3D     ; playfield scroll x
td_nt       = $7A3E     ; nametable the playfield shows (0/1)
td_bufn     = $7A3F     ; bytes queued in td_buf
td_attr     = $7A40     ; 64-byte attribute buffer
td_buf      = $7A80     ; 96 bytes: PPU writes for the next NMI
td_en_hit   = $7AE0     ; 6: frames an enemy flashes after a sword hit
td_en_dead  = $7AE6     ; 6: frames of an enemy's defeat puff
td_kb       = $7AEC     ; frames Link is still being knocked back
td_kbdir    = $7AED     ; direction of the knockback
td_locked   = $7AF0     ; 1: this room's door leads somewhere but is shut in the original
td_dooropen = $7AF1     ; frames a shut door stays open (a townsperson just went in)
td_house    = $7AF2     ; 1 in a one-room house (areas $1C-$23): every edge leads out
td_npc_look = $7AF3     ; 6: townsperson's design (tools/people.py)
td_opening  = $7AF9     ; 1 while a palace door is sliding open
td_crys     = $7AFA     ; the room's crystal statue: $14 empty, $15 crystal placed, 0 none
td_crys_i   = $7AFB     ; its enemy-list index ($BC,x)
; enemies: WRAM $7FC0-$7FE6 is unused by the original (checked in every test run so far)
td_en_kind  = $7FC0     ; 6: behaviour (tools/enemies.py KINDS)
td_en_look  = $7FC6     ; 6: design
td_en_st    = $7FCC     ; 6: behaviour state (shooter wind-up, spider phase, burrower hidden)
NPROJ       = 3
td_pr_x     = $7FD2     ; projectiles: 3 each
td_pr_y     = $7FD5
td_pr_dx    = $7FD8
td_pr_dy    = $7FDB
td_pr_k     = $7FDE     ; 0 free, else kind + 1
td_pr_src   = $7FE1     ; slot of the enemy that threw it (its damage class)
td_pr_t     = $7FE4     ; frames to live
td_en_drop  = $7FE7     ; 6: item the enemy leaves when its puff ends (original item id, 0 none)
td_elev     = $7FED     ; 1: leaving by stairs (Link arrives beside the stairs)
NITEMS      = 4
td_items    = $7FEE     ; 4 x (page, x, y, item): the area's placed items ($FF = none)
td_map      = $7B00     ; 192 bytes: current room metatiles
td_hud      = $7BC0     ; 64 bytes: HUD rows 2-3 as the original drew them

; zero-page scratch (free while a mode handler runs)
ptr         = $00       ; 2 bytes
tmp0        = $02
tmp1        = $03
tmp2        = $04
tmp3        = $05
tmp4        = $06

OamNext     = $7A10

; original routines
DoorDepth   = $075B     ; houses entered (the original's counter)
ReturnPage  = $075C     ; >= 4 when the area is being re-entered from a house
DoorTable   = $8817     ; region bank: area*4 + page -> (dest area << 2) | dest page, 0 = none
FIRST_HOUSE = $1C       ; town areas >= this are house interiors
FIRST_CELLAR = $24      ; $24-$2F: wise men's rooms (reached through $30-$3A)
FIRST_HALL  = $30       ; $30-$3A: wise men's houses (two rooms)
META_DOOR   = 8
ObjLeading  = $05B7     ; ,x  2: the townsperson is leading Link to her house (set by the
                        ;     original dialogue script, $9A50)
ORIG_SPAWN  = $D62F     ; spawn object for page $00, column $01 into slot $10 (needs region bank;
                        ; $D625 would first load $00/$01 from the camera)

; routines shared between source files
.global ReadRegion, IsSolid, PutSprite, DrawRoom, LoadRoom, FarCall
.global ComputeAttr, DrawAll, DrawLink
.global HudFrame, FarCall0
.global Split, StartScroll, ScrollStep, SyncStep, FlushQueue
.global NpcSpawnRoom, NpcUpdate, NpcDraw, NpcTryTalk
.global MtTL, MtTR, MtBL, MtBR, MtPal, MtSolid, Palettes, PalChr
.global FigureDesign, DesignTile, DesignPal, FIGURES
.global EnKind, EnLook, EnProj, PEnKind, PEnLook, PEnProj, LookTileP, QEnKind, QEnLook, QEnProj, LookTileQ, GEnKind, GEnLook, GEnProj, LookTileG, EEnKind, EEnLook, EEnProj, BossTile, BossPal, BossProj, BossMove, BOSS_HELMETHEAD, LOOK_KNIGHT, LookTile, LookPal, LookFrames, ProjTile
.global EN_TYPES, LOOK_PUFF, LOOK_SLIME, LOOK_GOBLIN, PROJ_AXE1, PROJ_SPEAR_H, ITEM_JAR, ITEM_BAG
.global EnemyPlace, EnemyUpdate, EnemyDraw, HitboxAt, LinkHurtStep, LavaCheck, KbMove
.global CaptureItems, PalaceRoom, PlaceItems, ItemTaken, PalaceStep, SwordBlocks
.global StairsArrive, EdgeRow, SetMeta, TileAt, ExitArea, CrystalFind, CrystalDraw
.global ITEM_KEY, ITEM_CRYSTAL, ITEM_CANDLE, ITEM_FAIRY, ITEM_TREASURE
