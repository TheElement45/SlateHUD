[StyleGameShape]
DynamicVariables=1
MouseActionCursor=1
Hidden=1

[StyleGameTile]
SolidColor=0,0,0,1
DynamicVariables=1
MouseActionCursor=1
Hidden=1

[StyleGameLabel]
FontFace=#fontName#
FontSize=(7.5*#UiScale#)
FontColor=#ColorSecondary#
StringEffect=Shadow
FontEffectColor=#ColorTextShadow#
AntiAlias=1
StringAlign=Center
ClipString=2
DynamicVariables=1
Hidden=1

[GameTile1Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile1
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(1)"]

[GameTile1Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile1
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(1)"]

[GameTile1Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile1
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile1Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile1Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile1
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(1)"]

[GameTile1Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile1
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(1)"]

[GameTile1Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile1
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(1)"]

[GameTile2Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile2
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(2)"]

[GameTile2Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile2
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(2)"]

[GameTile2Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile2
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile2Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile2Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile2
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(2)"]

[GameTile2Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile2
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(2)"]

[GameTile2Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile2
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(2)"]

[GameTile3Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile3
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(3)"]

[GameTile3Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile3
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(3)"]

[GameTile3Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile3
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile3Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile3Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile3
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(3)"]

[GameTile3Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile3
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(3)"]

[GameTile3Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile3
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(3)"]

[GameTile4Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile4
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(4)"]

[GameTile4Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile4
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(4)"]

[GameTile4Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile4
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile4Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile4Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile4
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(4)"]

[GameTile4Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile4
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(4)"]

[GameTile4Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile4
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(4)"]

[GameTile5Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile5
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(5)"]

[GameTile5Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile5
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(5)"]

[GameTile5Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile5
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile5Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile5Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile5
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(5)"]

[GameTile5Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile5
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(5)"]

[GameTile5Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile5
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(5)"]

[GameTile6Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile6
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(6)"]

[GameTile6Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile6
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(6)"]

[GameTile6Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile6
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile6Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile6Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile6
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(6)"]

[GameTile6Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile6
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(6)"]

[GameTile6Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile6
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(6)"]

[GameTile7Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile7
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(7)"]

[GameTile7Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile7
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(7)"]

[GameTile7Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile7
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile7Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile7Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile7
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(7)"]

[GameTile7Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile7
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(7)"]

[GameTile7Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile7
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(7)"]

[GameTile8Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile8
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(8)"]

[GameTile8Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile8
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(8)"]

[GameTile8Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile8
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile8Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile8Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile8
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(8)"]

[GameTile8Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile8
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(8)"]

[GameTile8Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile8
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(8)"]

[GameTile9Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile9
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(9)"]

[GameTile9Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile9
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(9)"]

[GameTile9Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile9
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile9Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile9Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile9
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(9)"]

[GameTile9Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile9
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(9)"]

[GameTile9Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile9
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(9)"]

[GameTile10Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile10
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(10)"]

[GameTile10Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile10
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(10)"]

[GameTile10Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile10
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile10Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile10Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile10
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(10)"]

[GameTile10Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile10
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(10)"]

[GameTile10Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile10
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(10)"]

[GameTile11Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile11
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(11)"]

[GameTile11Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile11
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(11)"]

[GameTile11Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile11
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile11Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile11Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile11
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(11)"]

[GameTile11Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile11
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(11)"]

[GameTile11Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile11
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(11)"]

[GameTile12Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile12
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(12)"]

[GameTile12Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile12
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(12)"]

[GameTile12Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile12
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile12Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile12Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile12
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(12)"]

[GameTile12Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile12
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(12)"]

[GameTile12Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile12
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(12)"]

[GameTile13Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile13
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(13)"]

[GameTile13Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile13
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(13)"]

[GameTile13Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile13
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile13Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile13Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile13
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(13)"]

[GameTile13Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile13
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(13)"]

[GameTile13Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile13
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(13)"]

[GameTile14Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile14
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(14)"]

[GameTile14Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile14
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(14)"]

[GameTile14Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile14
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile14Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile14Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile14
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(14)"]

[GameTile14Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile14
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(14)"]

[GameTile14Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile14
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(14)"]

[GameTile15Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile15
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(15)"]

[GameTile15Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile15
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(15)"]

[GameTile15Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile15
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile15Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile15Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile15
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(15)"]

[GameTile15Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile15
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(15)"]

[GameTile15Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile15
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(15)"]

[GameTile16Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile16
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(16)"]

[GameTile16Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile16
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(16)"]

[GameTile16Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile16
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile16Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile16Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile16
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(16)"]

[GameTile16Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile16
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(16)"]

[GameTile16Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile16
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(16)"]

[GameTile17Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile17
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(17)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(17)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(17)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(17)"]

[GameTile17Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile17
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(17)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(17)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(17)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(17)"]

[GameTile17Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile17
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile17Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile17Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile17
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(17)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(17)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(17)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(17)"]

[GameTile17Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile17
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(17)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(17)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(17)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(17)"]

[GameTile17Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile17
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(17)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(17)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(17)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(17)"]

[GameTile18Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile18
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(18)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(18)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(18)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(18)"]

[GameTile18Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile18
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(18)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(18)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(18)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(18)"]

[GameTile18Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile18
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile18Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile18Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile18
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(18)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(18)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(18)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(18)"]

[GameTile18Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile18
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(18)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(18)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(18)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(18)"]

[GameTile18Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile18
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(18)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(18)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(18)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(18)"]

[GameTile19Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile19
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(19)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(19)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(19)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(19)"]

[GameTile19Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile19
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(19)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(19)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(19)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(19)"]

[GameTile19Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile19
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile19Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile19Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile19
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(19)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(19)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(19)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(19)"]

[GameTile19Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile19
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(19)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(19)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(19)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(19)"]

[GameTile19Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile19
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(19)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(19)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(19)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(19)"]

[GameTile20Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameTile20
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(20)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(20)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(20)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(20)"]

[GameTile20Back]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(38*#UiScale#),(38*#UiScale#),(8*#UiScale#) | Fill Color #ColorPill# | StrokeWidth 1 | Stroke Color #ColorDivider#
Group=GameTile20
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(20)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(20)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(20)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(20)"]

[GameTile20Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameTile20
Y=((88+#CardShiftY#)*#UiScale#)

[GameTile20Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameTile20Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
Group=GameTile20
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(20)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(20)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(20)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(20)"]

[GameTile20Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(12*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(42*#UiScale#)
H=(42*#UiScale#)
Group=GameTile20
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(20)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(20)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(20)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(20)"]

[GameTile20Label]
Meter=String
MeterStyle=StyleGameLabel
W=(68*#UiScale#)
H=(24*#UiScale#)
Group=GameTile20
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(20)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(20)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(20)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(20)"]

[GameRail1Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(24*#UiScale#),(24*#UiScale#),(6*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameRail1
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(1)"]

[GameRail1Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(18*#UiScale#),(18*#UiScale#),(4*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameRail1
Y=((88+#CardShiftY#)*#UiScale#)

[GameRail1Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameRail1Mask
X=0
Y=0
W=(18*#UiScale#)
H=(18*#UiScale#)
PreserveAspectRatio=1
Group=GameRail1
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(1)"]

[GameRail1Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(7.5*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(18*#UiScale#)
H=(18*#UiScale#)
Group=GameRail1
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(1)"]

[GameRail2Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(24*#UiScale#),(24*#UiScale#),(6*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameRail2
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(2)"]

[GameRail2Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(18*#UiScale#),(18*#UiScale#),(4*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameRail2
Y=((88+#CardShiftY#)*#UiScale#)

[GameRail2Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameRail2Mask
X=0
Y=0
W=(18*#UiScale#)
H=(18*#UiScale#)
PreserveAspectRatio=1
Group=GameRail2
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(2)"]

[GameRail2Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(7.5*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(18*#UiScale#)
H=(18*#UiScale#)
Group=GameRail2
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(2)"]

[GameRail3Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(24*#UiScale#),(24*#UiScale#),(6*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameRail3
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(3)"]

[GameRail3Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(18*#UiScale#),(18*#UiScale#),(4*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameRail3
Y=((88+#CardShiftY#)*#UiScale#)

[GameRail3Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameRail3Mask
X=0
Y=0
W=(18*#UiScale#)
H=(18*#UiScale#)
PreserveAspectRatio=1
Group=GameRail3
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(3)"]

[GameRail3Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(7.5*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(18*#UiScale#)
H=(18*#UiScale#)
Group=GameRail3
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(3)"]

[GameRail4Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(24*#UiScale#),(24*#UiScale#),(6*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameRail4
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(4)"]

[GameRail4Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(18*#UiScale#),(18*#UiScale#),(4*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameRail4
Y=((88+#CardShiftY#)*#UiScale#)

[GameRail4Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameRail4Mask
X=0
Y=0
W=(18*#UiScale#)
H=(18*#UiScale#)
PreserveAspectRatio=1
Group=GameRail4
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(4)"]

[GameRail4Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(7.5*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(18*#UiScale#)
H=(18*#UiScale#)
Group=GameRail4
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(4)"]

[GameRail5Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(24*#UiScale#),(24*#UiScale#),(6*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameRail5
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(5)"]

[GameRail5Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(18*#UiScale#),(18*#UiScale#),(4*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameRail5
Y=((88+#CardShiftY#)*#UiScale#)

[GameRail5Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameRail5Mask
X=0
Y=0
W=(18*#UiScale#)
H=(18*#UiScale#)
PreserveAspectRatio=1
Group=GameRail5
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(5)"]

[GameRail5Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(7.5*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(18*#UiScale#)
H=(18*#UiScale#)
Group=GameRail5
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(5)"]

[GameRail6Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(24*#UiScale#),(24*#UiScale#),(6*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameRail6
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(6)"]

[GameRail6Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(18*#UiScale#),(18*#UiScale#),(4*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameRail6
Y=((88+#CardShiftY#)*#UiScale#)

[GameRail6Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameRail6Mask
X=0
Y=0
W=(18*#UiScale#)
H=(18*#UiScale#)
PreserveAspectRatio=1
Group=GameRail6
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(6)"]

[GameRail6Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(7.5*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(18*#UiScale#)
H=(18*#UiScale#)
Group=GameRail6
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(6)"]

[GameRail7Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(24*#UiScale#),(24*#UiScale#),(6*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameRail7
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(7)"]

[GameRail7Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(18*#UiScale#),(18*#UiScale#),(4*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameRail7
Y=((88+#CardShiftY#)*#UiScale#)

[GameRail7Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameRail7Mask
X=0
Y=0
W=(18*#UiScale#)
H=(18*#UiScale#)
PreserveAspectRatio=1
Group=GameRail7
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(7)"]

[GameRail7Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(7.5*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(18*#UiScale#)
H=(18*#UiScale#)
Group=GameRail7
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(7)"]

[GameRail8Hit]
Meter=Shape
MeterStyle=StyleGameShape
Shape=Rectangle 0,0,(24*#UiScale#),(24*#UiScale#),(6*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Group=GameRail8
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(8)"]

[GameRail8Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Shape=Rectangle 0,0,(18*#UiScale#),(18*#UiScale#),(4*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Group=GameRail8
Y=((88+#CardShiftY#)*#UiScale#)

[GameRail8Icon]
Meter=Image
MeterStyle=StyleGameTile
Container=GameRail8Mask
X=0
Y=0
W=(18*#UiScale#)
H=(18*#UiScale#)
PreserveAspectRatio=1
Group=GameRail8
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(8)"]

[GameRail8Initial]
Meter=String
MeterStyle=StyleGameLabel
FontSize=(7.5*#UiScale#)
FontColor=#ColorAccent#
StringAlign=CenterCenter
ClipString=1
SolidColor=0,0,0,0
W=(18*#UiScale#)
H=(18*#UiScale#)
Group=GameRail8
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchRail(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenRailMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverRail(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveRail(8)"]

