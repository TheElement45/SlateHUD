; ===== Row 1 =====
[MeasureInput1]
Measure=Plugin
Plugin=InputText
X=((42+#CardShiftX#)*#UiScale#)
Y=((55+#CardShiftY#)*#UiScale#)
W=(172*#UiScale#)
H=(18*#UiScale#)
FontFace=#fontName#
FontSize=#textSize#
FontColor=#ColorPrimary#
SolidColor=#ColorInputFill#
AntiAlias=1
FocusDismiss=1
Command1=[!SetVariable NewText """ $UserInput$ """][!UpdateMeasure MeasureCommit][!CommandMeasure MeasureNotes "Save(1)"]

; ===== Row 2 =====
[MeasureInput2]
Measure=Plugin
Plugin=InputText
X=((42+#CardShiftX#)*#UiScale#)
Y=((77+#CardShiftY#)*#UiScale#)
W=(172*#UiScale#)
H=(18*#UiScale#)
FontFace=#fontName#
FontSize=#textSize#
FontColor=#ColorPrimary#
SolidColor=#ColorInputFill#
AntiAlias=1
FocusDismiss=1
Command1=[!SetVariable NewText """ $UserInput$ """][!UpdateMeasure MeasureCommit][!CommandMeasure MeasureNotes "Save(2)"]

; ===== Row 3 =====
[MeasureInput3]
Measure=Plugin
Plugin=InputText
X=((42+#CardShiftX#)*#UiScale#)
Y=((99+#CardShiftY#)*#UiScale#)
W=(172*#UiScale#)
H=(18*#UiScale#)
FontFace=#fontName#
FontSize=#textSize#
FontColor=#ColorPrimary#
SolidColor=#ColorInputFill#
AntiAlias=1
FocusDismiss=1
Command1=[!SetVariable NewText """ $UserInput$ """][!UpdateMeasure MeasureCommit][!CommandMeasure MeasureNotes "Save(3)"]

; ===== Row 4 =====
[MeasureInput4]
Measure=Plugin
Plugin=InputText
X=((42+#CardShiftX#)*#UiScale#)
Y=((121+#CardShiftY#)*#UiScale#)
W=(172*#UiScale#)
H=(18*#UiScale#)
FontFace=#fontName#
FontSize=#textSize#
FontColor=#ColorPrimary#
SolidColor=#ColorInputFill#
AntiAlias=1
FocusDismiss=1
Command1=[!SetVariable NewText """ $UserInput$ """][!UpdateMeasure MeasureCommit][!CommandMeasure MeasureNotes "Save(4)"]

; ===== Row 5 =====
[MeasureInput5]
Measure=Plugin
Plugin=InputText
X=((42+#CardShiftX#)*#UiScale#)
Y=((143+#CardShiftY#)*#UiScale#)
W=(172*#UiScale#)
H=(18*#UiScale#)
FontFace=#fontName#
FontSize=#textSize#
FontColor=#ColorPrimary#
SolidColor=#ColorInputFill#
AntiAlias=1
FocusDismiss=1
Command1=[!SetVariable NewText """ $UserInput$ """][!UpdateMeasure MeasureCommit][!CommandMeasure MeasureNotes "Save(5)"]
