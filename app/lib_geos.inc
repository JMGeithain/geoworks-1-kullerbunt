; Vom Python-Packer (tools/pack_geo.py) gebraucht: KCALL = Fernaufruf des
; Kernels ueber seine Nummer. Jede Stelle kommt in die Tabelle .rel, jede
; Methode des Prozesses in die Tabelle .met.
bits 16
cpu 8086
section .text align=16 vstart=0
section .rel align=16 follows=.text vstart=0
 db 'GEORELOC'
 dw (rel_end-rel_start)/2
rel_start:
section .met align=16 follows=.rel vstart=0
 db 'GEOMETHO'
 dw (met_end-met_start)/4
met_start:
section .text
; Kernelaufruf als Fernaufruf mit Nummer: Die Nummer steht an Stelle des
; Segments und wird beim Laden durch das echte Kernel-Segment ersetzt.
%macro KCALL 1
%%c: db 0x9a
 dw %1,0
[section .rel]
 dw %%c+1
__?SECT?__
%endmacro
; Eine Methode des Prozesses anmelden: Nachrichtennummer und Einsprung in
; die Methodentabelle schreiben.
%macro G1_METHOD 2
[section .met]
 dw %1,%2
__?SECT?__
%endmacro
; ans Ende des Programms
%macro G1_FINISH 0
[section .rel]
rel_end:
[section .met]
met_end:
__?SECT?__
%endmacro
