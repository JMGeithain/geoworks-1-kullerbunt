; SPDX-License-Identifier: Apache-2.0
; Copyright 2026 Johannes Möller, Syhra
; Kullerbunt fuer GeoWorks 1.* (Ensemble 1.2 / GeoWorks 1.28), 8086.
;
; Spiel: Mit dem Pad "Hopsa" haelt man die Kugel "Kuller" in der Luft und raeumt
; bunte Steine ab. Das Pad folgt der Maus oder den Pfeiltasten.
;
; Aufbau:
;  * Alles richtet sich nach der Fenstergroesse. layout rechnet Himmel, Huegel,
;    Steingroesse und Pad neu aus, sobald das Fenster eine andere Groesse hat.
;    Danach wartet das Spiel, bis die Groesse SETTLE Schritte lang gleich
;    bleibt; erst dann bauen sich die Steine auf (step_build).
;  * Ein Level hat immer 14 Spalten; die Steine werden so breit, dass sie das
;    Fenster ausfuellen. Sie werden aus Rechtecken gezeichnet (put_brick), nicht
;    aus fertigen Bildern, und passen deshalb in jeder Groesse.
;  * Koordinaten sind Pixel ab der linken oberen Fensterecke, bei grossen
;    Fenstern (ab 1240 x 760) Doppelpixel (scale = 2). Bewegliches rechnet in
;    1/16 Pixel.
;  * step rechnet 1/36 s weiter; render_all setzt nur geaenderte Rechtecke im
;    Speicher neu zusammen (Himmel, Figuren, Steine, Pad, Kugeln) und zeichnet
;    jedes mit einem GrDrawBitmap. Deshalb flackert nichts.
;
; Zeit: Der BIOS-Zaehler (18,2 Hz) gibt den Takt, je Zaehlung zwei Schritte. Das
; Spiel laeuft also auf jedem Rechner gleich schnell; langsame lassen Bilder aus.
;
; Geruest (Info-Dialog, Tick, Zeichnen der Teilbilder, Ton) aus Kugeldrache 1.0.
%include "lib_geos.inc"
%include "artdef.inc"
%include "levdef.inc"
%define PROCESS_CLASS 0x40
%define FONT_UI  0x0202             ; Berkeley
; Die festen Groessen stehen bewusst am Anfang: HUD-Leiste, groesstes
; Teilbild und groesstes Spielfeld begrenzen alle Puffer im Arbeitsblock.
%define HUDH 22                     ; Leiste oben
%define MAXR 96                     ; groesstes Teilbild
%define PNW 316                     ; Tafel
%define PNH 92
%define MAXW 2000                   ; groesstes Spielfeld (Pixel)
%define MAXH 1190
%define O_COMP 0                    ; ein Byte je Pixel
%define O_BMP  MAXR*MAXR            ; Bitmap-Kopf und 4-Bit-Zeilen, bis 2fach
%define O_SKY  O_BMP+6+MAXR*MAXR*2  ; je Zeile zwei Farben (gerade, ungerade x)
%define O_HILL O_SKY+(MAXH+10)*2    ; je Spalte zwei Worte: Huegel, Wiese
%define BLKSIZE O_HILL+(MAXW+100)*4
%define TRANSP 13

; Ein Level ist immer 14 Spalten breit und hoechstens 9 Reihen hoch; die
; Steinbreite ergibt sich erst aus der Fensterbreite (layout).
%define COLS 14
%define MAXROWS 9
%define NC   COLS*MAXROWS
%define SETTLE 9                    ; so lange muss die Groesse gleich bleiben
%define FULLG 6                     ; Stein ist ganz gewachsen
%define BR   6                      ; halbe Kugel
%define PADH 14                     ; Hoehe des Pads
%define PADY 48                     ; Pad ueber dem unteren Rand

; Spielzustand
; Der Spielzustand (mode) ist eine kleine Zustandsmaschine.
%define M_TITLE 0
%define M_READY 1                   ; Kugel liegt auf dem Pad
%define M_PLAY  2
%define M_PAUSE 3
%define M_CLEAR 4                   ; Level geschafft
%define M_OVER  5

; Steine: 1-7 Farbe, 8 Silber (zwei Treffer), 9 Geschenk
%define K_SILV 8
%define K_GIFT 9

; Geschenke
%define I_WIDE  0
%define I_MULTI 1
%define I_SNAIL 2
%define I_HEART 3
%define I_STAR  4

; Kugel
; Eine Kugel ist ein fester 16-Byte-Satz.
%define B_X    0                    ; Mitte, 1/16 Pixel
%define B_Y    2
%define B_VX   4                    ; je Teilschritt, Laenge 48 = 3 Pixel
%define B_VY   6
%define B_ST   8                    ; 0 frei 1 fliegt 2 liegt auf dem Pad
%define B_SPR  9
%define B_OX   10                   ; so steht sie auf dem Bildschirm (Pixel)
%define B_OY   12
%define B_OSPR 14
%define BSIZE  16
%define MAXB   6
%define NOX    0x8000

; Figur (slot)
; Figuren (slots) haben alle denselben 32-Byte-Satz: Art, Zustand, Ort und
; Tempo in 1/16 Pixel, Bildnummer, Spiegelung und Farbtabelle.
%define A_TYPE 0
%define A_ST   1
%define A_X    2                    ; 1/16 Pixel
%define A_Y    4
%define A_VX   6
%define A_VY   8
%define A_T    10                   ; Zaehler
%define A_SPR  12                   ; Bild, 0xff = unsichtbar
%define A_MIR  13                   ; gespiegelt
%define A_MAP  14                   ; Farbtabelle
%define A_CLIP 16                   ; darunter unsichtbar
%define A_P    18
%define A_Q    20
%define A_OSPR 22                   ; so steht sie auf dem Bildschirm
%define A_OMIR 23
%define A_OX   24
%define A_OY   26
%define A_OW   28                   ; 0 = nicht zu sehen
%define A_OH   30
%define ASIZE  32
%define NOSPR  0xff

; Die T_-Arten sind Indizes in die handlers-Tabelle am Dateiende: jede Figur
; bekommt pro Schritt ihren Handler aufgerufen.
%define T_STAT  1
%define T_CLOUD 2
%define T_TWK   3
%define T_FLOW  4
%define T_FLY   5
%define T_SHARD 6
%define T_POFF  7
%define T_ITEM  8
%define T_LOGO  9

; Plaetze der Figuren, von hinten nach vorn
; Die Plaetze sind von hinten nach vorn sortiert: erst Himmelskoerper,
; Wolken, Sterne, Blumen und Fliegen hinter den Steinen, ab S_FG die
%define S_SUN   0
%define S_CLOUD 1
%define S_TWK   4
%define S_FLOW  10
%define S_FLY   18
%define S_FG    20                  ; ab hier vor den Steinen
%define S_EFF   20
%define S_ITEM  44
%define S_LOGO  49
%define NS      S_LOGO+NLOGO
%define SLOT(n) (slots+(n)*ASIZE)

; Vier einzelne Schiebebefehle statt eines Schiebezaehlers: der 8086 kennt
; kein Schieben um mehr als 1 ohne CL, und so bleibt CL frei.
%macro SHR4 1
 shr %1,1
 shr %1,1
 shr %1,1
 shr %1,1
%endmacro
%macro SAR4 1
 sar %1,1
 sar %1,1
 sar %1,1
 sar %1,1
%endmacro
%macro SHL4 1
 shl %1,1
 shl %1,1
 shl %1,1
 shl %1,1
%endmacro

; Prozessdaten, wie in der SDK-Vorlage / Sokoban
; Prozessdaten liegen an festen Offsets im Prozessblock (SDK-Vorlage).
%define V_WIN     0xAE
%define V_ODS     0xC0
%define V_OSI     0xC2
%define VIS_CLASS 0x100
%define V_FW   0xC4
%define V_FH   0xC6
%define V_WTAB 0xC8
%define V_INFO 0xCA
%define UI_RES   3
%define D_PRIM   0x24               ; Hauptfenster (GenPrimary)
%define D_DLG    0xac               ; Info-Dialog
%define FONT_BERK 0x0202
%define C_DLG    7
%define VIS_RES   11
%define VIS_CHUNK 0x22
%define MSG_TICK  0x0c30

; Methoden der Ansicht kommen mit DS auf die Oberflaeche herein.
%macro VIS_ENTER 0
 mov [es:V_ODS],ds
 mov [es:V_OSI],si
 push es
 pop ds
%endmacro

; Reihenfolge und Zahl der Methoden wie in der Vorlage (tools/pack_geo.py)
G1_METHOD 0x0a01, app_open
G1_METHOD 0x0a03, app_close
G1_METHOD 0x0004, meta_attach
G1_METHOD 0x0057, view_closed
G1_METHOD 0x0049, info_exposed
G1_METHOD 0x007b, info_kbd
G1_METHOD 0x0c03, info_menu
G1_METHOD 0x0c04, info_ok
G1_METHOD MSG_TICK, tick
G1_METHOD 0x0005, meta_detach
; Die Klassentabelle meldet der Oberflaeche, welche Nachrichten diese
; Ansicht selbst beantwortet: Zeichnen, Tastatur, Maus, Menuepunkte.
vis_class_table:
 db 'G1VISCLS'
 dw 13
 dw 0x2071,0x0049,0x007b,0x00c3,0x0057,0x007a
 dw 0x0c10,0x0c11,0x0c12,0x0c13
 dw 0x0c20,0x0c21,0x0c22
 dw vis_draw,vis_exposed,vis_kbd_char,vis_start_select,vis_closed,vis_ptr
 dw m_sound,m_slower,m_faster,m_clear
 dw m_new,m_pause,m_full

