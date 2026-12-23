; Fixed 16-slot tile pool for Apps (8 favorites + 8 grid). Bound by Apps.lua.

[AppTile1Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile1
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(1)"]

[AppTile1Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile1
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(1)"]

[AppTile1Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile1
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile1Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile1
Container=AppTile1Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(1)"]

[AppTile1Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile1
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(1)"]

[AppTile1Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile1
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(1)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(1)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(1)"]

[AppTile2Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile2
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(2)"]

[AppTile2Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile2
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(2)"]

[AppTile2Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile2
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile2Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile2
Container=AppTile2Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(2)"]

[AppTile2Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile2
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(2)"]

[AppTile2Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile2
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(2)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(2)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(2)"]

[AppTile3Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile3
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(3)"]

[AppTile3Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile3
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(3)"]

[AppTile3Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile3
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile3Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile3
Container=AppTile3Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(3)"]

[AppTile3Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile3
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(3)"]

[AppTile3Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile3
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(3)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(3)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(3)"]

[AppTile4Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile4
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(4)"]

[AppTile4Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile4
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(4)"]

[AppTile4Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile4
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile4Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile4
Container=AppTile4Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(4)"]

[AppTile4Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile4
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(4)"]

[AppTile4Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile4
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(4)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(4)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(4)"]

[AppTile5Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile5
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(5)"]

[AppTile5Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile5
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(5)"]

[AppTile5Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile5
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile5Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile5
Container=AppTile5Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(5)"]

[AppTile5Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile5
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(5)"]

[AppTile5Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile5
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(5)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(5)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(5)"]

[AppTile6Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile6
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(6)"]

[AppTile6Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile6
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(6)"]

[AppTile6Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile6
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile6Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile6
Container=AppTile6Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(6)"]

[AppTile6Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile6
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(6)"]

[AppTile6Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile6
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(6)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(6)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(6)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(6)"]

[AppTile7Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile7
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(7)"]

[AppTile7Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile7
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(7)"]

[AppTile7Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile7
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile7Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile7
Container=AppTile7Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(7)"]

[AppTile7Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile7
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(7)"]

[AppTile7Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile7
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(7)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(7)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(7)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(7)"]

[AppTile8Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile8
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(8)"]

[AppTile8Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile8
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(8)"]

[AppTile8Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile8
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile8Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile8
Container=AppTile8Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(8)"]

[AppTile8Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile8
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(8)"]

[AppTile8Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile8
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(8)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(8)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(8)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(8)"]

[AppTile9Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile9
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(9)"]

[AppTile9Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile9
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(9)"]

[AppTile9Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile9
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile9Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile9
Container=AppTile9Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(9)"]

[AppTile9Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile9
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(9)"]

[AppTile9Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile9
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(9)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(9)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(9)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(9)"]

[AppTile10Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile10
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(10)"]

[AppTile10Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile10
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(10)"]

[AppTile10Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile10
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile10Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile10
Container=AppTile10Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(10)"]

[AppTile10Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile10
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(10)"]

[AppTile10Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile10
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(10)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(10)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(10)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(10)"]

[AppTile11Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile11
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(11)"]

[AppTile11Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile11
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(11)"]

[AppTile11Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile11
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile11Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile11
Container=AppTile11Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(11)"]

[AppTile11Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile11
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(11)"]

[AppTile11Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile11
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(11)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(11)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(11)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(11)"]

[AppTile12Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile12
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(12)"]

[AppTile12Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile12
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(12)"]

[AppTile12Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile12
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile12Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile12
Container=AppTile12Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(12)"]

[AppTile12Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile12
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(12)"]

[AppTile12Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile12
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(12)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(12)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(12)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(12)"]

[AppTile13Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile13
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(13)"]

[AppTile13Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile13
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(13)"]

[AppTile13Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile13
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile13Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile13
Container=AppTile13Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(13)"]

[AppTile13Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile13
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(13)"]

[AppTile13Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile13
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(13)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(13)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(13)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(13)"]

[AppTile14Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile14
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(14)"]

[AppTile14Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile14
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(14)"]

[AppTile14Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile14
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile14Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile14
Container=AppTile14Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(14)"]

[AppTile14Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile14
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(14)"]

[AppTile14Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile14
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(14)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(14)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(14)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(14)"]

[AppTile15Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile15
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(15)"]

[AppTile15Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile15
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(15)"]

[AppTile15Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile15
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile15Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile15
Container=AppTile15Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(15)"]

[AppTile15Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile15
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(15)"]

[AppTile15Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile15
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(15)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(15)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(15)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(15)"]

[AppTile16Hit]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile16
Shape=Rectangle 0,0,(70*#UiScale#),(70*#UiScale#),(8*#UiScale#) | Fill Color 0,0,0,1 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(16)"]

[AppTile16Back]
Meter=Shape
MeterStyle=StyleAppHitShape
Group=AppTile16
Shape=Rectangle 0,0,(44*#UiScale#),(44*#UiScale#),(10*#UiScale#) | Fill Color 0,0,0,0 | StrokeWidth 1 | Stroke Color #ColorDivider#
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(16)"]

[AppTile16Mask]
Meter=Shape
DynamicVariables=1
Hidden=1
Group=AppTile16
Shape=Rectangle 0,0,(42*#UiScale#),(42*#UiScale#),(9*#UiScale#) | Fill Color 255,255,255,255 | StrokeWidth 0
Y=((102+#CardShiftY#)*#UiScale#)

[AppTile16Icon]
Meter=Image
MeterStyle=StyleAppHit
Group=AppTile16
Container=AppTile16Mask
X=0
Y=0
W=(42*#UiScale#)
H=(42*#UiScale#)
PreserveAspectRatio=1
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(16)"]

[AppTile16Label]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile16
W=(70*#UiScale#)
H=(30*#UiScale#)
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(16)"]

[AppTile16Profile]
Meter=String
MeterStyle=StyleAppLabel
Group=AppTile16
Text=[\x25BE]
W=(12*#UiScale#)
H=(14*#UiScale#)
FontColor=#ColorAccent#
SolidColor=0,0,0,1
MouseActionCursor=1
Y=((102+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureApps "LaunchSecondaryTile(16)"]
RightMouseUpAction=[!CommandMeasure MeasureApps "OpenTileMenu(16)"]
MouseOverAction=[!CommandMeasure MeasureApps "HoverSecondaryTile(16)"]
MouseLeaveAction=[!CommandMeasure MeasureApps "LeaveTile(16)"]

