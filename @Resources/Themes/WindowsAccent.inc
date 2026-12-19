; ==============================================================================
; Theme: Windows System Accent Sync
; Automatically synchronizes with Windows 10/11 Personalization Accent Color.
; ==============================================================================
[Variables]
ThemeName=Windows Accent Sync

; Default fallbacks in case Cache\WindowsAccent.inc has not yet been generated
WindowsAccentR=22
WindowsAccentG=153
WindowsAccentB=255
WindowsAccentColor=22,153,255,255
WindowsAccentWarn=255,190,40,255
WindowsAccentCrit=255,95,105,255
WindowsAccentStroke=92,184,255,58
WindowsAccentBarBack=162,214,255,48
WindowsAccentGradient=270 | 93,184,255,255 ; 0.0 | 22,153,255,255 ; 0.5 | 0,131,232,230 ; 1.0
WindowsAccentCardFill=12,16,21
WindowsAccentHistory2=161,130,245,235
WindowsAccentDivider=162,214,255,28
WindowsAccentPill=162,214,255,16
WindowsAccentSwitchFill=162,214,255,20
WindowsAccentInputFill=22,26,33
WindowsAccentCoverFill=26,32,39
WindowsAccentCoverNote=162,214,255,75
WindowsAccentCheckboxEmpty=162,214,255,75

; Load live Windows accent cached by SlateHUDHelper
@IncludeLiveAccent=#@#Cache\WindowsAccent.inc

ColorAccent=#WindowsAccentColor#
ColorWarn=#WindowsAccentWarn#
ColorCrit=#WindowsAccentCrit#
ColorPrimary=255,255,255,255
ColorSecondary=245,245,248,210
ColorMuted=255,255,255,130
colorText=250,250,252,240
colorBar=#ColorAccent#
colorAccent=#ColorAccent#

CardFill=#WindowsAccentCardFill#,#CardOpacity#
CardStroke=#WindowsAccentStroke#
BarBack=#WindowsAccentBarBack#
ColorHistory2=#WindowsAccentHistory2#
ColorDivider=#WindowsAccentDivider#
ColorPill=#WindowsAccentPill#
ColorSwitchFill=#WindowsAccentSwitchFill#
ColorInputFill=#WindowsAccentInputFill#
ColorCoverFill=#WindowsAccentCoverFill#,#CardOpacity#
ColorCoverNote=#WindowsAccentCoverNote#
ColorCheckboxEmpty=#WindowsAccentCheckboxEmpty#

VisualizerGradient=#WindowsAccentGradient#