; Start des Prozesses: Fenster als geschlossen markieren und an die
; Oberklasse weitergeben.
app_open:
 push es
 pop ds
 mov word [V_WIN],0
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; The application ends: stop the tick loop before its window goes away. A tick
; that draws while GEOS closes the window ends in "bad handle passed to
; system" (seen in GeoWorks 1.28).
; Abmelden (z.
meta_detach:
 mov word [es:V_WIN],0
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; Schliessen wie meta_detach, nur ohne Weitergabe an die Oberklasse; CX=0
; meldet der Oberflaeche, dass nichts zurueckgehalten wird..
app_close:
 mov word [es:V_WIN],0
 xor cx,cx
 retf

meta_attach:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; Die Ansicht wurde geschlossen.
view_closed:
 cmp word [V_INFO],0
 je .main
 mov word [V_INFO],0
 jmp .super
.main:
 mov word [V_WIN],0
.super:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; ---------------------------------------------------------------- info dialog
; Unveraendert aus Wichtelwurf 1.0 (BeispielApp 2.4).
; Menuepunkt Info: Dialog als offen merken und per Nachricht an das
; Oberflaechen-Objekt oeffnen lassen, statt ihn selbst zu zeichnen.
info_menu:
 mov word [V_INFO],1
 mov ax,0x4197                    ; MSG_GEN_INTERACTION_INITIATE
 mov si,D_DLG
 call info_ui_call
 retf

info_ok:
 retf

; Tastatur im Info-Dialog: nur ESC schliesst ihn selbst, alles andere geht
; unveraendert an die Oberflaeche weiter (z.
info_kbd:
 test dl,0x81
 jnz .pass
 cmp cl,0x1b                      ; ESC
 jne .pass
 cmp word [V_INFO],1
 jne .pass
 mov ax,0x419a                    ; MSG_GEN_INTERACTION_DISMISS
 mov si,D_DLG
 call info_ui_call
 retf
.pass:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; Gemeinsamer Weg fuer Nachrichten an Oberflaechen-Objekte: Handle der
; Oberflaechen-Ressource holen und die Nachricht mit ObjMessage senden.
info_ui_call:
 push bx
 push di
 push ax
 mov bx,UI_RES
 KCALL 150                        ; GeodeGetResourceHandle
 pop ax
 mov di,0x80c0
 KCALL 169                        ; ObjMessage (call)
 pop di
 pop bx
 ret

; Der Info-Dialog muss neu gezeichnet werden: eigenen Grafikzustand anlegen,
; Update beginnen, malen und den Zustand wieder freigeben.
info_exposed:
 mov di,cx
 KCALL 211                        ; GrCreateState
 KCALL 446                        ; GrBeginUpdate
 call info_bounds
 call info_paint
 KCALL 447                        ; GrEndUpdate
 KCALL 212                        ; GrDestroyState
 retf

; Fenstergrenzen des Dialogs holen und daraus die Zeichenflaeche ableiten.
info_bounds:
 push di
 KCALL 440                        ; GrGetWinBounds
 pop di
 push ax
 push bx
 push cx
 push dx
 mov si,ax
 or si,bx
 jz .not
 mov dx,ax
 xor cx,cx
 xor ax,ax
 push di
 KCALL 310                        ; GrApplyTranslation
 pop di
.not:
 pop dx
 pop cx
 pop bx
 pop ax
 sub cx,ax
 sub dx,bx
 inc cx
 inc dx
 mov [V_FW],cx
 mov [V_FH],dx
 ret

; Info-Dialog malen: erst die graue Flaeche fuellen, dann Logo und die
; Zeilen aus info_tab.
info_paint:
 mov al,C_DLG
 push di
 xor ah,ah
 KCALL 355                        ; GrSetAreaColor
 pop di
 xor ax,ax
 xor bx,bx
 mov cx,[V_FW]
 mov dx,[V_FH]
 push di
 KCALL 336                        ; GrFillRect
 pop di
 mov al,0
 push di
 xor ah,ah
 KCALL 359                        ; GrSetTextColor
 pop di
 mov si,info_tab
.l:
 mov al,[cs:si]
 or al,al
 jz .d
 mov bx,[cs:si+1]
 add si,3
 cmp al,1
 je .logo
 xor ah,ah
 push si
 push bx
 call info_font
 pop bx
 pop si
 call info_center
.skip:
 mov al,[cs:si]
 inc si
 or al,al
 jnz .skip
 jmp .l
.logo:
 push si
 mov ax,[V_FW]
 sub ax,72
 sar ax,1
 push di
 push ds
 push cs
 pop ds
 mov si,logo_bmp
 xor dx,dx
 xor cx,cx
 KCALL 326                        ; GrDrawBitmap
 pop ds
 pop di
 pop si
 jmp .l
.d:
 ret

info_font:
 push di
 mov bx,bw10
 cmp ax,12
 jb .t
 mov bx,bw12
.t:
 mov [V_WTAB],bx
 mov dx,ax
 mov cx,FONT_BERK
 xor ah,ah
 KCALL 366                        ; GrSetFont
 pop di
 push di
 xor al,al
 mov ah,0xff
 KCALL 362                        ; GrSetTextStyle
 pop di
 ret

info_center:
 push bx
 xor dx,dx
 push si
.w:
 mov al,[cs:si]
 or al,al
 jz .e
 inc si
 sub al,0x20
 jb .w
 xor ah,ah
 mov bx,ax
 add bx,[V_WTAB]
 mov al,[cs:bx]
 add dx,ax
 jmp .w
.e:
 pop si
 pop bx
 mov ax,[V_FW]
 sub ax,dx
 sar ax,1
 jns .x
 xor ax,ax
.x:
 push di
 push si
 push ds
 push cs
 pop ds
 xor cx,cx
 KCALL 330                        ; GrDrawText
 pop ds
 pop si
 pop di
 ret

; Groesse, y, Text (GEOS-Zeichen: 0x8A ae, 0x9A oe, 0x9F ue, 0xA7 sz)
%macro INFO 3+
 db %1
 dw %2
 db %3,0
%endmacro
; Die Zeilen des Info-Fensters als Tabelle: Schriftgroesse, Abstand zur
; vorigen Zeile und Text.
info_tab:
 INFO 12,6,'Kullerbunt'
 INFO 12,24,'Version 1.1'
 db 1
 dw 46
 INFO 10,126,'Halte Kuller mit dem Pad in der Luft'
 INFO 10,140,'und r',0x8A,'ume alle bunten Steine ab!'
 INFO 10,154,'Eigener Code, eigene Figuren, Grafik'
 INFO 10,168,'in 8086-Assembler f',0x9F,'r GeoWorks 1.*'
 INFO 12,190,'2026 ',0xA9,' by M',0x9A,'llerjaner'
 INFO 12,208,'Johannes M',0x9A,'ller, Syhra'
 INFO 10,228,'Apache-Lizenz 2.0'
 INFO 10,242,'Build: 20261223-KUBU2'
 db 0

; ---------------------------------------------------------------- Menues
; Sie aendern nur den Zustand; gezeichnet wird beim naechsten Tick.
; Menue Neu: nur wenn das Spiel schon angelegt ist, sonst wuerde ein
; Neustart vor dem ersten Zeichnen mit unbekannter Groesse rechnen..
m_new:
 VIS_ENTER
 cmp byte [cs:inited],0
 je .r
 call new_game
.r:
 jmp vis_ret
; Menue Pause schaltet denselben Zustand um wie die Taste P; die eigentliche
; Logik steht einmal in toggle_pause..
m_pause:
 VIS_ENTER
 call toggle_pause
 jmp vis_ret
m_full:                              ; Vollbild: Fenster maximieren
 VIS_ENTER
 call maximize
 jmp vis_ret
m_sound:
 VIS_ENTER
 call toggle_sound
 jmp vis_ret
; Tempo eine Stufe langsamer, aber nicht unter die langsamste Stufe.
m_slower:
 VIS_ENTER
 mov al,[cs:tempo]
 or al,al
 jz .set
 dec al
.set:
 call set_tempo
 jmp vis_ret
; Tempo eine Stufe schneller, gedeckelt auf die schnellste Stufe.
m_faster:
 VIS_ENTER
 mov al,[cs:tempo]
 cmp al,2
 jae .set
 inc al
.set:
 call set_tempo
 jmp vis_ret
; Rekord loeschen verlangt zweimaliges Waehlen innerhalb der Frist suret,
; damit ein Fehlklick den Rekord nicht vernichtet.
m_clear:                             ; Rekord loeschen: zweimal waehlen
 VIS_ENTER
 cmp word [cs:suret],0
 jne .do
 mov word [cs:suret],360
 mov si,t_sure
 call message
 jmp .r
.do:
 mov word [cs:suret],0
 mov word [cs:record],0
 call save_game
 mov si,t_cleared
 call message
.r:
 jmp vis_ret

; AL ist die Tempstufe.
set_tempo:                           ; AL = 0 gemuetlich, 1 normal, 2 flott
 mov [cs:tempo],al
 xor ah,ah
 shl ax,1
 mov bx,ax
 mov si,[cs:tempotab+bx]
 call message
 jmp save_game

; Ton an/aus umschalten.
toggle_sound:
 xor byte [cs:soundon],1
 call sound_off
 mov si,t_son
 cmp byte [cs:soundon],0
 jne .m
 mov si,t_soff
.m:
 call message
 jmp save_game

; Pause nur aus Zustaenden heraus, in denen gespielt wird oder die Kugel
; bereitliegt.
toggle_pause:
 mov al,[cs:mode]
 cmp al,M_PAUSE
 je .go
 cmp al,M_READY
 je .do
 cmp al,M_PLAY
 jne .r
.do:
 mov [cs:oldmode],al
 mov byte [cs:mode],M_PAUSE
 mov al,1
 call set_panel
 jmp sound_off
.go:
 mov al,[cs:oldmode]
 mov [cs:mode],al
 mov al,0
 jmp set_panel
.r:
 ret

; AL = 1: Tafel zeigen, 0: wegnehmen (gezeichnet wird in render_all)
; Tafel (Mitte des Bildschirms) ein- oder ausblenden wollen.
set_panel:
 mov [cs:panelwant],al
 mov byte [cs:panelchg],1
 mov word [cs:overt],0
 ret

; MSG_GEN_DISPLAY_SET_MAXIMIZED an das Hauptfenster; dieselbe Nachricht wie
; "Maximieren" im Fenstermenue von MOTIF.GEO
; Fenster maximieren lassen: Nachricht an das Hauptfenster mit den Werten
; wie in MOTIF.GEO (siehe README).
maximize:
 push bp
 mov ax,0x41c2
 mov si,D_PRIM
 xor cx,cx
 mov dx,1                        ; VUM_NOW: sofort neu anordnen. Fehlt das, gilt
 xor bp,bp                       ; das Fenster als maximiert, bleibt aber klein
 call info_ui_call               ; und laesst sich nicht mehr verschieben
 pop bp
 ret

; SI = Text (mit 0 am Ende): kurz in der Leiste zeigen
; Kurze Mitteilung in der Leiste setzen: Textzeiger und Anzeigedauer merken
; und die Leiste als veraendert markieren.
message:
 mov [cs:msgptr],si
 mov word [cs:msgt],80
 or byte [cs:huddirty],8
 ret

; ---------------------------------------------------------------- Vis-Objekt
; Erstes Zeichnen der Ansicht: Fenster als offen merken, beim ersten Mal das
; Spiel anlegen, Groesse uebernehmen und alles neu malen.
vis_draw:
 VIS_ENTER
 mov word [V_WIN],1
 mov di,bp
 cmp byte [cs:inited],0
 jne .paint
 push di
 call init_game
 pop di
 cmp byte [cs:inited],0
 je .nomem
.paint:
 call win_bounds
 call layout
 call paint_all
 cmp byte [cs:running],0
 jne .r
 mov byte [cs:running],1
 call post_tick
.r:
 jmp vis_ret
.nomem:                                 ; kein Speicher fuer die Bilder
 mov al,8
 call set_area
 xor ax,ax
 xor bx,bx
 mov cx,4000
 mov dx,3000
 call fill_rect
 jmp vis_ret

; Ein Teil des Fensters wurde wieder sichtbar.
vis_exposed:
 VIS_ENTER
 mov word [V_WIN],1
 mov ax,0x0049
 jmp vis_super

; Fenster zu oder Symbol: der Tick muss anhalten (Zeichnen ohne Fenster ist
; ein schwerer Fehler) und der Lautsprecher schweigen.
; Ansicht geschlossen: Tick anhalten (V_WIN=0), Ton aus, Nachricht an die
; Oberklasse.
vis_closed:
 VIS_ENTER
 mov word [V_WIN],0
 call sound_off
 mov ax,0x0057
 jmp vis_super

; Rueckweg aller Ansichts-Methoden: DS:SI der Oberflaeche wiederher-
; stellen, die VIS_ENTER gerettet hatte, dann fern zurueckkehren..
vis_ret:
 mov si,[V_OSI]
 mov ds,[V_ODS]
 retf

; Nachricht unveraendert an die Oberklasse der Ansicht weitergeben.
vis_super:
 push ds
 pop es
 mov si,[V_OSI]
 mov ds,[V_ODS]
 mov di,VIS_CLASS
 KCALL 489
 retf

; Tasten: DL Bit 0 = losgelassen, Bit 7 = Umschalttaste. Die Pfeile wirken,
; solange sie gedrueckt sind (keydir); keyt haelt das Pad auch dann an, wenn das
; Loslassen einmal nicht gemeldet wird.
; Tastatur im Spiel: Pfeile bewegen das Pad, Leertaste/Klick startet, P
; pausiert, weitere Tasten stehen in der Hilfe.
vis_kbd_char:
 VIS_ENTER
 cmp byte [cs:inited],0
 je .pass
 cmp ch,0xff
 jne .ascii
 mov al,1
 cmp cl,0x92                     ; Pfeil rechts, links
 je .arrow
 neg al
 cmp cl,0x93
 je .arrow
 test dl,0x81
 jnz .pass
 cmp cl,0x0d                     ; Eingabe (GeoWorks 1.28 meldet FF0Dh)
 je .go
 jmp .pass
.arrow:
 test dl,1
 jnz .up
 mov cx,24                       ; Wiederholung laeuft: kurze Frist
 cmp [cs:keydir],al
 je .held
 mov cx,40                       ; erster Druck: bis die Wiederholung beginnt
.held:
 mov [cs:keydir],al
 mov [cs:keyt],cx
 mov byte [cs:mouse],0
 jmp .eaten
.up:
 cmp [cs:keydir],al
 jne .eaten
 mov byte [cs:keydir],0
 jmp .eaten
.ascii:
 test dl,0x81
 jnz .pass
 mov al,cl
 cmp al,' '
 je .go
 cmp al,13
 je .go
 or al,0x20
 cmp al,'n'
 je .new
 cmp al,'p'
 je .pause
 cmp al,'t'
 je .sound
 cmp al,'v'
 je .full
.pass:
 mov ax,0x007b
 jmp vis_super
.go:
 call go_on
 jmp .eaten
.new:
 call new_game
 jmp .eaten
.pause:
 call toggle_pause
 jmp .eaten
.full:
 call maximize
 jmp .eaten
.sound:
 call toggle_sound
.eaten:
 mov ax,0x8000
 jmp vis_ret

; Klick, Leertaste oder Eingabe
; Weiter geht es: je nach Zustand Level starten, Kugel abwerfen oder aus der
; Pause zurueck.
go_on:
 cmp byte [cs:laid],0
 je .r
 mov al,[cs:mode]
 cmp al,M_PAUSE
 je toggle_pause
 cmp al,M_READY
 je launch
 cmp al,M_TITLE
 je new_game
 cmp al,M_CLEAR
 je .clear
 cmp al,M_OVER
 jne .r
 cmp word [cs:overt],25          ; nicht aus Versehen weiterklicken
 jb .r
 jmp new_game
.clear:
 cmp byte [cs:panelwant],0
 je .r
 cmp word [cs:overt],20
 jb .r
 jmp next_level
.r:
 ret

; Linke Maustaste
; Mausklick ins Fenster: Pad an die Maus haengen, Klick als go_on werten
; (Start/Weiter) und der Oberflaeche melden, dass der Klick verbraucht ist.
vis_start_select:
 VIS_ENTER
 call mouse_at
 call go_on
 mov ax,0x8000
 jmp vis_ret

; Mausbewegung: das Pad kommt zum Zeiger
; Mausbewegung: Zeigerposition merken, das Pad folgt ihr im naechsten
; Schritt.
vis_ptr:
 VIS_ENTER
 push cx
 push dx
 push bp
 call mouse_at
 pop bp
 pop dx
 pop cx
 mov ax,0x007a
 jmp vis_super

; Maus-x in Spielfeld-Koordinaten umrechnen: bei Doppelpixeln (scale=2)
; halbieren, sonst stuende das Pad bei grossen Fenstern doppelt so weit..
mouse_at:                            ; CX = x im Fenster
 mov ax,cx
 cmp word [cs:scale],1
 je .s
 sar ax,1
.s:
 cmp ax,[cs:mx]
 je .r
 mov [cs:mx],ax
 mov byte [cs:mouse],1
.r:
 ret

; ---------------------------------------------------------------- Tick
; Sich selbst die naechste Tick-Nachricht in die Warteschlange legen.
post_tick:
 KCALL 149                       ; GeodeGetProcessHandle -> BX
 mov ax,MSG_TICK
 xor cx,cx
 xor si,si
 xor dx,dx
 xor bp,bp
 mov di,0x4000                   ; MF_FORCE_QUEUE
 KCALL 169                       ; ObjMessage
 ret

; credit = Schritte, die laut Uhr noch fehlen (zwei je BIOS-Zaehlung)
; Herzschlag des Spiels. Aus dem BIOS-Zaehler (18,2 Hz) wird berechnet,
; wie viele 1/36-s-Schritte seit dem letzten Tick fehlen; credit ist
; dieses Guthaben, gedeckelt, damit ein langsamer Rechner nicht mit
; einem Sprung nachholt, sondern Bilder auslaesst. Danach Schritte
tick:
 push es
 pop ds
 cmp word [V_WIN],0
 jne .on
 mov byte [cs:running],0         ; Fenster weg: anhalten
 call sound_off
 retf
.on:
 push es
 mov ax,0x40
 mov es,ax
 mov ax,[es:0x6c]                ; BIOS-Zaehler
 pop es
 mov bx,ax
 xchg [cs:biost],bx
 sub ax,bx
 cmp ax,4
 jbe .few
 mov ax,4
.few:
 shl ax,1
 add ax,[cs:credit]
 cmp ax,8
 jbe .c
 mov ax,8
.c:
 mov [cs:credit],ax
 or ax,ax
 jnz .some
 cmp byte [cs:full],0
 je .sleep
 jmp .draw
.some:
 mov cx,1
 cmp ax,3
 jb .n
 mov cx,ax                       ; im Rueckstand: mehrere Schritte je Bild
 dec cx
.n:
 mov [cs:steps],cx
 sub [cs:credit],cx
.step:
 call sound_step
 call step
 dec word [cs:steps]
 jnz .step
.draw:
 call gs_begin
 jc .sleep
 cmp byte [cs:full],0
 je .part
 call paint_all
 jmp .end
.part:
 call render_all
 call paint_hud
.end:
 call gs_end
.sleep:
 mov ax,1
 cmp word [cs:credit],0
 je .z
 inc ax                          ; der zweite Schritt etwa in der Mitte
.z:
 KCALL 184                       ; TimerSleep
 call post_tick
 retf

; ---------------------------------------------------------------- Spielablauf
; Einmaliger Aufbau: Arbeitsblock fuer die Teilbilder anlegen (gesperrt
; und genullt, damit alle Puffer definiert leer sind), Zufallskeim und
; BIOS-Zaehler aus der Uhr holen, Spielstand laden, Kugeln und Figuren
; als nie gezeichnet markieren und den Titelzustand vorbereiten.
init_game:
 mov ax,BLKSIZE
 mov cx,0xc000
 KCALL 0                         ; MemAlloc, gesperrt und mit Nullen
 jc .r
 mov [cs:gseg],ax
 push es
 mov ax,0x40
 mov es,ax
 mov ax,[es:0x6c]
 pop es
 mov [cs:seed],ax
 mov [cs:biost],ax
 call load_game
 mov bx,balls
.b:
 mov word [cs:bx+B_OX],NOX
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .b
 mov bx,slots
.s:
 call clear_slot
 add bx,ASIZE
 cmp bx,SLOT(NS)
 jb .s
 mov byte [cs:lives],3
 mov word [cs:level],0
 call load_level
 mov byte [cs:mode],M_TITLE
 mov byte [cs:panelon],0
 mov al,1
 call set_panel
 mov byte [cs:wantmax],1         ; beim ersten Tick maximieren
 mov byte [cs:inited],1
.r:
 ret

; Neues Spiel von vorn: drei Leben, null Punkte, erstes Level,
; Geschwindigkeitsrunde zurueck.
new_game:
 cmp byte [cs:laid],0
 je .r
 mov byte [cs:lives],3
 mov word [cs:score],0
 mov word [cs:level],0
 mov byte [cs:round],0
 jmp start_level
.r:
 ret

; Ein Level weiter; die Runde erhoeht die Kugelgeschwindigkeit ein wenig,
; aber nur bis zu einer Grenze, damit spaete Level spielbar bleiben.
next_level:
 mov ax,[cs:level]
 inc ax
 mov [cs:level],ax
 cmp byte [cs:round],8           ; je Level etwas schneller, mit Grenze
 jae start_level
 inc byte [cs:round]

; Level [level] beginnen: neuer Himmel, die Steine bauen sich auf
; Level beginnen: Steine laden, Himmelsthema und Deko setzen, Kugel aufs
; Pad, Zustand bereit, Tafel weg, alles neu zeichnen und den Startton
start_level:
 call load_level
 call theme
 call place_decor
 call put_on_pad
 mov byte [cs:mode],M_READY
 mov al,0
 call set_panel
 mov byte [cs:full],1
 mov si,snd_start
 jmp play_sound

; Steine des Levels in die Felder holen; sie sind noch unsichtbar
; Leveldaten in die Felder kopieren: Zeilenzahl, Steinarten, Treffer- punkte
; (Silber braucht zwei), Gesichter zur Mitte, Effekte loeschen.
load_level:
 mov ax,[cs:level]
 xor dx,dx
 mov cx,NLEV
 div cx
 mov bx,dx
 mov al,dl
 and al,3
 mov [cs:sky],al
 shl bx,1
 mov si,[cs:levtab+bx]
 xor ax,ax
 mov al,[cs:si]
 inc si
 mov [cs:rows],ax
 mov cx,COLS
 mul cx
 mov [cs:ncell],ax
 mov word [cs:left],0
 xor di,di
.c:
 xor al,al
 cmp di,[cs:ncell]
 jae .put
 mov al,[cs:si]
 inc si
.put:
 mov [cs:ctype+di],al
 mov byte [cs:cface+di],1
 mov byte [cs:cfx+di],0
 mov ah,1
 cmp al,K_SILV
 jne .hp
 inc ah
.hp:
 mov [cs:chp+di],ah
 or al,al
 jz .n
 inc word [cs:left]
.n:
 inc di
 cmp di,NC
 jb .c
 mov word [cs:widet],0
 mov word [cs:snailt],0
 mov word [cs:combo],0
 mov word [cs:wint],0
 mov byte [cs:sadt],0
 mov bx,SLOT(S_EFF)
.e:
 call clear_slot
 add bx,ASIZE
 cmp bx,SLOT(S_LOGO)
 jb .e

; Aufbau von vorn: alle Steine auf null, warten, bis die Groesse feststeht
; Aufbau von vorn beginnen, etwa nach Groessenaenderung: Wachstums- uhr auf
; minus SETTLE stellen, damit erst die Groesse ruhig stehen muss.
restart_build:
 mov word [cs:bclk],-SETTLE
 mov byte [cs:built],0
 xor di,di
.g:
 mov byte [cs:cgrow+di],0
 inc di
 cmp di,NC
 jb .g
 ret

; eine Kugel aufs Pad legen, die anderen weg
; Alle Kugeln wegnehmen und genau eine aufs Pad legen (Zustand 2).
put_on_pad:
 mov bx,balls
.b:
 mov byte [cs:bx+B_ST],0
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .b
 mov byte [cs:balls+B_ST],2
 ret

; Kugel abwerfen, aber erst wenn die Mauer fertig gewachsen ist.
launch:
 cmp byte [cs:built],0           ; erst muss die Mauer stehen
 je .r
 mov byte [cs:mode],M_PLAY
 mov byte [cs:balls+B_ST],1
 mov ax,13                       ; leicht schraeg, mal links, mal rechts
 test byte [cs:clk],1
 jz .a
 mov ax,19
.a:
 mov bx,balls
 call set_dir
 mov word [cs:combo],0
 or byte [cs:huddirty],8
 mov si,snd_hop
 jmp play_sound
.r:
 ret

; AX = Richtung 0..32 (links flach .. rechts flach), BX = Kugel
; Richtungsnummer in Geschwindigkeitsvektor uebersetzen.
set_dir:
 shl ax,1
 shl ax,1
 mov si,ax
 mov ax,[cs:dirtab+si]
 mov [cs:bx+B_VX],ax
 mov ax,[cs:dirtab+si+2]
 mov [cs:bx+B_VY],ax
 ret

; 1/36 Sekunde
; Ein 1/36-s-Schritt der ganzen Welt: erst alle Figuren ueber ihre
; Handler bewegen, dann Fristen herunterzaehlen (Rekord-Rueckfrage,
; Mitteilung, Trauer- und Quetschzeit), Mauer wachsen lassen, Stein-
; gesichter pflegen, Pad bewegen und zuletzt je nach Zustand spielen
step:
 cmp byte [cs:wantmax],0
 je .nm
 mov byte [cs:wantmax],0
 call maximize
.nm:
 cmp byte [cs:mode],M_PAUSE
 jne .go
 inc word [cs:overt]
 ret
.go:
 inc word [cs:clk]
 mov bx,slots
.l:
 xor ax,ax
 mov al,[cs:bx+A_TYPE]
 or al,al
 jz .n
 shl ax,1
 mov si,ax
 push bx
 inc word [cs:bx+A_T]
 call [cs:handlers+si]
 pop bx
.n:
 add bx,ASIZE
 cmp bx,SLOT(NS)
 jb .l
 cmp word [cs:suret],0
 je .m
 dec word [cs:suret]
.m:
 cmp word [cs:msgt],0
 je .c
 dec word [cs:msgt]
 jnz .c
 or byte [cs:huddirty],8
.c:
 cmp word [cs:overt],1000
 jae .o
 inc word [cs:overt]
.o:
 cmp byte [cs:sadt],0
 je .s
 dec byte [cs:sadt]
.s:
 cmp byte [cs:squash],0
 je .q
 dec byte [cs:squash]
.q:
 call step_build
 call step_cells
 call step_pad
 mov al,[cs:mode]
 cmp al,M_PLAY
 je step_play
 cmp al,M_CLEAR
 je step_clear
 ret

; Die Steine wachsen in einer Welle von links unten nach rechts oben
; Die Steine wachsen in einer Welle von links unten nach rechts oben:
; die Verzoegerung je Stein ist 3*Reihe + 2*Spalte Schritte, danach
; waechst er in FULLG Stufen. Dazu steigt eine Tonleiter. Erst wenn
; alle voll gewachsen sind, gilt built und die Kugel darf los.
step_build:
 cmp byte [cs:built],0
 jne .r
 inc word [cs:bclk]
 mov ax,[cs:bclk]
 or ax,ax
 js .r
 test al,3
 jnz .quiet                      ; dazu eine Tonleiter
 shr ax,1
 shr ax,1
 cmp ax,18
 jb .p
 mov ax,18
.p:
 shl ax,1
 mov bx,ax
 mov ax,[cs:pitch+bx]
 mov [cs:snd_brick],ax
 mov si,snd_brick
 call play_sound
.quiet:
 mov byte [cs:built],1
 xor di,di
 mov dx,[cs:rows]                ; DX = Reihen bis unten, CX = Spalte
 dec dx
 xor cx,cx
.c:
 cmp di,[cs:ncell]
 jae .done
 cmp byte [cs:ctype+di],0
 je .n
 mov ax,dx                       ; Verzoegerung 3 * Reihe + 2 * Spalte
 add ax,dx
 add ax,dx
 add ax,cx
 add ax,cx
 neg ax
 add ax,[cs:bclk]
 jns .pos
 xor ax,ax
.pos:
 cmp ax,FULLG
 jae .full
 mov byte [cs:built],0
 jmp .set
.full:
 mov ax,FULLG
.set:
 cmp al,[cs:cgrow+di]
 je .n
 mov [cs:cgrow+di],al
 mov byte [cs:cdirty+di],1
.n:
 inc di
 inc cx
 cmp cx,COLS
 jb .c
 xor cx,cx
 dec dx
 jmp .c
.done:
 cmp byte [cs:built],0
 je .r
 or byte [cs:huddirty],8         ; jetzt darf es losgehen
.r:
 ret

; Gesichter der Steine: blinzeln und der Kugel nachschauen. Je Schritt nur
; sechs Steine, damit auch langsame Rechner mitkommen.
; Steingesichter pflegen: Blinzelzeiten herunterzaehlen, ab und zu ein
; zufaelliger Stein blinzelt.
step_cells:
 xor di,di
.t:
 mov al,[cs:cfx+di]
 or al,al
 jz .tn
 dec al
 mov [cs:cfx+di],al
 jnz .tn
 mov byte [cs:cdirty+di],1
.tn:
 inc di
 cmp di,NC
 jb .t
 cmp byte [cs:built],0
 je .r
 test byte [cs:clk],7            ; einer blinzelt
 jnz .look
 mov ax,NC
 call rnd_ax
 mov di,ax
 cmp byte [cs:ctype+di],0
 je .look
 mov byte [cs:cfx+di],5
 mov byte [cs:cdirty+di],1
.look:
 mov cx,6
.l:
 mov di,[cs:gazei]
 inc di
 cmp di,NC
 jb .g
 xor di,di
.g:
 mov [cs:gazei],di
 cmp byte [cs:ctype+di],0
 je .n
 push cx
 mov ax,di
 mov cl,COLS
 div cl
 mov al,ah
 xor ah,ah
 mul word [cs:stw]
 add ax,[cs:gx]
 mov cx,[cs:stw]
 shr cx,1
 add ax,cx                       ; AX = Mitte des Steins
 mov dx,[cs:balls+B_X]
 mov cl,4
 shr dx,cl
 sub dx,ax
 mov al,1
 cmp dx,-30
 jg .nl
 mov al,0
.nl:
 cmp dx,30
 jl .nr
 mov al,2
.nr:
 pop cx
 cmp al,[cs:cface+di]
 je .n
 mov [cs:cface+di],al
 mov byte [cs:cdirty+di],1
.n:
 loop .l
.r:
 ret

; Pad: zur Maus oder in Richtung der gedrueckten Pfeiltaste
; Pad bewegen: Breite weich an die Zielbreite angleichen (Geschenk breites
; Pad laeuft hier aus).
step_pad:
 cmp word [cs:widet],0
 je .w
 dec word [cs:widet]
.w:
 mov ax,[cs:pbase]               ; Breite waechst und schrumpft weich
 cmp word [cs:widet],0
 je .w1
 mov cx,ax
 shr cx,1
 add ax,cx
.w1:
 mov cx,[cs:pw]
 cmp cx,ax
 je .w3
 jb .w2
 sub cx,2
 inc word [cs:px]
 cmp cx,ax
 jge .wset
 mov cx,ax
 jmp .wset
.w2:
 add cx,2
 dec word [cs:px]
 cmp cx,ax
 jle .wset
 mov cx,ax
.wset:
 mov [cs:pw],cx
.w3:
 cmp byte [cs:mouse],0
 je .keys
 mov ax,[cs:mx]
 mov cx,[cs:pw]
 shr cx,1
 sub ax,cx
 sub ax,[cs:px]                  ; Weg bis zum Zeiger
 mov cx,[cs:pmaxv]
 cmp ax,cx
 jle .m1
 mov ax,cx
.m1:
 neg cx
 cmp ax,cx
 jge .move
 mov ax,cx
 jmp .move
.keys:
 xor ax,ax
 cmp byte [cs:keydir],0
 je .stop
 cmp word [cs:keyt],0
 je .rel
 dec word [cs:keyt]
 jmp .run
.rel:
 mov byte [cs:keydir],0
 jmp .stop
.run:
 mov ax,[cs:keyv]                ; Anlauf: erst fein, dann schnell
 cmp ax,[cs:pkeyv]
 jae .v
 inc ax
 inc ax
.v:
 mov [cs:keyv],ax
 cmp byte [cs:keydir],0
 jg .move
 neg ax
 jmp .move
.stop:
 mov cx,[cs:pkeyv]
 shr cx,1
 mov [cs:keyv],cx
.move:
 add ax,[cs:px]
 jns .c1
 xor ax,ax
.c1:
 mov cx,[cs:W]
 sub cx,[cs:pw]
 cmp ax,cx
 jle .c2
 mov ax,cx
.c2:
 mov [cs:px],ax
 cmp byte [cs:balls+B_ST],2      ; Kugel liegt auf dem Pad
 jne .r
 mov cx,[cs:pw]                  ; rechts neben dem Gesicht
 shr cx,1
 add ax,cx
 shr cx,1
 add ax,cx
 SHL4 ax
 mov [cs:balls+B_X],ax
 mov ax,[cs:padtop]
 sub ax,BR+1
 SHL4 ax
 mov [cs:balls+B_Y],ax
.r:
 ret

; Spielen: Schneckentempo-Frist abzaehlen, dann jede fliegende Kugel in
; Teilschritten bewegen (ball_sub).
step_play:
 cmp word [cs:snailt],0
 je .sp
 dec word [cs:snailt]
.sp:
 cmp byte [cs:built],0           ; nach neuer Fenstergroesse: erst aufbauen
 je .r
 mov ax,[cs:speed]               ; Teilschritte * 16
 mov cx,ax
 cmp byte [cs:tempo],1
 je .t1
 ja .fast
 shr cx,1                        ; gemuetlich: 3/4
 shr cx,1
 sub ax,cx
 jmp .t1
.fast:
 shr cx,1                        ; flott: 5/4
 shr cx,1
 add ax,cx
.t1:
 mov cx,ax                       ; je Level 1/32 schneller
 push ax
 mov al,[cs:round]
 xor ah,ah
 mul cx
 mov cl,5
 shr ax,cl
 pop cx
 add ax,cx
 cmp word [cs:snailt],0
 je .t2
 mov cx,ax                       ; Schnecke: 5/8
 shr ax,1
 shr cx,1
 shr cx,1
 shr cx,1
 add ax,cx
.t2:
 add ax,[cs:subacc]
 mov cx,ax
 and ax,15
 mov [cs:subacc],ax
 SHR4 cx
 jcxz .r
.sub:
 push cx
 mov bx,balls
 xor bp,bp                       ; BP = Kugeln in der Luft
.b:
 cmp byte [cs:bx+B_ST],1
 jne .n
 push bp
 call ball_sub
 pop bp
 cmp byte [cs:bx+B_ST],1
 jne .n
 inc bp
.n:
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .b
 pop cx
 cmp word [cs:left],0
 je won
 or bp,bp
 jz lost
 loop .sub
.r:
 ret

; Level geschafft: Zustand wechseln, Bonus gutschreiben, Rekord ggf.
won:
 mov byte [cs:mode],M_CLEAR
 mov word [cs:wint],0
 mov ax,250                      ; Bonus
 call add_score
 call save_record
 mov si,snd_win
 jmp play_sound

; Kugel verloren: Geschenkwirkungen und Serie enden, Trauerzeit fuer das
; Pad-Gesicht setzen und ein Leben abziehen.
lost:
 mov byte [cs:sadt],50
 mov word [cs:widet],0
 mov word [cs:snailt],0
 mov word [cs:combo],0
 mov bx,SLOT(S_ITEM)
.i:
 call clear_slot
 add bx,ASIZE
 cmp bx,SLOT(S_LOGO)
 jb .i
 or byte [cs:huddirty],4+8
 dec byte [cs:lives]
 jz .over
 call put_on_pad
 mov byte [cs:mode],M_READY
 mov si,snd_lost
 jmp play_sound
.over:
 mov byte [cs:mode],M_OVER
 call save_record
 mov al,1
 call set_panel
 mov si,snd_over
 jmp play_sound

; Level geschafft: die Kugeln schweben davon, Sterne spruehen, dann die Tafel
; Nach dem Sieg fliegen die Kugeln noch aus und die Effekte laufen zu Ende,
; damit der Abschluss nicht abrupt einfriert.
step_clear:
 mov bx,balls
.b:
 cmp byte [cs:bx+B_ST],1
 jne .n
 sub word [cs:bx+B_Y],64
 cmp word [cs:bx+B_Y],(HUDH+10)*16
 jg .n
 mov byte [cs:bx+B_ST],0
.n:
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .b
 inc word [cs:wint]
 test byte [cs:wint],7
 jnz .p
 cmp word [cs:wint],110
 ja .p
 mov ax,[cs:W]
 sub ax,60
 call rnd_ax
 add ax,30
 push ax
 mov ax,[cs:H]
 shr ax,1
 call rnd_ax
 add ax,HUDH+30
 mov dx,ax
 pop ax
 call spark
.p:
 cmp word [cs:wint],50
 jne .r
 mov al,1
 call set_panel
.r:
 ret

; Punkte addieren, gedeckelt auf 65000, damit der 16-Bit-Zaehler nie
; ueberlaeuft und als kleine Zahl weiterzaehlt.
add_score:                           ; AX dazu, hoechstens 65000
 add ax,[cs:score]
 jc .max
 cmp ax,65000
 jbe .s
.max:
 mov ax,65000
.s:
 mov [cs:score],ax
 or byte [cs:huddirty],2
 ret

; Rekord nur speichern, wenn er wirklich gebrochen ist; sonst bleibt die
; Datei unangetastet.
save_record:
 mov ax,[cs:score]
 cmp ax,[cs:record]
 jbe .r
 mov [cs:record],ax
 mov byte [cs:newrec],1
 or byte [cs:huddirty],2+8
 jmp save_game
.r:
 mov byte [cs:newrec],0
 ret

; ---------------------------------------------------------------- Kugel
; BX = Kugel, ein Teilschritt (3 Pixel): erst waagerecht, dann senkrecht
; Ein Teilschritt einer Kugel: Position fortschreiben, an Waenden und
; Decke abprallen, Pad-Treffer mit Winkel je nach Trefferstelle,
; Steintreffer ueber hit pruefen. Unten heraus heisst verloren.
; Teilschritte sind noetig, damit die Kugel pro Schritt weniger als
ball_sub:
 mov ax,[cs:bx+B_X]
 add ax,[cs:bx+B_VX]
 cmp ax,BR*16
 jl .wx
 cmp ax,[cs:xmax]
 jg .wx
 mov dx,[cs:bx+B_Y]
 call hit
 jc .bx
 mov ax,[cs:hx]
 mov [cs:bx+B_X],ax
 jmp .y
.wx:
 call wall_tone
.bx:
 neg word [cs:bx+B_VX]
.y:
 mov dx,[cs:bx+B_Y]
 add dx,[cs:bx+B_VY]
 cmp dx,(HUDH+BR)*16
 jl .wy
 mov ax,[cs:bx+B_X]
 call hit
 jc .by
 mov ax,[cs:hy]
 mov [cs:bx+B_Y],ax
 jmp .pad
.wy:
 call wall_tone
.by:
 neg word [cs:bx+B_VY]
.pad:
 cmp word [cs:bx+B_VY],0
 jle .r
 mov ax,[cs:bx+B_Y]
 SAR4 ax
 mov cx,[cs:padtop]
 mov dx,ax
 add dx,BR
 cmp dx,cx
 jl .r
 add cx,10
 cmp ax,cx
 jg .low
 mov ax,[cs:bx+B_X]              ; trifft sie das Pad?
 SAR4 ax
 sub ax,[cs:px]
 add ax,5
 js .r
 mov cx,[cs:pw]
 add cx,10
 cmp ax,cx
 jg .r
 mov dx,33                       ; je weiter aussen, desto schraeger
 mul dx
 inc cx
 div cx
 cmp ax,32
 jbe .d
 mov ax,32
.d:
 call set_dir
 mov ax,[cs:padtop]
 sub ax,BR
 SHL4 ax
 mov [cs:bx+B_Y],ax
 mov word [cs:combo],0
 mov byte [cs:squash],5
 mov si,snd_hop
 jmp play_sound
.low:
 mov cx,[cs:H]
 add cx,BR+2
 cmp ax,cx
 jl .r
 mov byte [cs:bx+B_ST],0         ; unten hinaus
.r:
 ret

; Leiser Wandton, aber nur wenn gerade kein wichtigerer Ton laeuft
; (play_soft), damit Treffer- und Geschenktoene nicht uebertoent werden..
wall_tone:
 push si
 mov si,snd_wall
 call play_soft
 pop si
 ret

; Kugel (BX) an der Stelle AX, DX: beruehrt sie Steine? CF = 1: ja, und jeder
; beruehrte Stein bekommt einen Treffer. Merkt sich hx, hy. Erhaelt BX.
; Pruefen, ob die Kugel an dieser Stelle einen Stein trifft: Zelle aus der
; Position rechnen, leere und noch wachsende Zellen auslassen.
hit:
 mov [cs:hx],ax
 mov [cs:hy],dx
 mov byte [cs:hres],0
 SAR4 ax
 SAR4 dx
 sub dx,[cs:gy]
 mov cx,dx
 add cx,BR-1
 js .no                          ; ganz darueber
 sub dx,BR-1
 jns .y0
 xor dx,dx
.y0:
 cmp dx,[cs:gh]
 jge .no
 push bx
 sub ax,[cs:gx]
 mov bx,ax
 add bx,BR-1
 js .nob
 sub ax,BR-1
 jns .x0
 xor ax,ax
.x0:
 push dx
 xor dx,dx
 div word [cs:stw]
 mov [cs:hc0],ax
 mov ax,bx
 xor dx,dx
 div word [cs:stw]
 cmp ax,COLS-1
 jbe .c1
 mov ax,COLS-1
.c1:
 mov [cs:hc1],ax
 pop ax
 xor dx,dx
 div word [cs:sth]
 mov [cs:hr],ax
 mov ax,cx
 xor dx,dx
 div word [cs:sth]
 mov dx,[cs:rows]
 dec dx
 cmp ax,dx
 jbe .r1
 mov ax,dx
.r1:
 mov [cs:hr1],ax
.row:
 mov ax,[cs:hr]
 cmp ax,[cs:hr1]
 ja .end
 mov cl,COLS
 mul cl
 mov cx,[cs:hc0]
 add ax,cx
 mov di,ax
.col:
 cmp cx,[cs:hc1]
 ja .nrow
 cmp byte [cs:ctype+di],0
 je .n
 mov byte [cs:hres],1
 push cx
 push di
 mov [cs:hc],cx
 call damage
 pop di
 pop cx
.n:
 inc di
 inc cx
 jmp .col
.nrow:
 inc word [cs:hr]
 jmp .row
.end:
 pop bx
 cmp byte [cs:hres],0
 je .no
 stc
 ret
.nob:
 pop bx
.no:
 clc
 ret

; Stein DI (Reihe hr, Spalte hc) wird getroffen
; Ein Stein wurde getroffen: Trefferpunkte abziehen, bei null Stein
; entfernen, Splitter und ggf.
damage:
 mov byte [cs:cdirty+di],1
 dec byte [cs:chp+di]
 jz .kill
 mov byte [cs:cfx+di],4
 mov si,snd_clink
 jmp play_sound
.kill:
 mov al,[cs:ctype+di]
 mov [cs:ktype],al
 mov byte [cs:ctype+di],0
 dec word [cs:left]
 cmp word [cs:combo],18
 jae .c
 inc word [cs:combo]
.c:
 mov ax,[cs:combo]               ; 10, 15, 20 ... je Serie
 mov cx,5
 mul cx
 add ax,5
 call add_score
 mov ax,[cs:hc]                  ; Mitte des Steins
 mul word [cs:stw]
 add ax,[cs:gx]
 mov cx,[cs:stw]
 shr cx,1
 add ax,cx
 mov [cs:kx],ax
 mov ax,[cs:hr]
 mul word [cs:sth]
 add ax,[cs:gy]
 mov cx,[cs:sth]
 shr cx,1
 add ax,cx
 mov [cs:ky],ax
 mov dx,ax
 mov ax,[cs:kx]
 call puff
 mov cx,3                        ; drei Splitter
.s:
 push cx
 call shard
 pop cx
 loop .s
 mov bx,[cs:combo]
 shl bx,1
 mov ax,[cs:pitch+bx]
 mov [cs:snd_brick],ax
 mov si,snd_brick
 call play_sound
 cmp byte [cs:ktype],K_GIFT
 je item_new
 mov ax,9                        ; sonst faellt ab und zu etwas herunter
 call rnd_ax
 or ax,ax
 jz item_new
 ret

; ---- Hilfen fuer Figuren
; AL = Nummer -> BX
; Figuren-Nummer in Zeiger umrechnen: Nummer mal Satzgroesse (32) plus
; Tabellenanfang.
slot_ptr:
 xor ah,ah
 mov bx,ax
 SHL4 bx
 shl bx,1
 add bx,slots
 ret
; BX = Figur: frei machen; was auf dem Bildschirm steht, bleibt bekannt
; Figurenplatz leeren: keine Art, Zaehler null, kein Bild.
clear_slot:
 mov byte [cs:bx+A_TYPE],0
 mov byte [cs:bx+A_ST],1
 mov word [cs:bx+A_T],0
 mov byte [cs:bx+A_SPR],NOSPR
 mov byte [cs:bx+A_MIR],0
 mov word [cs:bx+A_MAP],identity
 mov word [cs:bx+A_CLIP],4000
 ret

; AX = erster Platz, CX = Anzahl -> BX = freier Platz, CF = 1: keiner
; Ersten freien Figurenplatz in einem Bereich suchen (z.
free_slot:
 call slot_ptr
.l:
 cmp byte [cs:bx+A_TYPE],0
 je .ok
 add bx,ASIZE
 loop .l
 stc
 ret
.ok:
 call clear_slot
 clc
 ret
; Einfacher Zufallsgenerator (linearer Kongruenzgenerator): Keim mit 25173
; malnehmen und die hohen Bits nehmen.
random:                              ; -> AX = 0..32767
 push dx
 mov ax,[cs:seed]
 mov dx,25173
 mul dx
 add ax,13849
 mov [cs:seed],ax
 mov al,ah
 mov ah,[cs:seed]
 and ah,0x7f
 pop dx
 ret

; AX = Grenze -> AX = 0..Grenze-1
; Zufallszahl unter einer Grenze: Rest der Division durch die Grenze.
rnd_ax:
 push dx
 push cx
 mov cx,ax
 call random
 xor dx,dx
 div cx
 mov ax,dx
 pop cx
 pop dx
 ret

; Figur ist fertig: Art und Bild loeschen.
gone:
 mov byte [cs:bx+A_TYPE],0
 mov byte [cs:bx+A_SPR],NOSPR
h_stat:
 ret

; Sternchen sprueht bei AX, DX (mit Ton)
; Sternchen spruehen lassen (puff) und den passenden Ton dazu, aber nur wenn
; kein wichtigerer Ton laeuft..
spark:
 call puff
 mov si,snd_spark
 jmp play_soft
; Woelkchen bei AX, DX (Mitte)
; Woelkchen aus mehreren Effekt-Figuren an einer Stelle erzeugen, jede mit
; eigener Richtung und Lebensdauer.
puff:
 push ax
 push dx
 mov ax,S_EFF
 mov cx,S_ITEM-S_EFF
 call free_slot
 pop dx
 pop ax
 jc .r
 mov byte [cs:bx+A_TYPE],T_POFF
 mov byte [cs:bx+A_SPR],SP_POF0
 sub ax,20
 SHL4 ax
 mov [cs:bx+A_X],ax
 sub dx,14
 SHL4 dx
 mov [cs:bx+A_Y],dx
.r:
 ret
; Handler der Woelkchen: Bild je drei Schritte wechseln und nach dem letzten
; Bild verschwinden.
h_poff:                              ; je Bild 3 Schritte
 mov ax,[cs:bx+A_T]
 mov cl,3
 div cl
 xor ah,ah
 cmp al,4
 jae gone
 add al,SP_POF0
 mov [cs:bx+A_SPR],al
 ret

; Splitter in der Farbe des Steins, vom Punkt kx, ky
; Splitter eines zerbrochenen Steins erzeugen: kleine Figur mit
; Anfangsgeschwindigkeit und Farbtabelle des Steins.
shard:
 mov ax,S_EFF
 mov cx,S_ITEM-S_EFF
 call free_slot
 jc .r
 mov byte [cs:bx+A_TYPE],T_SHARD
 mov byte [cs:bx+A_SPR],SP_SH0
 mov ax,[cs:kx]
 sub ax,5
 SHL4 ax
 mov [cs:bx+A_X],ax
 mov ax,[cs:ky]
 sub ax,5
 SHL4 ax
 mov [cs:bx+A_Y],ax
 mov ax,97
 call rnd_ax
 sub ax,48
 mov [cs:bx+A_VX],ax
 mov ax,60
 call rnd_ax
 add ax,20
 neg ax
 mov [cs:bx+A_VY],ax
 mov al,[cs:ktype]
 xor ah,ah
 dec ax
 SHL4 ax
 add ax,shardmaps
 mov [cs:bx+A_MAP],ax
.r:
 ret
; Splitter fliegen mit Schwerkraft und verschwinden, sobald sie den
; Bildschirm verlassen.
h_shard:
 mov ax,[cs:bx+A_VX]
 add [cs:bx+A_X],ax
 js gone
 mov ax,[cs:bx+A_VY]
 add ax,6                        ; Schwerkraft
 mov [cs:bx+A_VY],ax
 add [cs:bx+A_Y],ax
 cmp word [cs:bx+A_T],30
 jae gone
 mov al,[cs:bx+A_T]
 shr al,1
 shr al,1
 and al,1
 add al,SP_SH0
 mov [cs:bx+A_SPR],al
 ret

; Geschenk faellt aus dem Stein bei kx, ky
; Geschenk aus einem zerbrochenen Geschenkstein fallen lassen: Art aus der
; gewichteten Tabelle ziehen, Figur im Geschenkbereich anlegen.
item_new:
 mov ax,S_ITEM
 mov cx,S_LOGO-S_ITEM
 call free_slot
 jc .r
 mov byte [cs:bx+A_TYPE],T_ITEM
 mov ax,16
 call rnd_ax
 mov si,ax
 mov al,[cs:itemtab+si]
 xor ah,ah
 mov [cs:bx+A_P],ax
 add al,SP_IT0
 mov [cs:bx+A_SPR],al
 mov ax,[cs:kx]
 sub ax,13
 jns .x
 xor ax,ax
.x:
 mov [cs:bx+A_Q],ax
 SHL4 ax
 mov [cs:bx+A_X],ax
 mov ax,[cs:ky]
 sub ax,13
 SHL4 ax
 mov [cs:bx+A_Y],ax
.r:
 ret
; Geschenk sinkt langsam und pendelt dabei seitlich.
h_item:                              ; sinkt und pendelt dabei
 cmp byte [cs:mode],M_PLAY
 je .go
 cmp byte [cs:mode],M_READY
 jne gone
.go:
 mov ax,[cs:itemv]
 add [cs:bx+A_Y],ax
 mov si,[cs:bx+A_T]
 shl si,1
 shl si,1
 and si,255
 mov al,[cs:sintab+si]
 cbw
 mov cx,[cs:bx+A_Q]
 SHL4 cx
 add ax,cx
 jns .x
 xor ax,ax
.x:
 mov [cs:bx+A_X],ax
 SAR4 ax                         ; AX = x, DX = y in Pixeln
 mov dx,[cs:bx+A_Y]
 SAR4 dx
 cmp dx,[cs:H]
 jge gone
 mov cx,[cs:padtop]
 sub cx,24
 cmp dx,cx
 jl .r
 add cx,24+PADH
 cmp dx,cx
 jg .r
 add ax,22                       ; ueber dem Pad?
 sub ax,[cs:px]
 jl .r
 sub ax,18
 cmp ax,[cs:pw]
 jg .r
 mov ax,[cs:bx+A_P]
 push ax
 call gone
 pop ax
 mov byte [cs:squash],5
 mov si,snd_item
 push ax
 call play_sound
 mov ax,50
 call add_score
 pop ax
 mov si,ax
 shl si,1
 push si
 mov si,[cs:itemtxt+si]
 call message
 pop si
 jmp [cs:itemfn+si]
.r:
 ret

; Geschenk breites Pad: Frist setzen, step_pad verbreitert weich und laesst
; das Pad nach Ablauf ebenso weich wieder schrumpfen..
it_wide:
 mov word [cs:widet],36*20
 ret
; Geschenk Schneckentempo: Frist setzen, step_play bewegt die Kugeln in
; dieser Zeit langsamer.
it_snail:
 mov word [cs:snailt],36*12
 ret
; Geschenk Herz: ein Leben dazu, aber hoechstens fuenf; ist das schon
; erreicht, gibt es stattdessen Sternenpunkte.
it_heart:
 cmp byte [cs:lives],5
 jae it_star
 inc byte [cs:lives]
 or byte [cs:huddirty],4
 ret
; Geschenk Stern: Punkte gutschreiben.
it_star:
 mov ax,250
 jmp add_score
; Geschenk Mehrfach: zwei zusaetzliche Kugeln von der ersten fliegenden aus
; mit anderen Richtungen starten.
it_multi:                            ; zwei Kugeln mehr, von der ersten aus
 cmp byte [cs:mode],M_PLAY
 jne it_star
 mov si,balls
.f:
 cmp byte [cs:si+B_ST],1
 je .have
 add si,BSIZE
 cmp si,balls+MAXB*BSIZE
 jb .f
 ret
.have:
 mov dx,2
 mov ax,7                        ; eine nach links oben, eine nach rechts oben
 mov bx,balls
.n:
 cmp byte [cs:bx+B_ST],0
 jne .nn
 mov cx,[cs:si+B_X]
 mov [cs:bx+B_X],cx
 mov cx,[cs:si+B_Y]
 mov [cs:bx+B_Y],cx
 mov byte [cs:bx+B_ST],1
 push si
 push ax
 call set_dir
 pop ax
 pop si
 add ax,18
 dec dx
 jz .r
.nn:
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .n
.r:
 ret

; Wolken ziehen langsam, jede in ihrem Tempo; am Rand geht es links weiter
; Wolken ziehen langsam ueber den Himmel und kommen auf der anderen Seite
; wieder herein.
h_cloud:
 mov ax,[cs:bx+A_P]
 add ax,[cs:bx+A_X]
 mov cx,[cs:W]
 cmp cx,MAXW-80
 jbe .w
 mov cx,MAXW-80
.w:
 SHL4 cx
 cmp ax,cx
 jl .s
 mov ax,-72*16
.s:
 mov [cs:bx+A_X],ax
 ret

; Sterne funkeln: Bild aus der Uhr plus eigener Phase waehlen, damit nicht
; alle Sterne im Gleichtakt blinken.
h_twk:                               ; Sterne funkeln
 mov si,[cs:clk]
 shr si,1
 shr si,1
 add si,[cs:bx+A_P]
 and si,15
 mov al,[cs:twktab+si]
 mov [cs:bx+A_SPR],al
 ret

h_flow:                              ; Blumen wiegen sich
 mov si,[cs:clk]
 SHR4 si
 add si,[cs:bx+A_Q]
 and si,3
 mov al,[cs:flowtab+si]
 add al,[cs:bx+A_P]
 mov [cs:bx+A_SPR],al
 ret

; Schmetterling: flattert zwischen den Blumen
h_fly:
 mov ax,[cs:bx+A_VX]
 add ax,[cs:bx+A_X]
 mov [cs:bx+A_X],ax
 cmp ax,10*16
 jl .turn
 mov cx,[cs:W]
 sub cx,40
 SHL4 cx
 cmp ax,cx
 jl .y
 cmp word [cs:bx+A_VX],0
 jl .y
.neg:
 neg word [cs:bx+A_VX]
 jmp .y
.turn:
 cmp word [cs:bx+A_VX],0
 jl .neg
.y:
 mov si,[cs:clk]
 shl si,1
 shl si,1
 add si,[cs:bx+A_P]
 and si,255
 mov al,[cs:sintab+si]
 cbw
 shl ax,1
 shl ax,1
 add ax,[cs:bx+A_Q]
 mov [cs:bx+A_Y],ax
 mov al,SP_FLY0
 test byte [cs:bx+A_T],4
 jz .s
 inc al
.s:
 mov [cs:bx+A_SPR],al
 ret

; Buchstabe des Schriftzugs: huepft in einer Welle, nur auf dem Titelbild
; Schriftzug im Titel: jeder Buchstabe ist eine Figur und huepft versetzt.
h_logo:
 cmp byte [cs:mode],M_TITLE
 jne .hide
 mov ax,[cs:bx+A_P]              ; Nummer
 mov cx,20
 mul cx
 mov si,[cs:clk]
 shl si,1
 shl si,1
 sub si,ax
 and si,255
 mov al,[cs:sintab+si]
 cbw
 or ax,ax                        ; huepfen: nur die obere Haelfte der Welle
 js .up
 xor ax,ax
.up:
 shl ax,1
 add ax,[cs:logoy]
 mov [cs:bx+A_Y],ax
 mov ax,[cs:bx+A_P]
 add al,SP_L0
 mov [cs:bx+A_SPR],al
 ret
.hide:
 mov byte [cs:bx+A_SPR],NOSPR
 ret

; ---------------------------------------------------------------- Ton
; wie play_sound, aber nur, wenn gerade nichts anderes klingt
; Ton nur spielen, wenn gerade keiner laeuft.
play_soft:
 cmp word [cs:sndptr],0
 jne .r
 jmp play_sound
.r:
 ret

; SI = Folge aus (Teiler, Schritte), 0 = Ende
; Tonfolge starten: Zeiger auf die Ton-Tabelle merken und den ersten Ton
; sofort ausgeben.
play_sound:
 cmp byte [cs:soundon],0
 je .r
 mov [cs:sndptr],si
 mov byte [cs:sndt],0
.r:
 ret

; Tonfolge einen Schritt weiter: Dauer des laufenden Tons abzaehlen, dann
; den naechsten Teiler an den Lautsprecher geben oder am Ende abschalten.
sound_step:
 cmp word [cs:sndptr],0
 je .r
 cmp byte [cs:sndt],0
 je .next
 dec byte [cs:sndt]
 jnz .r
.next:
 mov si,[cs:sndptr]
 mov bx,[cs:si]
 or bx,bx
 jz sound_off
 mov al,[cs:si+2]
 mov [cs:sndt],al
 add word [cs:sndptr],3
 mov al,0xb6
 out 0x43,al
 mov al,bl
 out 0x42,al
 mov al,bh
 out 0x42,al
 in al,0x61
 or al,3
 out 0x61,al
 mov byte [cs:beeping],1
.r:
 ret

; Ton sofort abschalten und die Folge vergessen.
sound_off:
 mov word [cs:sndptr],0
 cmp byte [cs:beeping],0
 je .r
 mov byte [cs:beeping],0
 in al,0x61
 and al,0xfc
 out 0x61,al
.r:
 ret

; ---------------------------------------------------------------- Zeichnen
; GState ausserhalb von MSG_VIS_DRAW; CF = 1: kein Fenster
; Direktes Zeichnen vorbereiten: Ansicht sperren und ihren Grafik- zustand
; holen.
begin_direct:
 push si
 push bp
 mov bx,VIS_RES
 KCALL 150
 mov si,VIS_CHUNK
 mov ax,0x2063                   ; MSG_VIS_VUP_CREATE_GSTATE
 mov di,0x8080
 KCALL 169
 mov di,bp
 pop bp
 pop si
 or di,di
 jz .no
 clc
 ret
.no:
 stc
 ret

; Zeichnen beginnen, wenn Fenster offen und Groesse bekannt ist.
gs_begin:
 cmp word [V_WIN],0
 je .no
 cmp byte [cs:laid],0
 je .no
 mov ax,[V_ODS]
 mov [cs:sv_ods],ax
 mov ax,[V_OSI]
 mov [cs:sv_osi],ax
 call begin_direct
 jc .back
 call win_bounds
 clc
 ret
.back:
 call gs_restore
.no:
 stc
 ret

; Grafikzustand wieder freigeben.
gs_end:
 mov di,[cs:gstate]
 KCALL 212                       ; GrDestroyState
; DS:SI der Oberflaeche nach dem Zeichnen wiederherstellen, weil das
; Zeichnen DS auf den Prozess gestellt hatte..
gs_restore:
 mov ax,[cs:sv_ods]
 mov [V_ODS],ax
 mov ax,[cs:sv_osi]
 mov [V_OSI],ax
 ret

; DI = GState: Ursprung des Fensters auf 0,0; Groesse -> vw, vh
; Fenstergrenzen holen und Breite/Hoehe merken.
win_bounds:
 mov [cs:gstate],di
 push di
 KCALL 440                       ; GrGetWinBounds
 pop di
 push ax
 push bx
 push cx
 push dx
 mov si,ax
 or si,bx
 jz .not
 mov dx,ax
 xor cx,cx
 xor ax,ax
 push di
 KCALL 310                       ; GrApplyTranslation
 pop di
.not:
 pop dx
 pop cx
 pop bx
 pop ax
 sub cx,ax
 sub dx,bx
 inc cx
 inc dx
 mov [cs:vw],cx
 mov [cs:vh],dx
 ret

; Fenstergroesse vw, vh -> Vergroesserung und Spielfeld. Aendert sich etwas,
; wird alles neu eingeteilt und die Mauer baut sich neu auf.
; Alles an die Fenstergroesse anpassen: Massstab (einfach/doppelt),
; Spielfeld, Steinbreite und -hoehe, Padgroesse und -geschwindigkeit,
; Himmel und Huegel neu berechnen. Nur bei wirklich geaenderter
; Groesse, und danach muss die Mauer neu wachsen (restart_build),
layout:
 mov ax,[cs:vw]
 mov bx,[cs:vh]
 cmp ax,[cs:lvw]
 jne .new
 cmp bx,[cs:lvh]
 jne .new
 ret
.new:
 mov [cs:lvw],ax
 mov [cs:lvh],bx
 mov cx,1
 cmp ax,1240
 jb .s
 cmp bx,760
 jb .s
 inc cx
 inc ax                          ; aufrunden, damit kein Rand bleibt
 inc bx
 shr ax,1
 shr bx,1
.s:
 mov [cs:scale],cx
 cmp ax,MAXW
 jbe .w
 mov ax,MAXW
.w:
 cmp ax,200                      ; winzige Fenster: es wird abgeschnitten
 jae .w2
 mov ax,200
.w2:
 cmp bx,MAXH
 jbe .h
 mov bx,MAXH
.h:
 cmp bx,180
 jae .h2
 mov bx,180
.h2:
 mov cx,[cs:W]                   ; alte Breite
 mov [cs:W],ax
 mov [cs:H],bx
 mov dx,ax
 sub dx,BR
 push cx
 SHL4 dx
 mov [cs:xmax],dx
 ; Steine: 14 Spalten ueber die ganze Breite, 9 Reihen in gut 2/5 der Hoehe
 mov bx,COLS
 xor dx,dx
 div bx
 mov [cs:stw],ax
 shr dx,1
 mov [cs:gx],dx
 mov ax,[cs:H]
 sub ax,HUDH
 mov bx,23
 xor dx,dx
 div bx
 cmp ax,13
 jae .b1
 mov ax,13
.b1:
 cmp ax,40
 jbe .b2
 mov ax,40
.b2:
 mov [cs:sth],ax
 shl ax,1
 add ax,HUDH
 mov [cs:gy],ax
 ; Pad: 1/7 der Breite
 mov ax,[cs:W]
 mov bx,7
 xor dx,dx
 div bx
 cmp ax,64
 jae .p1
 mov ax,64
.p1:
 cmp ax,170
 jbe .p2
 mov ax,170
.p2:
 mov [cs:pbase],ax
 mov [cs:pw],ax
 mov ax,[cs:H]
 sub ax,PADY
 mov [cs:padtop],ax
 mov ax,[cs:W]                   ; Tempo des Pads je Schritt
 mov cl,4
 shr ax,cl
 mov [cs:pmaxv],ax
 shr ax,1
 add ax,1
 and ax,0xfffe
 mov [cs:pkeyv],ax
 ; Kugel: in etwa 1,8 s einmal durch die Hoehe
 mov ax,[cs:H]
 mov bx,12
 xor dx,dx
 div bx
 mov [cs:speed],ax
 mov ax,[cs:H]                   ; Geschenke: 3,5 s
 mov cl,3
 shr ax,cl
 mov [cs:itemv],ax
 ; Kugeln und Pad behalten ihre Stelle im Verhaeltnis
 pop cx
 jcxz .first
 mov ax,[cs:px]
 mul word [cs:W]
 div cx
 mov [cs:px],ax
 mov bx,balls
.ball:
 mov ax,[cs:bx+B_X]
 mul word [cs:W]
 div cx
 cmp ax,[cs:xmax]
 jbe .bx
 mov ax,[cs:xmax]
.bx:
 mov [cs:bx+B_X],ax
 mov ax,[cs:padtop]
 sub ax,60
 SHL4 ax
 cmp ax,[cs:bx+B_Y]
 jae .by
 mov [cs:bx+B_Y],ax
.by:
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .ball
 jmp .rest
.first:
 mov ax,[cs:W]
 sub ax,[cs:pw]
 shr ax,1
 mov [cs:px],ax
.rest:
 call theme
 call hills
 call place_decor
 call restart_build
 ; Tafel: unter den Steinen, in der Mitte
 mov ax,[cs:W]
 sub ax,PNW
 sar ax,1
 jns .q
 xor ax,ax
.q:
 and ax,0xfffe
 mov [cs:pnx0],ax
 add ax,PNW
 mov [cs:pnx1],ax
 mov ax,[cs:H]
 mov bx,ax
 shr ax,1
 SHR4 bx
 add ax,bx
 mov bx,[cs:padtop]
 sub bx,PNH+16
 cmp ax,bx
 jle .py
 mov ax,bx
.py:
 cmp ax,HUDH
 jge .py2
 mov ax,HUDH
.py2:
 mov [cs:pny0],ax
 add ax,PNH
 mov [cs:pny1],ax
 mov byte [cs:laid],1
 ret

; Reihenhoehe der Mauer fuer hit; Himmel sky je Zeile berechnen
; Himmelsthema des Levels anwenden: Farbverlauf je Zeile in den Arbeitsblock
; schreiben (mit Rasterung aus zwei Farben.
theme:
 mov ax,[cs:rows]
 mul word [cs:sth]
 mov [cs:gh],ax
 mov al,[cs:sky]
 xor ah,ah
 shl ax,1
 mov bx,ax
 mov si,[cs:skytab+bx]           ; je Himmel: Zahl der Stufen, Farben, Huegel
 mov ax,[cs:si+8]
 mov [cs:colh],ax
 mov ax,[cs:si+10]
 mov [cs:colg],ax
 mov ax,[cs:si+12]
 mov [cs:cole],ax
 push es
 mov es,[cs:gseg]
 mov di,O_SKY
 xor bp,bp                       ; BP = Zeile
.l:
 mov ax,bp
 mov cl,[cs:si]                  ; Stufen (1-6)
 xor ch,ch
 mul cx
 mov cx,8
 mul cx
 div word [cs:H]                 ; Lage in 1/8 Stufen
 mov bx,ax
 and ax,7                        ; AL = Anteil der naechsten Farbe
 mov cl,3
 shr bx,cl
 mov dl,[cs:si+bx+1]
 mov dh,[cs:si+bx+2]
 mov bx,bp
 and bx,3
 shl bx,1
 mov cl,dl
 cmp al,[cs:bayer+bx]
 jbe .e
 mov cl,dh
.e:
 mov ch,dl
 cmp al,[cs:bayer+bx+1]
 jbe .o
 mov ch,dh
.o:
 mov ax,cx
 stosw
 inc bp
 cmp bp,[cs:H]
 jb .l
 pop es
 ret

; Umrisse der Huegel und der Wiese je Spalte
; Huegel- und Wiesenlinie je Spalte berechnen und merken.
hills:
 push es
 mov es,[cs:gseg]
 mov di,O_HILL
 mov word [cs:hilltop],0x7fff
 xor bp,bp
 mov ax,[cs:H]                   ; Hoehe der Huegel: 1/9
 mov cx,9
 xor dx,dx
 div cx
 mov [cs:hampl],ax
.l:
 mov ax,bp                       ; zwei Wellen ueberlagert
 mov cx,5
 mul cx
 shr ax,1
 shr ax,1
 xor ah,ah
 mov si,ax
 mov al,[cs:sintab+si]
 cbw
 mov dx,ax
 mov ax,bp
 mov cx,11
 push dx
 mul cx
 pop dx
 shr ax,1
 shr ax,1
 add ax,90
 xor ah,ah
 mov si,ax
 mov al,[cs:sintab+si]
 cbw
 sar ax,1
 sar ax,1
 add ax,dx                       ; -80 .. 80
 imul word [cs:hampl]
 mov al,ah                       ; / 256 (DX = Vorzeichen)
 mov ah,dl
 add ax,[cs:H]
 sub ax,[cs:hampl]
 sub ax,24
 stosw
 cmp ax,[cs:hilltop]
 jge .t
 mov [cs:hilltop],ax
.t:
 mov ax,bp                       ; Wiese vorn, fast flach
 shl ax,1
 xor ah,ah
 mov si,ax
 mov al,[cs:sintab+si]
 cbw
 mov cl,4
 sar ax,cl
 add ax,[cs:H]
 sub ax,25
 stosw
 inc bp
 mov ax,[cs:W]
 add ax,2
 cmp bp,ax
 jb .l
 dec word [cs:hilltop]
 pop es
 ret

; Sonne oder Mond, Wolken, Sterne, Blumen, Schmetterlinge, Schriftzug
; Deko fuer das Level setzen: Sonne oder Mond, Wolken, Sterne, Blumen,
; Fliegen und Schriftzug auf ihre Plaetze, je nach Himmelsthema.
place_decor:
 mov bx,SLOT(S_SUN)
 call clear_slot
 mov byte [cs:bx+A_TYPE],T_STAT
 mov al,SP_SUN
 cmp byte [cs:sky],2
 jne .sun
 mov al,SP_MOON
.sun:
 mov [cs:bx+A_SPR],al
 mov ax,[cs:W]
 sub ax,84
 SHL4 ax
 mov [cs:bx+A_X],ax
 mov word [cs:bx+A_Y],(HUDH+4)*16
 xor cx,cx                       ; drei Wolken
.c:
 mov ax,cx
 add ax,S_CLOUD
 call slot_ptr
 call clear_slot
 mov byte [cs:bx+A_TYPE],T_CLOUD
 mov byte [cs:bx+A_SPR],SP_CLOUD
 mov ax,cx
 shl ax,1
 mov si,ax
 mov ax,[cs:cloudv+si]
 mov [cs:bx+A_P],ax
 mov ax,[cs:W]
 mul word [cs:cloudx+si]
 mov [cs:bx+A_X],ax              ; Breite * x / 16, in 1/16 Pixel
 mov ax,[cs:H]
 mul word [cs:cloudy+si]
 add ax,HUDH*16
 mov [cs:bx+A_Y],ax
 inc cx
 cmp cx,3
 jb .c
 xor cx,cx                       ; Sterne, nur abends und nachts
.t:
 mov ax,cx
 add ax,S_TWK
 call slot_ptr
 call clear_slot
 test byte [cs:sky],3
 jz .tn
 cmp byte [cs:sky],3
 je .tn
 mov byte [cs:bx+A_TYPE],T_TWK
 mov ax,[cs:W]
 sub ax,20
 call rnd_ax
 add ax,5
 SHL4 ax
 mov [cs:bx+A_X],ax
 mov ax,[cs:H]
 shr ax,1
 call rnd_ax
 mov dx,[cs:H]
 shr dx,1
 shr dx,1
 add ax,dx
 SHL4 ax
 mov [cs:bx+A_Y],ax
 mov ax,cx
 mov dx,7
 mul dx
 mov [cs:bx+A_P],ax
.tn:
 inc cx
 cmp cx,S_FLOW-S_TWK
 jb .t
 xor cx,cx                       ; Blumen, ueber die Breite verteilt
.f:
 mov ax,cx
 add ax,S_FLOW
 call slot_ptr
 call clear_slot
 mov byte [cs:bx+A_TYPE],T_FLOW
 mov [cs:bx+A_Q],cx
 mov ax,cx
 push cx
 mov cl,3
 div cl
 mov al,ah
 mul cl
 add al,SP_FL00
 mov [cs:bx+A_P],ax
 mov [cs:bx+A_SPR],al
 pop cx
 mov ax,cx
 shl ax,1
 mov si,ax
 mov ax,[cs:W]
 mul word [cs:flowx+si]          ; Breite * x / 32
 shr ax,1
 mov [cs:bx+A_X],ax
 mov ax,[cs:H]
 sub ax,31
 test cl,1
 jz .fy
 sub ax,4
.fy:
 SHL4 ax
 mov [cs:bx+A_Y],ax
 inc cx
 cmp cx,S_FLY-S_FLOW
 jb .f
 xor cx,cx                       ; zwei Schmetterlinge (nachts keiner)
.b:
 mov ax,cx
 add ax,S_FLY
 call slot_ptr
 call clear_slot
 cmp byte [cs:sky],2
 je .bn
 mov byte [cs:bx+A_TYPE],T_FLY
 mov ax,[cs:W]
 call rnd_ax
 SHL4 ax
 mov [cs:bx+A_X],ax
 mov word [cs:bx+A_VX],20
 mov ax,[cs:H]
 sub ax,110
 jcxz .b1
 neg word [cs:bx+A_VX]
 sub ax,34
.b1:
 SHL4 ax
 mov [cs:bx+A_Q],ax
 mov ax,cx
 mov dx,97
 mul dx
 mov [cs:bx+A_P],ax
.bn:
 inc cx
 cmp cx,S_FG-S_FLY
 jb .b
 xor cx,cx                       ; Schriftzug
.l:
 mov ax,cx
 add ax,S_LOGO
 call slot_ptr
 call clear_slot
 mov byte [cs:bx+A_TYPE],T_LOGO
 mov [cs:bx+A_P],cx
 mov ax,cx
 shl ax,1
 mov si,ax
 mov ax,[cs:W]
 sub ax,LOGOW
 sar ax,1
 add ax,[cs:logox+si]
 SHL4 ax
 mov [cs:bx+A_X],ax
 inc cx
 cmp cx,NLOGO
 jb .l
 mov ax,[cs:gh]                  ; halb ueber den Steinen
 shr ax,1
 add ax,[cs:gy]
 sub ax,16
 SHL4 ax
 mov [cs:logoy],ax
 ret

; Alles neu malen: Tafelzustand uebernehmen, ganzes Fenster als ein Rechteck
; zusammensetzen und die Leiste erneuern.
paint_all:
 mov byte [cs:full],0
 mov al,[cs:panelwant]
 mov [cs:panelon],al
 mov byte [cs:panelchg],0
 ; alles gilt als gezeichnet
 mov bx,slots
.l:
 call remember
 add bx,ASIZE
 cmp bx,SLOT(NS)
 jb .l
 mov bx,balls
.b:
 call ball_pos
 mov [cs:bx+B_OX],ax
 mov [cs:bx+B_OY],dx
 mov al,[cs:bx+B_SPR]
 mov [cs:bx+B_OSPR],al
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .b
 xor di,di
.c:
 mov byte [cs:cdirty+di],0
 inc di
 cmp di,NC
 jb .c
 call pad_look
 call pad_remember
 xor ax,ax
 mov bx,HUDH
 mov cx,[cs:W]
 mov dx,[cs:H]
 call draw_rect
 mov byte [cs:huddirty],0x8f
 call paint_hud
 cmp byte [cs:panelon],0
 je .r
 jmp paint_panel
.r:
 ret

; BX = Figur -> AX = x, DX = y, CX = Breite, SI = Hoehe; CF = 1: unsichtbar
; Rechteck einer Figur auf dem Schirm bestimmen: Bildgroesse aus der
; Bildtabelle, Position aus 1/16 Pixel in Pixel, an den Raendern
slot_rect:
 mov al,[cs:bx+A_SPR]
 cmp al,NOSPR
 je .no
 xor ah,ah
 shl ax,1
 mov si,ax
 mov si,[cs:sprtab+si]
 xor cx,cx
 mov cl,[cs:si]
 mov al,[cs:si+1]
 xor ah,ah
 mov si,ax
 mov dx,[cs:bx+A_Y]
 SAR4 dx
 mov ax,[cs:bx+A_CLIP]
 sub ax,dx
 jle .no
 cmp ax,si
 jge .full
 mov si,ax
.full:
 mov ax,[cs:bx+A_X]
 SAR4 ax
 clc
 ret
.no:
 stc
 ret

; Figur BX: ihr jetziges Aussehen als gezeichnet merken
; Aktuelles Rechteck und Bild einer Figur als gezeichnet merken.
remember:
 call slot_rect
 jnc .v
 xor cx,cx
.v:
 mov [cs:bx+A_OX],ax
 mov [cs:bx+A_OY],dx
 mov [cs:bx+A_OW],cx
 mov [cs:bx+A_OH],si
 mov ax,[cs:bx+A_SPR]            ; und A_MIR
 mov [cs:bx+A_OSPR],ax
 ret

; Alles, was sich geaendert hat, neu zeichnen
; Alle Veraenderungen eines Schritts zeichnen: Tafelwechsel, Figuren,
; Kugeln, Pad und schmutzige Steine. Jede geaenderte Stelle wird im
; Speicher neu zusammengesetzt und als ein Bitmap ausgegeben; das ist
; der Grund, warum nichts flackert: nie wird erst geloescht.
render_all:
 cmp byte [cs:panelchg],0
 je .np
 mov byte [cs:panelchg],0
 mov al,[cs:panelwant]
 cmp al,1
 je .pon
 cmp al,[cs:panelon]             ; Tafel weg: was darunter liegt, zeichnen
 je .np
 mov [cs:panelon],al
 mov ax,[cs:pnx0]
 mov bx,[cs:pny0]
 mov cx,[cs:pnx1]
 mov dx,[cs:pny1]
 call draw_rect
 jmp .np
.pon:
 mov [cs:panelon],al
 call paint_panel
.np:
 xor di,di
 xor bx,bx                       ; BX = Reihe, CX = Spalte
 xor cx,cx
.c:
 cmp byte [cs:cdirty+di],0
 je .n
 mov byte [cs:cdirty+di],0
 push bx
 push cx
 push di
 mov ax,bx
 mul word [cs:sth]
 add ax,[cs:gy]
 mov bx,ax
 mov ax,cx
 mul word [cs:stw]
 add ax,[cs:gx]
 mov cx,ax
 add cx,[cs:stw]
 mov dx,bx
 add dx,[cs:sth]
 call draw_rect
 pop di
 pop cx
 pop bx
.n:
 inc di
 inc cx
 cmp cx,COLS
 jb .c
 xor cx,cx
 inc bx
 cmp bx,MAXROWS
 jb .c
 call render
 call render_pad
; Kugeln
 mov bx,balls
.b:
 call ball_pos                   ; AX, DX
 cmp ax,[cs:bx+B_OX]
 jne .chg
 cmp ax,NOX
 je .bn
 cmp dx,[cs:bx+B_OY]
 jne .chg
 mov cl,[cs:bx+B_SPR]
 cmp cl,[cs:bx+B_OSPR]
 je .bn
.chg:
 mov cl,[cs:bx+B_SPR]
 mov [cs:bx+B_OSPR],cl
 mov cx,[cs:bx+B_OX]
 mov si,[cs:bx+B_OY]
 mov [cs:bx+B_OX],ax
 mov [cs:bx+B_OY],dx
 push bx
 cmp cx,NOX
 je .one
 cmp ax,NOX
 je .old
 mov di,ax                       ; nah beieinander: ein Rechteck
 sub di,cx
 add di,36
 cmp di,72
 ja .two
 mov di,dx
 sub di,si
 add di,36
 cmp di,72
 ja .two
 cmp ax,cx
 jle .m1
 xchg ax,cx
.m1:
 cmp dx,si
 jle .m2
 xchg dx,si
.m2:
 mov bx,dx
 mov dx,si
 add cx,14
 add dx,14
 call draw_rect
 jmp .bd
.two:
 push ax
 push dx
 mov ax,cx
 mov dx,si
 call .spot
 pop dx
 pop ax
 jmp .one
.old:
 mov ax,cx
 mov dx,si
.one:
 call .spot
.bd:
 pop bx
.bn:
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .b
 ret
.spot:                             ; 14 x 14 ab AX, DX
 mov bx,dx
 mov cx,ax
 add cx,14
 add dx,14
 jmp draw_rect

; BX = Kugel -> AX, DX = linke obere Ecke (Pixel), AX = NOX: unsichtbar.
; Das Bild haengt nur vom Ort ab: Kuller rollt.
; Bildschirmrechteck einer Kugel bestimmen; freie Kugeln haben keins.
ball_pos:
 cmp byte [cs:bx+B_ST],0
 je .no
 mov ax,[cs:bx+B_X]
 SAR4 ax
 push ax
 mov cx,ax
 shr cx,1
 shr cx,1
 shr cx,1
 and cl,7
 cmp byte [cs:bx+B_ST],2
 jne .roll
 xor cl,cl                       ; auf dem Pad lacht sie geradeaus
.roll:
 add cl,SP_BALL0
 mov [cs:bx+B_SPR],cl
 pop ax
 sub ax,7
 mov dx,[cs:bx+B_Y]
 SAR4 dx
 sub dx,7
 ret
.no:
 mov ax,NOX
 xor dx,dx
 ret

; ---- Pad: Aussehen in pf* festhalten; nur bei Aenderung zeichnen
; Aussehen des Pads bestimmen: Lage, Breite und Gesicht (normal, traurig
; nach Verlust, froehlich bei Geschenk).
pad_look:
 mov ax,[cs:px]
 mov [cs:pfx],ax
 mov ax,[cs:pw]
 mov [cs:pfw],ax
 mov cx,[cs:clk]
 xor bx,bx                       ; BL = Blick, BH = Zustand
 mov ax,[cs:balls+B_X]
 SAR4 ax
 sub ax,[cs:px]
 mov dx,[cs:pw]
 shr dx,1
 sub ax,dx
 cmp ax,-24
 jl .g
 inc bx
 cmp ax,24
 jle .g
 inc bx
.g:
 and cx,127
 cmp cx,5
 jae .nb
 mov bl,3                        ; blinzeln
.nb:
 cmp byte [cs:sadt],0
 je .ns
 mov bh,1                        ; traurig
.ns:
 cmp byte [cs:mode],M_OVER
 jne .no
 mov bh,1
.no:
 cmp byte [cs:squash],0
 je .nq
 or bh,2                         ; federt, Mund auf
.nq:
 mov ax,[cs:px]                  ; Schuhe trippeln
 test al,8
 jz .nf
 or bh,4
.nf:
 cmp byte [cs:mode],M_CLEAR      ; und tanzen, wenn es geschafft ist
 jne .r
 test byte [cs:clk],8
 jz .r
 xor bh,4+2
.r:
 mov [cs:pfl],bx
 ret
; Gezeichnete Padlage merken, damit render_pad beim naechsten Schritt nur
; die Differenz aus altem und neuem Rechteck neu zusammensetzt..
pad_remember:
 mov ax,[cs:pfx]
 mov [cs:pox],ax
 mov ax,[cs:pfw]
 mov [cs:pow],ax
 mov ax,[cs:pfl]
 mov [cs:pol],ax
 ret
; Pad nur neu zeichnen, wenn es sich bewegt oder sein Aussehen geaendert
; hat; sonst bleibt das Bild stehen und kostet keine Zeit..
render_pad:
 call pad_look
 mov ax,[cs:pfx]
 cmp ax,[cs:pox]
 jne .chg
 mov cx,[cs:pfw]
 cmp cx,[cs:pow]
 jne .chg
 mov cx,[cs:pfl]
 cmp cx,[cs:pol]
 jne .chg
 ret
.chg:
 mov cx,ax
 add cx,[cs:pfw]
 mov di,[cs:pox]
 mov dx,di
 add dx,[cs:pow]
 cmp ax,di
 jle .a
 xchg ax,di
.a:
 cmp cx,dx
 jge .b
 mov cx,dx
.b:
 push ax
 push cx
 call pad_remember
 pop cx
 pop ax
 sub ax,2
 add cx,2
 mov bx,[cs:padtop]
 mov dx,bx
 sub bx,4
 add dx,PADH+10
 jmp draw_rect

; Alle Figuren, die sich geaendert haben, neu zeichnen
; Alle Figuren der Reihe nach (hinten nach vorn) pruefen: hat sich Bild oder
; Lage geaendert, altes und neues Rechteck neu zusammen- setzen.
render:
 mov bx,slots
.l:
 call slot_rect
 jnc .vis
 cmp word [cs:bx+A_OW],0
 je .n                           ; war und ist unsichtbar
 xor cx,cx
.vis:
 or cx,cx
 jnz .there
 jmp .old
.there:
 cmp word [cs:bx+A_OW],0
 je .new
 mov di,[cs:bx+A_SPR]
 cmp di,[cs:bx+A_OSPR]
 jne .chg
 cmp ax,[cs:bx+A_OX]
 jne .chg
 cmp dx,[cs:bx+A_OY]
 jne .chg
 cmp si,[cs:bx+A_OH]
 je .n
.chg:
 ; weit auseinander: beide Stellen einzeln
 mov di,ax
 sub di,[cs:bx+A_OX]
 add di,30
 cmp di,60
 ja .both
 mov di,dx
 sub di,[cs:bx+A_OY]
 add di,30
 cmp di,60
 ja .both
 ; gemeinsames Rechteck
 add cx,ax                       ; CX, SI = rechts, unten
 add si,dx
 mov di,[cs:bx+A_OX]
 cmp ax,di
 jle .u1
 mov ax,di
.u1:
 add di,[cs:bx+A_OW]
 cmp cx,di
 jge .u2
 mov cx,di
.u2:
 mov di,[cs:bx+A_OY]
 cmp dx,di
 jle .u3
 mov dx,di
.u3:
 add di,[cs:bx+A_OH]
 cmp si,di
 jge .u4
 mov si,di
.u4:
 push bx
 push ax
 push dx
 push cx
 push si
 call remember
 pop dx
 pop cx
 pop bx
 pop ax
 call draw_rect
 pop bx
 jmp .n
.new:
 push bx
 call remember
 call draw_old
 pop bx
 jmp .n
.old:
 push bx
 call .oldpos
 call remember_only
 pop bx
 jmp .n
.both:
 push bx
 call .oldpos
 pop bx
 push bx
 call remember
 call draw_old
 pop bx
.n:
 add bx,ASIZE
 cmp bx,SLOT(NS)
 jae .r
 jmp .l
.r:
 ret
.oldpos:
 push bx
 call draw_old
 pop bx
 ret
remember_only:
 jmp remember

; Gemerktes Rechteck der Figur BX zeichnen
; Das gemerkte alte Rechteck einer Figur neu zusammensetzen, damit ihr
; bisheriges Bild vom Schirm verschwindet, ohne dass es blitzt..
draw_old:
 mov ax,[cs:bx+A_OX]
 mov cx,ax
 add cx,[cs:bx+A_OW]
 mov dx,[cs:bx+A_OY]
 mov si,dx
 add dx,[cs:bx+A_OH]
 mov bx,si

; AX, BX, CX, DX = links, oben, rechts, unten (ausschliesslich):
; zuschneiden, die Tafel aussparen, zeichnen
; Ein Rechteck des Spielfelds neu aufbauen: an den Raendern deckeln, in
; Kacheln zerlegen (tiles).
draw_rect:
 or ax,ax
 jns .c1
 xor ax,ax
.c1:
 cmp bx,HUDH
 jge .c2
 mov bx,HUDH
.c2:
 cmp cx,[cs:W]
 jle .c3
 mov cx,[cs:W]
.c3:
 cmp dx,[cs:H]
 jle .c4
 mov dx,[cs:H]
.c4:
 cmp ax,cx
 jge .r
 cmp bx,dx
 jge .r
 and ax,0xfffe
 inc cx
 and cx,0xfffe
 cmp byte [cs:panelon],0
 je tiles
 cmp cx,[cs:pnx0]
 jle tiles
 cmp ax,[cs:pnx1]
 jge tiles
 cmp dx,[cs:pny0]
 jle tiles
 cmp bx,[cs:pny1]
 jge tiles
 cmp bx,[cs:pny0]                ; darueber
 jge .p1
 push ax
 push cx
 push dx
 mov dx,[cs:pny0]
 call tiles
 pop dx
 pop cx
 pop ax
 mov bx,[cs:pny0]
.p1:
 cmp dx,[cs:pny1]                ; darunter
 jle .p2
 push ax
 push bx
 push cx
 mov bx,[cs:pny1]
 call tiles
 pop cx
 pop bx
 pop ax
 mov dx,[cs:pny1]
.p2:
 cmp ax,[cs:pnx0]                ; links
 jge .p3
 push bx
 push cx
 push dx
 mov cx,[cs:pnx0]
 call tiles
 pop dx
 pop cx
 pop bx
.p3:
 cmp cx,[cs:pnx1]                ; rechts
 jle .r
 mov ax,[cs:pnx1]
 jmp tiles
.r:
 ret

; in Stuecken von hoechstens MAXR x MAXR
; Grosses Rechteck in Teilbilder hoechstens MAXR mal MAXR zerlegen, weil der
; Zusammensetz-Puffer nicht groesser ist.
tiles:
 mov [cs:tl0],ax
 mov [cs:reg_y],bx
 mov [cs:tl1],cx
 mov [cs:tl2],dx
.row:
 mov ax,[cs:tl2]
 sub ax,[cs:reg_y]
 jle .r
 cmp ax,MAXR
 jle .h
 mov ax,MAXR
.h:
 mov [cs:chh],ax
 mov ax,[cs:tl0]
 mov [cs:reg_x],ax
.col:
 mov ax,[cs:tl1]
 sub ax,[cs:reg_x]
 jle .next
 cmp ax,MAXR
 jle .w
 mov ax,MAXR
.w:
 mov [cs:cw],ax
 call compose
 add word [cs:reg_x],MAXR
 jmp .col
.next:
 add word [cs:reg_y],MAXR
 jmp .row
.r:
 ret

; Ausschnitt reg_x, reg_y, cw x chh zusammensetzen und zeichnen
; Ein Teilbild im Speicher zusammensetzen: erst Hintergrund (Himmel,
; Huegel, Wiese), dann Steine, Pad, Figuren und Kugeln in Malreihen-
; folge, jeweils nur der Ausschnitt, der ins Teilbild faellt.
; Erst das fertige Bild geht auf den Schirm, deshalb flackert nichts.
compose:
 push es
 mov es,[cs:gseg]
 cld
 mov ax,[cs:reg_x]
 add ax,[cs:cw]
 mov [cs:reg_x1],ax
 mov ax,[cs:reg_y]
 add ax,[cs:chh]
 mov [cs:reg_y1],ax
 call put_bg
 mov bx,slots
.l:
 cmp byte [cs:bx+A_SPR],NOSPR
 je .n
 call put_slot
.n:
 add bx,ASIZE
 cmp bx,SLOT(S_FG)
 jb .l
 push bx
 call put_cells
 call put_pad
 pop bx
.f:
 cmp byte [cs:bx+A_SPR],NOSPR
 je .fn
 call put_slot
.fn:
 add bx,ASIZE
 cmp bx,SLOT(NS)
 jb .f
 mov bx,balls
.b:
 cmp byte [cs:bx+B_ST],0
 je .bn
 call ball_pos
 mov cx,ax
 push bx
 mov al,[cs:bx+B_SPR]
 xor ah,ah
 mov si,identity
 call put_spr
 pop bx
.bn:
 add bx,BSIZE
 cmp bx,balls+MAXB*BSIZE
 jb .b
 call pack
 pop es
; Fertiges Teilbild als Bitmap ausgeben: erst in 4-Bit-Zeilen packen (pack),
; dann mit einem GrDrawBitmap an die Fensterposition setzen..
blit:
 mov ax,[cs:reg_x]
 mov bx,[cs:reg_y]
 call to_screen
 mov di,[cs:gstate]
 push ds
 push di
 mov ds,[cs:gseg]
 mov si,O_BMP
 xor dx,dx
 xor cx,cx
 KCALL 326                       ; GrDrawBitmap
 pop di
 pop ds
 ret

; AX, BX: Spielfeld -> Fenster
; Spielfeld-Pixel in Fenster-Punkte umrechnen: bei Doppelpixeln verdoppeln.
to_screen:
 cmp word [cs:scale],1
 je .s
 shl ax,1
 shl bx,1
.s:
 add ax,[cs:ox0]
 add bx,[cs:oy0]
 ret

; Bild AL, AH = gespiegelt, bei CX, DX (Pixel), Farbtabelle SI
; Einzelnes Bild an einer Stelle in den Zusammensetz-Puffer setzen, ueber
; eine Hilfsfigur (tmpslot).
put_spr:
 mov bx,tmpslot
 mov [cs:bx+A_SPR],al
 mov [cs:bx+A_MIR],ah
 mov [cs:bx+A_MAP],si
 SHL4 cx
 SHL4 dx
 mov [cs:bx+A_X],cx
 mov [cs:bx+A_Y],dx
 jmp put_slot

; Himmel, Huegel und Wiese in O_COMP
; Hintergrund eines Teilbilds fuellen: je Zeile Himmelsfarbe mit Rasterung,
; unter der Huegellinie Huegel- und Wiesenfarben je Spalte.
put_bg:
 push ds
 push es
 pop ds
 mov di,O_COMP
 mov bp,[cs:reg_y]
.row:
 mov si,bp
 shl si,1
 mov ax,[si+O_SKY]               ; reg_x ist immer gerade
 cmp bp,[cs:hilltop]
 jge .hill
 mov cx,[cs:cw]
 shr cx,1
 rep stosw
 jmp .next
.hill:
 mov si,[cs:reg_x]
 shl si,1
 shl si,1
 add si,O_HILL
 mov dx,ax                       ; DX = Himmel der Zeile
 mov cx,[cs:cw]
 mov bx,bp                       ; BL Bit 0 = Raster
.px:
 cmp bp,[si+2]
 jge .grass
 cmp bp,[si]
 jge .hl
 mov al,dl
 jmp .put
.hl:
 mov ax,[cs:colh]
 jmp .dith
.grass:
 mov ax,[cs:cole]                ; oberste Zeile: Kante
 je .put
 mov ax,[cs:colg]
.dith:
 test bl,1
 jz .put
 mov al,ah
.put:
 stosb
 xchg dl,dh
 inc bx
 add si,4
 loop .px
.next:
 inc bp
 cmp bp,[cs:reg_y1]
 jb .row
 pop ds
 ret

; Rechteck AX, BX bis CX, DX (ausschliesslich, Pixel des Spielfelds) in O_COMP,
; Farben [fc] (gerade x+y) und [fc+1]. Erhaelt SI, DI, BP.
; Gefuelltes Rechteck in den Puffer, an den Teilbildraendern beschnitten.
frect:
 cmp ax,[cs:reg_x]
 jge .a
 mov ax,[cs:reg_x]
.a:
 cmp bx,[cs:reg_y]
 jge .b
 mov bx,[cs:reg_y]
.b:
 cmp cx,[cs:reg_x1]
 jle .c
 mov cx,[cs:reg_x1]
.c:
 cmp dx,[cs:reg_y1]
 jle .d
 mov dx,[cs:reg_y1]
.d:
 sub cx,ax
 jle .r
 sub dx,bx
 jle .r
 push di
 push bp
 push si
 mov si,cx                       ; SI = Breite
 mov bp,dx                       ; BP = Zeilen
 mov cx,ax
 add cx,bx                       ; Raster der ersten Stelle
 push cx
 sub bx,[cs:reg_y]
 sub ax,[cs:reg_x]
 mov di,ax
 mov ax,bx
 mul word [cs:cw]
 add di,ax
 pop cx
 mov ax,[cs:fc]
 test cl,1
 jz .row
 xchg al,ah
.row:
 mov cx,si
 push di
 shr cx,1
 rep stosw
 jnc .e
 stosb
.e:
 pop di
 add di,[cs:cw]
 xchg al,ah
 dec bp
 jnz .row
 pop si
 pop bp
 pop di
.r:
 ret

; FR x0,y0,x1,y1 : Rechteck, die Raender bezogen auf die Variablen rx, ry
%macro FR 4
 mov ax,[cs:rx]
 mov cx,ax
 mov bx,[cs:ry]
 mov dx,bx
 add ax,%1
 add bx,%2
 add cx,%3
 add dx,%4
 call frect
%endmacro
; FF: dasselbe fuer Gesichter, bei facek = 1 doppelt so gross
%macro FF 4
 mov ax,%1
 mov bx,%2
 mov cx,%3
 mov dx,%4
 call fface
%endmacro
%macro FCOL 1
 mov word [cs:fc],(%1)*0x101
%endmacro

; Gesicht auf Stein oder Pad setzen: Augen und Mund aus kleinen Rechtecken,
; Blickrichtung je nach facek.
fface:
 cmp byte [cs:facek],0
 je .n
 shl ax,1
 shl bx,1
 shl cx,1
 shl dx,1
.n:
 add ax,[cs:rx]
 add cx,[cs:rx]
 add bx,[cs:ry]
 add dx,[cs:ry]
 jmp frect

; Die Steine, die den Ausschnitt beruehren
; Alle Steine, die ins Teilbild ragen, hineinzeichnen.
put_cells:
 mov ax,[cs:reg_y]
 sub ax,[cs:gy]
 jns .y0
 xor ax,ax
.y0:
 xor dx,dx
 div word [cs:sth]
 mov [cs:pr],ax
.row:
 mov ax,[cs:pr]
 cmp ax,[cs:rows]
 jae .r
 mul word [cs:sth]
 add ax,[cs:gy]
 cmp ax,[cs:reg_y1]
 jge .r
 mov [cs:py],ax
 mov ax,[cs:reg_x]
 sub ax,[cs:gx]
 jns .x0
 xor ax,ax
.x0:
 xor dx,dx
 div word [cs:stw]
 mov [cs:pc],ax
.col:
 mov ax,[cs:pc]
 cmp ax,COLS
 jae .nrow
 mul word [cs:stw]
 add ax,[cs:gx]
 cmp ax,[cs:reg_x1]
 jge .nrow
 mov [cs:pcx],ax
 mov ax,[cs:pr]
 mov cx,COLS
 mul cx
 add ax,[cs:pc]
 mov di,ax
 cmp byte [cs:ctype+di],0
 je .n
 cmp byte [cs:cgrow+di],0
 je .n
 call put_brick
.n:
 inc word [cs:pc]
 jmp .col
.nrow:
 inc word [cs:pr]
 jmp .row
.r:
 ret

; Stein DI im Feld pcx, py. Beim Aufbau waechst er aus der Mitte.
; Einen Stein aus Rechtecken zeichnen: Flaeche mit Rasterfarben, Licht-
; und Schattenkante, Gesicht, beim Wachsen nur der schon gewachsene
; Teil. Silber und Geschenk haben eigene Farben bzw. ein Zeichen.
; Weil gerechnet statt kopiert wird, passt der Stein in jede Groesse.
put_brick:
 mov bl,[cs:cgrow+di]
 xor bh,bh
 mov cl,[cs:growtab+bx]          ; fehlender Rand in 1/16
 xor ch,ch
 mov ax,[cs:stw]
 mul cx
 SHR4 ax
 mov bx,[cs:pcx]
 add bx,ax
 mov [cs:rx],bx
 shl ax,1
 mov bx,[cs:stw]
 dec bx
 sub bx,ax
 mov [cs:bkw],bx
 mov ax,[cs:sth]
 mul cx
 SHR4 ax
 mov bx,[cs:py]
 add bx,ax
 mov [cs:ry],bx
 shl ax,1
 mov bx,[cs:sth]
 dec bx
 sub bx,ax
 mov [cs:bkh],bx
 cmp bx,4
 jge .ok
 ret
.ok:
 mov al,[cs:ctype+di]
 xor ah,ah
 dec ax
 shl ax,1
 shl ax,1
 mov si,ax
 add si,brickcol                 ; SI = Farben: Flaeche (2), Licht, Schatten
 mov al,[cs:si+3]                ; Schatten mit runden Ecken
 mov ah,al
 mov [cs:fc],ax
 FR 1,0,[cs:bkw],[cs:bkh]
 FR 0,1,[cs:bkw],[cs:bkh]
 dec word [cs:bkw]
 dec word [cs:bkh]
 mov al,[cs:si+2]                ; Lichtkante oben und links
 mov ah,al
 mov [cs:fc],ax
 FR 1,0,[cs:bkw],[cs:bkh]
 FR 0,1,[cs:bkw],[cs:bkh]
 mov ax,[cs:si]
 cmp byte [cs:cfx+di],0          ; getroffen: Silber blitzt
 je .nof
 cmp byte [cs:ctype+di],K_SILV
 jne .nof
 mov ax,0x0f0f
.nof:
 mov [cs:fc],ax
 dec word [cs:bkw]
 dec word [cs:bkh]
 FR 2,2,[cs:bkw],[cs:bkh]
 cmp byte [cs:cgrow+di],FULLG
 jae .whole
 ret
.whole:
 FCOL 15                         ; Glanz
 mov ax,[cs:bkw]
 shr ax,1
 shr ax,1
 add ax,4
 mov [cs:tmp],ax
 FR 4,2,[cs:tmp],3
 cmp byte [cs:ctype+di],K_GIFT
 jne .face
 FCOL 14                         ; Geschenkband
 FR 5,0,9,[cs:bkh]
 mov ax,[cs:bkw]
 sub ax,4
 mov [cs:tmp],ax
 sub ax,4
 mov [cs:tmp2],ax
 FR [cs:tmp2],0,[cs:tmp],[cs:bkh]
.face:
 cmp word [cs:bkw],25            ; zu klein fuer ein Gesicht
 jge .f1
 ret
.f1:
 mov ax,[cs:bkw]                 ; rx, ry = Mitte
 shr ax,1
 inc ax
 add [cs:rx],ax
 mov ax,[cs:bkh]
 shr ax,1
 inc ax
 add [cs:ry],ax
 mov byte [cs:facek],0           ; grosse Steine: Gesicht doppelt so gross
 cmp word [cs:sth],25
 jb .one
 cmp word [cs:stw],46
 jb .one
 inc byte [cs:facek]
.one:
 cmp byte [cs:ctype+di],K_SILV
 jne .awake
 cmp byte [cs:chp+di],2
 je .sleep
 FCOL 8                          ; ein Riss, jetzt ist er wach
 FF -12,-5,-11,-2
 FF -13,-2,-12,1
 FF -12,1,-11,4
 jmp .awake
.sleep:
 FCOL 0                          ; Silber schlaeft noch
 FF -8,-1,-3,0
 FF 3,-1,8,0
 FF -1,3,2,4
 ret
.awake:
 cmp byte [cs:cfx+di],0
 jne .blink
 FCOL 15
 FF -7,-5,-2,2
 FF 2,-5,7,2
 FCOL 0
 mov al,[cs:cface+di]
 xor ah,ah
 add ax,-7                       ; Pupillen: links, Mitte, rechts
 mov [cs:tmp],ax
 add ax,3
 mov [cs:tmp2],ax
 FF [cs:tmp],-3,[cs:tmp2],1
 mov ax,[cs:tmp]
 add ax,9
 mov [cs:tmp],ax
 add ax,3
 mov [cs:tmp2],ax
 FF [cs:tmp],-3,[cs:tmp2],1
 jmp .mouth
.blink:
 FCOL 0
 FF -7,-1,-2,0
 FF 2,-1,7,0
.mouth:
 FF -3,3,-2,4
 FF 2,3,3,4
 FF -2,4,2,5
 ret

; ---- Pad "Hopsa" in O_COMP: Zustand pfx, pfw, pfl
; Pad aus Rechtecken zeichnen: Koerper mit Licht und Schatten, Gesicht in
; der Mitte.
put_pad:
 mov ax,[cs:padtop]
 sub ax,4
 cmp ax,[cs:reg_y1]
 jge .no
 add ax,PADH+14
 cmp ax,[cs:reg_y]
 jle .no
 mov ax,[cs:pfx]
 cmp ax,[cs:reg_x1]
 jge .no
 add ax,[cs:pfw]
 cmp ax,[cs:reg_x]
 jg .do
.no:
 ret
.do:
 mov ax,[cs:pfx]                 ; Schuhe
 mov cx,[cs:pfw]
 shr cx,1
 add ax,cx
 mov [cs:rx],ax
 mov ax,[cs:padtop]
 add ax,PADH
 mov [cs:ry],ax
 mov cx,3                        ; ein Fuss oben, einer unten
 xor dx,dx
 test byte [cs:pfl+1],4
 jz .s
 xchg cx,dx
.s:
 mov [cs:tmp],cx
 mov [cs:tmp2],dx
 sub word [cs:rx],20
 call .shoe
 add word [cs:rx],24
 mov ax,[cs:tmp2]
 mov [cs:tmp],ax
 call .shoe
 ; Koerper
 mov ax,[cs:pfx]
 mov [cs:rx],ax
 mov ax,[cs:padtop]
 test byte [cs:pfl+1],2
 jz .q
 add ax,2                        ; federt nach unten
.q:
 mov [cs:ry],ax
 mov di,[cs:pfw]
 FCOL 0
 lea si,[di-3]                   ; schwarzer Umriss, Ecken rund
 FR 3,0,si,PADH
 lea si,[di-1]
 FR 1,2,si,PADH-2
 FR 0,4,di,PADH-4
 mov word [cs:fc],0x0c0e         ; Flaeche orange
 lea si,[di-4]
 FR 4,1,si,PADH-1
 lea si,[di-2]
 FR 2,3,si,PADH-3
 lea si,[di-1]
 FR 1,4,si,PADH-4
 FCOL 14
 lea si,[di-10]
 FR 10,2,si,4
 FCOL 12                         ; rote Kappen
 FR 3,2,11,PADH-2
 FR 1,4,11,PADH-4
 lea si,[di-11]
 mov [cs:tmp],si
 lea si,[di-3]
 FR [cs:tmp],2,si,PADH-2
 lea si,[di-1]
 FR [cs:tmp],4,si,PADH-4
 FCOL 15
 FR 4,3,9,5
 lea si,[di-9]
 mov [cs:tmp],si
 lea si,[di-4]
 FR [cs:tmp],3,si,5
 ; Gesicht in der Mitte, die Augen ragen heraus
 mov ax,di
 shr ax,1
 add [cs:rx],ax
 FCOL 0
 FR -13,-3,-1,8
 FR 1,-3,13,8
 FR -11,-4,-3,9
 FR 3,-4,11,9
 mov bl,[cs:pfl]
 cmp bl,3
 je .blink
 FCOL 15
 FR -12,-2,-2,7
 FR 2,-2,12,7
 FR -11,-3,-3,8
 FR 3,-3,11,8
 FCOL 1
 mov al,[cs:pfl]                 ; Blick 0..2
 mov cl,3
 mul cl
 sub ax,12
 mov [cs:tmp],ax
 add ax,4
 mov [cs:tmp2],ax
 FR [cs:tmp],0,[cs:tmp2],5
 mov ax,[cs:tmp]
 add ax,14
 mov [cs:tmp],ax
 add ax,4
 mov [cs:tmp2],ax
 FR [cs:tmp],0,[cs:tmp2],5
 jmp .mouth
.blink:
 FCOL 14
 FR -12,-2,-2,7
 FR 2,-2,12,7
 FCOL 0
 FR -11,3,-3,4
 FR 3,3,11,4
.mouth:
 FCOL 0
 test byte [cs:pfl+1],1
 jnz .sad
 test byte [cs:pfl+1],2
 jnz .open
 FR -4,9,-3,11
 FR 3,9,4,11
 FR -3,11,3,12
 ret
.open:
 FR -3,9,3,PADH-1
 FCOL 4
 FR -2,10,2,PADH-2
 ret
.sad:
 FR -3,10,3,11
 FR -4,11,-3,PADH-1
 FR 3,11,4,PADH-1
 ret
.shoe:                             ; 16 x 7 bei rx, ry + 1 - tmp
 mov ax,[cs:tmp]
 neg ax
 inc ax
 push word [cs:ry]
 add [cs:ry],ax
 FCOL 0
 FR 1,-1,15,7
 FR 0,1,16,6
 FCOL 9
 FR 1,0,15,5
 FCOL 11
 FR 3,1,8,2
 FCOL 15
 FR 1,5,15,6
 pop word [cs:ry]
 ret

; Figur BX in O_COMP, auf den Ausschnitt zugeschnitten. ES = Speicherblock
; Figurenbild in den Puffer kopieren: durchsichtige Pixel (TRANSP)
; auslassen, bei Spiegelung rueckwaerts lesen.
put_slot:
 call slot_rect
 jc .no
 sub ax,[cs:reg_x]
 cmp ax,[cs:cw]
 jge .no
 mov di,ax
 add di,cx
 jle .no
 sub dx,[cs:reg_y]
 cmp dx,[cs:chh]
 jge .no
 mov di,dx
 add di,si
 jg .do
.no:
 ret
.do:
 mov [cs:sx],ax
 mov [cs:sy],dx
 mov [cs:swid],cx
 mov [cs:srows],si
 push bx
 mov al,[cs:bx+A_MIR]
 mov [cs:mirror],al
 mov ax,[cs:bx+A_MAP]
 mov [cs:rmap],ax
 mov al,[cs:bx+A_SPR]
 xor ah,ah
 mov si,ax
 shl si,1
 mov si,[cs:sprtab+si]
 add si,2
.row:
 mov dx,[cs:sy]
 cmp dx,[cs:chh]
 jge .done
 xor cx,cx
 mov cl,[cs:si]
 inc si
 or dx,dx
 jns .draw
 add si,cx                       ; Zeile liegt darueber
 jmp .nextrow
.draw:
 jcxz .nextrow
 mov [cs:runs],cx
 mov ax,dx
 mul word [cs:cw]
 mov [cs:rowbase],ax
 xor bp,bp                       ; BP = Stelle in der Bildzeile
.run:
 mov al,[cs:si]
 inc si
 mov cl,al
 and cx,15
 inc cx
 mov di,bp
 add bp,cx
 xor bx,bx
 mov bl,al
 SHR4 bl
 cmp bl,TRANSP
 je .nx
 add bx,[cs:rmap]
 mov al,[cs:bx]
 cmp byte [cs:mirror],0
 je .f
 mov di,[cs:swid]
 sub di,bp
.f:
 add di,[cs:sx]
 mov dx,di
 add dx,cx
 or di,di
 jns .a
 xor di,di
.a:
 cmp dx,[cs:cw]
 jle .b
 mov dx,[cs:cw]
.b:
 mov cx,dx
 sub cx,di
 jle .nx
 add di,[cs:rowbase]
 rep stosb
.nx:
 dec word [cs:runs]
 jnz .run
.nextrow:
 inc word [cs:sy]
 dec word [cs:srows]
 jnz .row
.done:
 pop bx
 ret

; O_COMP -> 4-Bit-Bitmap bei O_BMP, ein- oder zweifach
; Zusammengesetztes Teilbild (ein Byte je Pixel) in das Bitmap-Format von
; GEOS packen: Kopf mit Breite/Hoehe und je zwei Pixel ein Byte.
pack:
 push ds
 push bp
 push es
 pop ds
 mov di,O_BMP
 mov ax,[cs:cw]
 mul word [cs:scale]
 stosw
 mov ax,[cs:chh]
 mul word [cs:scale]
 stosw
 mov ax,0x0100                   ; unkomprimiert, BMF_4BIT
 stosw
 mov si,O_COMP
 mov dx,[cs:chh]
 mov cl,4
 cmp word [cs:scale],1
 jne .double
.row:
 mov bp,[cs:cw]
 shr bp,1
.px:
 lodsw
 shl al,cl
 or al,ah
 stosb
 dec bp
 jnz .px
 dec dx
 jnz .row
 jmp .r
.double:
 push di
 mov bp,[cs:cw]
.dpx:
 lodsb
 mov ah,al
 shl al,cl
 or al,ah
 stosb
 dec bp
 jnz .dpx
 pop bx
 push si
 mov si,bx
 mov cx,[cs:cw]
 rep movsb
 pop si
 mov cl,4
 dec dx
 jnz .double
.r:
 pop bp
 pop ds
 ret

; Bild AL einzeln auf Farbe AH bei CX, DX (Spielfeld, auch Leiste und Tafel)
; Kleines Bild direkt auf den Schirm setzen, etwa Herzen in der Leiste.
icon:
 mov bx,tmpslot
 mov [cs:bx+A_SPR],al
 mov byte [cs:bx+A_MIR],0
 mov word [cs:bx+A_MAP],identity
 mov [cs:reg_x],cx
 mov [cs:reg_y],dx
 mov al,ah
 push ax
 SHL4 cx
 SHL4 dx
 mov [cs:bx+A_X],cx
 mov [cs:bx+A_Y],dx
 call slot_rect
 mov [cs:cw],cx
 mov [cs:chh],si
 mov ax,cx
 mul si
 mov cx,ax
 pop ax
 push es
 mov es,[cs:gseg]
 cld
 xor di,di
 rep stosb
 call put_slot
 call pack
 pop es
 jmp blit

; ---- GEOS-Aufrufe, die DI (GState) erhalten
; Fuellfarbe fuer direkte Rechtecke setzen (Leiste, Tafel, Info).
set_area:
 push di
 xor ah,ah
 KCALL 355                       ; GrSetAreaColor
 pop di
 ret
; Textfarbe im aktuellen Grafikzustand setzen; getrennt von der Fuellfarbe,
; weil GEOS beides unabhaengig fuehrt..
set_text_color:
 mov di,[cs:gstate]
 push di
 xor ah,ah
 KCALL 359                       ; GrSetTextColor
 pop di
 ret
; Rechteck direkt auf den Schirm fuellen (nicht ueber den Puffer).
fill_rect:
 push di
 KCALL 336                       ; GrFillRect
 pop di
 ret

; Rechteck in Farbe [col], Spielfeld-Koordinaten AX, BX, CX, DX
; Rahmen mit Licht- und Schattenkante direkt zeichnen, fuer Tafel und
; Leiste.
box:
 push cx
 push dx
 push ax
 push bx
 mov al,[cs:col]
 mov di,[cs:gstate]
 call set_area
 pop bx
 pop ax
 call to_screen
 mov si,ax
 mov dx,bx
 pop bx
 pop ax
 push dx
 call to_screen
 mov cx,ax
 mov ax,si
 mov dx,bx
 pop bx
 dec cx                          ; GrFillRect fuellt bis einschliesslich
 dec dx                          ; der rechten unteren Ecke
 jmp fill_rect

; Berkeley 12 (doppelt: 24)
; Berkeley in 12 Punkt (mal Massstab) einstellen und die passende
; Breitentabelle merken, damit center_at richtig zentriert..
font12:
 mov ax,12
 mul word [cs:scale]
 mov dx,ax
 xor ah,ah
 mov cx,FONT_UI
 mov di,[cs:gstate]
 push di
 KCALL 366                       ; GrSetFont
 pop di
 push di
 xor al,al
 mov ah,0xff
 KCALL 362                       ; GrSetTextStyle
 pop di
 ret

; buf bei AX, BX (Spielfeld)
; Text aus dem Puffer buf an Spielfeld-Koordinaten ausgeben; to_screen
; rechnet in Fenster-Punkte um, text_abs macht die eigentliche Ausgabe..
text:
 call to_screen
; Text aus buf direkt an Fenster-Punkten ausgeben.
text_abs:
 mov cx,[cs:blen]
 jcxz .r
 mov si,buf
 mov di,[cs:gstate]
 push ds
 push cs
 pop ds
 KCALL 330                       ; GrDrawText
 pop ds
.r:
 ret

; buf um AX herum zentriert, BX = y im Spielfeld
; Text aus buf mittig um einen Punkt ausgeben: Breite aus der Berkeley-
; Tabelle summieren und um die halbe Breite versetzt starten..
center_at:
 call to_screen
 push ax
 push bx
 xor dx,dx
 xor si,si
.w:
 cmp si,[cs:blen]
 jae .e
 mov bl,[cs:buf+si]
 xor bh,bh
 sub bx,0x20
 mov al,[cs:bw12+bx]
 xor ah,ah
 add dx,ax
 inc si
 jmp .w
.e:
 mov ax,dx
 mul word [cs:scale]
 shr ax,1
 mov cx,ax
 pop bx
 pop ax
 sub ax,cx
 jmp text_abs

; ---- Textpuffer
; Textpuffer leeren.
buf_reset:
 mov word [cs:blen],0
 ret
; SI = Text mit 0 am Ende: anhaengen
buf_z:
 mov al,[cs:si]
 or al,al
 jz .r
 inc si
 mov bx,[cs:blen]
 mov [cs:buf+bx],al
 inc word [cs:blen]
 jmp buf_z
.r:
 ret
buf_num:
 xor cx,cx
 mov bx,10
.div:
 xor dx,dx
 div bx
 push dx
 inc cx
 or ax,ax
 jnz .div
.out:
 pop ax
 add al,'0'
 mov bx,[cs:blen]
 mov [cs:buf+bx],al
 inc word [cs:blen]
 loop .out
 ret
buf_new:                          ; leeren und Text SI hinein
 call buf_reset
 jmp buf_z

; ---------------------------------------------------------------- Leiste oben
; huddirty: 1 Level, 2 Punkte, 4 Herzen, 8 Mitteilung, 0x80 alles
%define HB 1                      ; dunkelblau
%macro BOX 5
 mov byte [cs:col],%5
 mov ax,%1
 mov bx,%2
 mov cx,%3
 mov dx,%4
 call box
%endmacro
; Leiste oben nur neu malen, wenn sich etwas geaendert hat (huddirty- Bits
; fuer Level, Punkte, Herzen, Mitteilung).
paint_hud:
 cmp byte [cs:huddirty],0
 jne .do
 ret
.do:
 call font12
 test byte [cs:huddirty],0x80
 jz .p1
 BOX 0,0,[cs:W],HUDH-2,HB
 BOX 0,HUDH-2,[cs:W],HUDH,14
.p1:
 test byte [cs:huddirty],0x81
 jz .p2
 mov al,14
 call set_text_color
 mov si,t_level
 call buf_new
 mov ax,[cs:level]
 inc ax
 call buf_num
 mov ax,8
 mov bx,3
 call text
.p2:
 test byte [cs:huddirty],2
 jz .p4
 BOX 72,2,176,HUDH-3,HB
 mov al,15
 call set_text_color
 mov si,t_points
 call buf_new
 mov ax,[cs:score]
 call buf_num
 mov ax,72
 mov bx,3
 call text
.p4:
 test byte [cs:huddirty],4
 jz .p8
 xor cx,cx                       ; fuenf Herzen rechts
.h:
 push cx
 mov al,SP_HRT0
 cmp cl,[cs:lives]
 jae .off
 inc al
.off:
 mov ah,HB
 mov dx,18
 xchg ax,cx
 mul dl
 xchg ax,cx
 add cx,[cs:W]
 sub cx,96
 mov dx,2
 call icon
 pop cx
 inc cx
 cmp cx,5
 jb .h
.p8:
 test byte [cs:huddirty],8
 jnz .msg
 jmp .end
.msg:
 cmp word [cs:W],520             ; schmales Fenster: kein Platz
 jge .ok
 jmp .end
.ok:
 mov ax,[cs:W]
 sub ax,102
 mov [cs:tmp],ax
 BOX 178,2,[cs:tmp],HUDH-3,HB
 mov al,11
 call set_text_color
 cmp word [cs:msgt],0
 je .std
 mov si,[cs:msgptr]
 call buf_new
 jmp .show
.std:
 mov si,t_wait
 cmp byte [cs:mode],M_READY
 jne .rec
 cmp byte [cs:built],0
 je .txt
 mov si,t_go
.txt:
 call buf_new
 jmp .show
.rec:
 mov si,t_record
 call buf_new
 mov ax,[cs:record]
 call buf_num
.show:
 mov ax,[cs:W]                   ; Mitte zwischen Punkten und Herzen
 add ax,76
 shr ax,1
 mov bx,3
 call center_at
.end:
 mov byte [cs:huddirty],0
 ret

; ---------------------------------------------------------------- Tafel
; PBOX: Rechteck mit Abstand %1 vom Rand der Tafel, Farbe %2
%macro PBOX 2
 mov byte [cs:col],%2
 mov ax,[cs:pnx0]
 mov bx,[cs:pny0]
 mov cx,[cs:pnx1]
 mov dx,[cs:pny1]
 add ax,%1
 add bx,%1
 sub cx,%1
 sub dx,%1
 call box
%endmacro
%macro LINE12 2                   ; y, Farbe; Text SI
 push si
 mov al,%2
 call set_text_color
 pop si
 call buf_new
 mov bx,%1
 call panel_line
%endmacro
; Tafel in der Mitte malen: Rahmen, drei Zeilen je nach Zustand aus pantab
; und ggf.
paint_panel:
 PBOX 0,0
 PBOX 1,15
 PBOX 3,12                         ; bunter Rahmen
 PBOX 5,14
 PBOX 7,10
 PBOX 9,0
 PBOX 10,1
 call font12
 mov al,[cs:mode]
 xor ah,ah
 mov cx,6
 mul cx
 mov di,ax
 mov si,[cs:pantab+di]
 push di
 LINE12 16,14
 pop di
 mov si,[cs:pantab+di+2]
 push di
 cmp byte [cs:mode],M_OVER
 je .pts
 cmp byte [cs:mode],M_CLEAR
 je .pts
 LINE12 36,15
 jmp .last
.pts:
 mov al,15
 push si
 call set_text_color
 pop si
 cmp byte [cs:newrec],0
 je .nr
 mov si,t_newrec
.nr:
 call buf_new
 mov ax,[cs:score]
 call buf_num
 mov bx,36
 call panel_line
.last:
 pop di
 mov si,[cs:pantab+di+4]
 LINE12 58,11
 ret
; Eine Tafelzeile mittig ausgeben: y relativ zur Tafel, x ist die
; Tafelmitte; center_at erledigt die Zentrierung ueber die Textbreite..
panel_line:                        ; buf mittig, BX = y in der Tafel
 add bx,[cs:pny0]
 mov ax,[cs:pnx0]
 add ax,PNW/2
 jmp center_at

; ---------------------------------------------------------------- Spielstand
%define SAVELEN 6
; Ins STATE-Verzeichnis wechseln, wo GeoWorks Spielstaende ablegt.
goto_state:
 mov ax,0
 KCALL 76
 mov bx,0
 mov dx,statedir
 KCALL 51                        ; FileSetCurrentPath
 ret

; Spielstand laden, falls vorhanden: Rekord, Tempo und Ton uebernehmen,
; fehlende oder zu kurze Datei einfach ignorieren und mit Vorgaben starten.
load_game:
 push ds
 push cs
 pop ds
 mov word [savebuf],0
 call goto_state
 mov al,0xc0
 mov dx,savename
 KCALL 52                        ; FileOpen
 jc .out
 push ax
 mov bx,ax
 mov al,0
 mov cx,SAVELEN
 mov dx,savebuf
 KCALL 58                        ; FileRead
 pop bx
 mov ax,0
 KCALL 54                        ; FileClose
 cmp word [savebuf],'KB'
 jne .out
 mov al,[savebuf+2]
 and al,1
 mov [soundon],al
 mov al,[savebuf+3]
 cmp al,2
 ja .out
 mov [tempo],al
 mov ax,[savebuf+4]
 mov [record],ax
.out:
 pop ds
 ret

; Spielstand schreiben: Rekord, Tempo und Ton in KULLERB.SAV im STATE-
; Verzeichnis.
save_game:
 push ds
 push cs
 pop ds
 call goto_state
 mov word [savebuf],'KB'
 mov al,[soundon]
 mov [savebuf+2],al
 mov al,[tempo]
 mov [savebuf+3],al
 mov ax,[record]
 mov [savebuf+4],ax
 mov ah,1
 mov al,0xc1
 mov cx,0
 mov dx,savename
 KCALL 53                        ; FileCreate
 jc .out
 push ax
 mov bx,ax
 mov cx,SAVELEN
 mov ax,0
 mov dx,savebuf
 KCALL 59                        ; FileWrite
 pop bx
 mov ax,0
 KCALL 54                        ; FileClose
.out:
 pop ds
 ret

; ---------------------------------------------------------------- Daten
statedir:  db 'STATE',0
savename:  db 'KULLERB.SAV',0
t_level:   db 'Level ',0
t_points:  db 'Punkte ',0
t_record:  db 'Rekord ',0
t_wait:    db 'Die Steine bauen sich auf ',0xC9,0
t_go:      db 'Klick oder Leertaste: los!',0
t_son:     db 'Ton an',0
t_soff:    db 'Ton aus',0
t_slow:    db 'Tempo: gem',0x9F,'tlich',0
t_norm:    db 'Tempo: normal',0
t_fast:    db 'Tempo: flott',0
t_sure:    db 'Nochmal: Rekord l',0x9A,'schen',0
t_cleared: db 'Rekord gel',0x9A,'scht',0
t_iwide:   db 'Breites Pad!',0
t_imulti:  db 'Drei Kugeln!',0
t_isnail:  db 'Schneckentempo!',0
t_iheart:  db 'Ein Herz dazu!',0
t_istar:   db 'Sternenpunkte!',0
t_a1:      db 'Halte Kuller in der Luft!',0
t_a2:      db 'Maus oder Pfeile bewegen das Pad.',0
t_a3:      db 'Klick oder Leertaste: Spiel beginnen',0
t_pause:   db 'Kleine Pause',0
t_pause2:  db 'Kuller schnappt nach Luft.',0
t_pause3:  db 'Klick oder P: weiter',0
t_clear:   db 'Super, alles abger',0x8A,'umt!',0
t_have:    db 'Punkte: ',0
t_newrec:  db 'Neuer Rekord: ',0
t_next:    db 'Klick: n',0x8A,'chstes Level',0
t_over:    db 'Kuller macht ein Nickerchen',0
t_again:   db 'Klick: noch einmal spielen',0
tempotab:  dw t_slow,t_norm,t_fast
itemtxt:   dw t_iwide,t_imulti,t_isnail,t_iheart,t_istar
itemfn:    dw it_wide,it_multi,it_snail,it_heart,it_star
itemtab:   db I_WIDE,I_WIDE,I_WIDE,I_WIDE,I_MULTI,I_MULTI,I_MULTI,I_MULTI
           db I_SNAIL,I_SNAIL,I_SNAIL,I_HEART,I_STAR,I_STAR,I_STAR,I_STAR
; Tafel je Spielzustand: drei Zeilen
pantab:    dw t_a1,t_a2,t_a3
           dw 0,0,0
           dw 0,0,0
           dw t_pause,t_pause2,t_pause3
           dw t_clear,t_have,t_next
           dw t_over,t_have,t_again
; Handler-Tabelle: Index ist die T_-Art der Figur, Eintrag ihre Schritt-
; Routine.
handlers:  dw h_stat,h_stat,h_cloud,h_twk,h_flow,h_fly,h_shard,h_poff,h_item,h_logo

; Himmel: Zahl der Stufen, Farben von oben nach unten (die letzte doppelt),
; ab +8 je zwei Rasterfarben fuer Huegel, Wiese und deren Kante
; Himmelsthemen als Daten: Zahl der Farbstufen, Farben von oben nach unten
; und die Rasterfarben fuer Huegel, Wiese und Kante.
skytab:    dw sky_day,sky_eve,sky_night,sky_morn
sky_day:   db 2, 9,11,15,15, 0,0,0, 2,3, 10,2, 15,15
sky_eve:   db 4, 1,5,13,14,14, 0,0, 2,5, 2,2, 10,10
sky_night: db 2, 0,1,9,9, 0,0,0, 1,2, 2,0, 10,10
sky_morn:  db 3, 3,11,15,14,14, 0,0, 10,3, 10,10, 14,14
; Rastermuster fuer Farbverlaeufe: entscheidet je Pixelposition, ob die
; hellere oder dunklere Farbe genommen wird.
bayer:     db 0,4, 6,2, 1,5, 7,3
; Steine: Flaeche (Raster aus zwei Farben), Licht, Schatten
brickcol:  db 12,12,15,4            ; rot
           db 12,14,14,6            ; orange
           db 14,14,15,6            ; gelb
           db 10,10,15,2            ; gruen
           db 11,11,15,3            ; tuerkis
           db 9,9,11,1              ; blau
           db 13,13,15,5            ; rosa
           db 7,7,15,8              ; Silber
           db 5,13,13,1             ; Geschenk
growtab:   db 8,7,5,3,1,0,0
; Splitter: 9 = Flaeche, 11 = Licht, 1 = Schatten
%macro SMAP 3
 db 0,%3,2,3,4,5,6,7,8,%1,10,%2,12,13,14,15
%endmacro
shardmaps:
 SMAP 12,15,4
 SMAP 12,14,6
 SMAP 14,15,6
 SMAP 10,15,2
 SMAP 11,15,3
 SMAP 9,11,1
 SMAP 13,15,5
 SMAP 7,15,8
 SMAP 14,15,5
; Farbtabelle ohne Umsetzung: jede Farbe bleibt sie selbst.
identity:  db 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15
twktab:    db SP_TWK0,SP_TWK1,SP_TWK2,SP_TWK2,SP_TWK1,SP_TWK0
           times 10 db SP_TWK0
flowtab:   db 0,1,0,2
flowx:     dw 1,3,8,11,17,22,26,29  ; in 1/32 der Breite
cloudx:    dw 1,6,11                ; in 1/16 der Breite
cloudy:    dw 1,7,9                 ; in 1/16 der Hoehe
cloudv:    dw 4,3,5
%include "tables.inc"

; Toene: Teiler 1193182/f, Schritte zu 1/36 s
%macro TON 2
 dw 1193182/%1
 db %2
%endmacro
snd_hop:   TON 392,1
 TON 587,2
 dw 0
snd_wall:  TON 330,1
 dw 0
snd_clink: TON 1760,1
 TON 2093,1
 dw 0
snd_spark: TON 1568,1
 TON 2093,1
 TON 2637,1
 dw 0
snd_item:  TON 659,2
 TON 784,2
 TON 1047,2
 TON 1319,4
 dw 0
snd_start: TON 523,3
 TON 659,3
 TON 784,3
 TON 1047,5
 dw 0
snd_win:   TON 523,3
 TON 659,3
 TON 784,3
 TON 1047,5
 TON 784,3
 TON 1047,3
 TON 1319,10
 dw 0
snd_lost:  TON 523,3
 TON 440,3
 TON 349,6
 dw 0
snd_over:  TON 523,5
 TON 494,5
 TON 440,5
 TON 392,6
 TON 330,14
 dw 0
; Tonleiter der Serie (Pentatonik)
pitch:
%assign i 0
%rep 20
 %assign o i/5
 %assign n i % 5
 %if n=0
  %assign f 392
 %elif n=1
  %assign f 440
 %elif n=2
  %assign f 523
 %elif n=3
  %assign f 587
 %else
  %assign f 659
 %endif
 %rep o
  %assign f f*2
 %endrep
 dw 1193182/f
 %assign i i+1
%endrep

%include "art.inc"
%include "levels.inc"
%include "berkwidth.inc"
%include "logo.inc"

; ---------------------------------------------------------------- Variablen
 align 2
; Ab hier stehen alle veraenderlichen Daten des Spiels mit ihren
; Startwerten.
var_start:
inited:   db 0
snd_brick: TON 523,2                ; Ton der Serie, die Hoehe setzt damage
          dw 0
laid:     db 0                      ; Fenstergroesse bekannt
running:  db 0                      ; der Tick laeuft
wantmax:  db 0
mode:     db M_TITLE
oldmode:  db 0
panelon:  db 0                      ; Tafel steht auf dem Bildschirm
panelwant: db 0                     ; ... und soll dort stehen
panelchg: db 0
full:     db 0                      ; alles neu zeichnen
built:    db 0                      ; die Mauer steht
soundon:  db 1
tempo:    db 1
beeping:  db 0
sndt:     db 0
huddirty: db 0
mirror:   db 0
col:      db 0
hres:     db 0
ktype:    db 0
sky:      db 0                      ; 0 Tag, 1 Abend, 2 Nacht, 3 Morgen
round:    db 0                      ; macht die Kugel schneller
lives:    db 3
newrec:   db 0
sadt:     db 0
squash:   db 0
mouse:    db 0                      ; 1: das Pad folgt der Maus
keydir:   db 0
facek:    db 0
%macro VAR 1-*
 %rep %0
%1: dw 0
 %rotate 1
 %endrep
%endmacro
 VAR sndptr,steps,credit,clk,biost,overt,suret,wint,bclk,gazei
 VAR level,rows,ncell,left,score,record,combo,widet,snailt
 VAR W,H,lvw,lvh,stw,sth,gx,gy,gh,xmax,speed,subacc,itemv
 VAR px,pw,pbase,padtop,pmaxv,pkeyv,keyv,keyt,mx
 VAR pfx,pfw,pfl,pox,pow,pol
 VAR hx,hy,hc0,hc1,hr,hr1,hc,kx,ky
 VAR pnx0,pny0,pnx1,pny1,msgptr,msgt,logoy
 VAR gseg,gstate,sv_ods,sv_osi,vw,vh,ox0,oy0
 VAR tl0,tl1,tl2,reg_x,reg_y,reg_x1,reg_y1,cw,chh
 VAR sx,sy,swid,srows,runs,rowbase
 VAR pr,pc,pcx,py,rx,ry,bkw,bkh,fc,tmp,tmp2,blen
 VAR hilltop,hampl,colh,colg,cole
seed:     dw 1
scale:    dw 1
rmap:     dw identity
savebuf:  times SAVELEN db 0
buf:      times 80 db 0
tmpslot:  times A_MAP db 0
          dw identity,4000
          times ASIZE-A_MAP-4 db 0
ctype:    times NC db 0             ; Art des Steins
chp:      times NC db 0             ; so viele Treffer noch
cface:    times NC db 0             ; Blick 0 links 1 Mitte 2 rechts
cfx:      times NC db 0             ; blinzelt oder blitzt noch so lange
cgrow:    times NC db 0             ; Aufbau 0 .. FULLG
cdirty:   times NC db 0             ; neu zeichnen
balls:    times MAXB*BSIZE db 0
slots:    times (NS)*ASIZE db 0
var_end:
G1_FINISH
