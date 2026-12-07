; --- ROW 1 ---
[meterCheck1]
Meter=String
MeterStyle=StyleNoteCheck
X=((32+#CardShiftX#)*#UiScale#)
Y=((64+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Toggle(1)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverCheck(1)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(1)"]

[meterText1]
Meter=String
MeterStyle=StyleNoteText
X=((42+#CardShiftX#)*#UiScale#)
Y=((64+#CardShiftY#)*#UiScale#)
Text=#NoteDisplay1#
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Edit(1)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureNotes "Hover(1)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(1)"]

; --- ROW 2 ---
[meterCheck2]
Meter=String
MeterStyle=StyleNoteCheck
X=((32+#CardShiftX#)*#UiScale#)
Y=((86+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Toggle(2)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverCheck(2)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(2)"]

[meterText2]
Meter=String
MeterStyle=StyleNoteText
X=((42+#CardShiftX#)*#UiScale#)
Y=((86+#CardShiftY#)*#UiScale#)
Text=#NoteDisplay2#
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Edit(2)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureNotes "Hover(2)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(2)"]

; --- ROW 3 ---
[meterCheck3]
Meter=String
MeterStyle=StyleNoteCheck
X=((32+#CardShiftX#)*#UiScale#)
Y=((108+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Toggle(3)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverCheck(3)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(3)"]

[meterText3]
Meter=String
MeterStyle=StyleNoteText
X=((42+#CardShiftX#)*#UiScale#)
Y=((108+#CardShiftY#)*#UiScale#)
Text=#NoteDisplay3#
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Edit(3)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureNotes "Hover(3)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(3)"]

; --- ROW 4 ---
[meterCheck4]
Meter=String
MeterStyle=StyleNoteCheck
X=((32+#CardShiftX#)*#UiScale#)
Y=((130+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Toggle(4)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverCheck(4)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(4)"]

[meterText4]
Meter=String
MeterStyle=StyleNoteText
X=((42+#CardShiftX#)*#UiScale#)
Y=((130+#CardShiftY#)*#UiScale#)
Text=#NoteDisplay4#
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Edit(4)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureNotes "Hover(4)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(4)"]

; --- ROW 5 ---
[meterCheck5]
Meter=String
MeterStyle=StyleNoteCheck
X=((32+#CardShiftX#)*#UiScale#)
Y=((152+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Toggle(5)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverCheck(5)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(5)"]

[meterText5]
Meter=String
MeterStyle=StyleNoteText
X=((42+#CardShiftX#)*#UiScale#)
Y=((152+#CardShiftY#)*#UiScale#)
Text=#NoteDisplay5#
LeftMouseUpAction=[!CommandMeasure MeasureNotes "Edit(5)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureNotes "Hover(5)"]
MouseLeaveAction=[!CommandMeasure MeasureNotes "LeaveRow(5)"]

; Daily repeat indicators share the existing row height and align flush with the right edge.
[meterDaily1]
Meter=String
MeterStyle=StyleNoteDaily
X=((205+#CardShiftX#)*#UiScale#)
Y=((64+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(1)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(1)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverDaily(1)"]

[meterDaily2]
Meter=String
MeterStyle=StyleNoteDaily
X=((205+#CardShiftX#)*#UiScale#)
Y=((86+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(2)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(2)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverDaily(2)"]

[meterDaily3]
Meter=String
MeterStyle=StyleNoteDaily
X=((205+#CardShiftX#)*#UiScale#)
Y=((108+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(3)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(3)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverDaily(3)"]

[meterDaily4]
Meter=String
MeterStyle=StyleNoteDaily
X=((205+#CardShiftX#)*#UiScale#)
Y=((130+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(4)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(4)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverDaily(4)"]

[meterDaily5]
Meter=String
MeterStyle=StyleNoteDaily
X=((205+#CardShiftX#)*#UiScale#)
Y=((152+#CardShiftY#)*#UiScale#)
LeftMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(5)"]
RightMouseUpAction=[!CommandMeasure MeasureNotes "OpenMenu(5)"]
MouseOverAction=[!CommandMeasure MeasureNotes "HoverDaily(5)"]
