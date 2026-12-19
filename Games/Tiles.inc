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
FontSize=(8*#UiScale#)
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

[GameTile1Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile1
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile1
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(1)"]

[GameTile1Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile2Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile2
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile2
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(2)"]

[GameTile2Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile3Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile3
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile3
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(3)"]

[GameTile3Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile4Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile4
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile4
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(4)"]

[GameTile4Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile5Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile5
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile5
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(5)"]

[GameTile5Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile6Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile6
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile6
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(6)"]

[GameTile6Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile7Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile7
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile7
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(7)"]

[GameTile7Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile8Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile8
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile8
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(8)"]

[GameTile8Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile9Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile9
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile9
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(9)"]

[GameTile9Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile10Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile10
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile10
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(10)"]

[GameTile10Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile11Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile11
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile11
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(11)"]

[GameTile11Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile12Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile12
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile12
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(12)"]

[GameTile12Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile13Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile13
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile13
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(13)"]

[GameTile13Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile14Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile14
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile14
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(14)"]

[GameTile14Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile15Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile15
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile15
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(15)"]

[GameTile15Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile16Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile16
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile16
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(16)"]

[GameTile16Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile17Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile17
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile17
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(17)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(17)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(17)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(17)"]

[GameTile17Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile18Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile18
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile18
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(18)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(18)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(18)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(18)"]

[GameTile18Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile19Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile19
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile19
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(19)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(19)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(19)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(19)"]

[GameTile19Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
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

[GameTile20Icon]
Meter=Image
MeterStyle=StyleGameTile
W=(32*#UiScale#)
H=(32*#UiScale#)
PreserveAspectRatio=1
Group=GameTile20
Y=((88+#CardShiftY#)*#UiScale#)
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
W=(38*#UiScale#)
H=(38*#UiScale#)
Group=GameTile20
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(20)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(20)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(20)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(20)"]

[GameTile20Label]
Meter=String
MeterStyle=StyleGameLabel
W=(64*#UiScale#)
H=(28*#UiScale#)
Group=GameTile20
Y=((88+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureGameHub "LaunchTile(20)"]
RightMouseUpAction=[!CommandMeasure MeasureGameHub "OpenTileMenu(20)"]
MouseOverAction=[!CommandMeasure MeasureGameHub "HoverTile(20)"]
MouseLeaveAction=[!CommandMeasure MeasureGameHub "LeaveTile(20)"]