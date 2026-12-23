; Shared menu entries, included inside each skin's [Rainmeter] section.
[Rainmeter]
; Lock new skins and reapply the lock whenever a skin loads or refreshes.
; Skins with their own OnRefreshAction must keep its leading !Draggable 0.
DefaultDraggable=0
OnRefreshAction=[!Draggable 0]
ContextTitle=Size: Compact
ContextAction=[!WriteKeyValue Variables PreferredUiScale 1 "#@#UserSettings.inc"][!Delay 100][!RefreshGroup SlateHUD]
ContextTitle2=Size: Readable
ContextAction2=[!WriteKeyValue Variables PreferredUiScale 1.125 "#@#UserSettings.inc"][!Delay 100][!RefreshGroup SlateHUD]
ContextTitle3=Background: Dark
ContextAction3=[!WriteKeyValue Variables CardOpacity 180 "#@#UserSettings.inc"][!Delay 100][!RefreshGroup SlateHUD]
ContextTitle4=Background: Translucent
ContextAction4=[!WriteKeyValue Variables CardOpacity 110 "#@#UserSettings.inc"][!Delay 100][!RefreshGroup SlateHUD]
ContextTitle5=Background: Frosted Glass
ContextAction5=[!WriteKeyValue Variables CardOpacity 85 "#@#UserSettings.inc"][!Delay 100][!RefreshGroup SlateHUD]
ContextTitle6=Display: Auto
ContextAction6=[!WriteKeyValue Variables LayoutPlacement auto "#@#UserSettings.inc"][!SetVariableGroup LayoutPlacement auto SlateHUD][!UpdateMeasure MeasureLayout "#ROOTCONFIG#\System"]
ContextTitle7=Display: External
ContextAction7=[!WriteKeyValue Variables LayoutPlacement external "#@#UserSettings.inc"][!SetVariableGroup LayoutPlacement external SlateHUD][!UpdateMeasure MeasureLayout "#ROOTCONFIG#\System"]
ContextTitle8=Display: Laptop
ContextAction8=[!WriteKeyValue Variables LayoutPlacement laptop "#@#UserSettings.inc"][!SetVariableGroup LayoutPlacement laptop SlateHUD][!UpdateMeasure MeasureLayout "#ROOTCONFIG#\System"]
ContextTitle9=---
ContextAction9=[]
ContextTitle10=Blur: DWM Acrylic
ContextAction10=[!WriteKeyValue Variables AcrylicBlur Acrylic "#@#UserSettings.inc"][!WriteKeyValue Variables BlurFile "#*@*#Blur.inc" "#@#UserSettings.inc"][!WriteKeyValue Variables BlurTightFrame 1 "#@#UserSettings.inc"][!Delay 100][!RefreshGroup SlateHUD]
ContextTitle11=Blur: Off
ContextAction11=[!WriteKeyValue Variables AcrylicBlur None "#@#UserSettings.inc"][!WriteKeyValue Variables BlurFile "" "#@#UserSettings.inc"][!WriteKeyValue Variables BlurTightFrame 0 "#@#UserSettings.inc"][!Delay 100][!RefreshGroup SlateHUD]
