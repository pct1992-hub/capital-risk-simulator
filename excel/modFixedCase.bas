Attribute VB_Name = "modFixedCase"
Option Explicit

' ============================================================
' modFixedCase: checks the model with fixed inputs and no randomness.
' Each case is worked out twice: by the VBA function ProjectNPV and by
' the formulas on the Main sheet. Both must match an expected answer
' that was worked out separately in Python.
'
' To run it: Alt+F8, choose RunFixedCase, click Run.
' ============================================================

Public Sub RunFixedCase()
    Dim ws As Worksheet, allPass As Boolean

    FixMainSheet
    Set ws = GetFixedCaseSheet()
    ws.Cells.ClearContents

    ws.Range("A1").Value = "Fixed case check (NPV in $M)"
    ws.Range("A2").Value = "Capital 40, land 10, royalties 15, working capital 18.5, startup 15, " & _
                           "sales 45, production cost 8, tax 35%, interest 12%"
    ws.Range("A4").Value = "Case"
    ws.Range("B4").Value = "Expected"
    ws.Range("C4").Value = "VBA"
    ws.Range("D4").Value = "Main sheet"
    ws.Range("E4").Value = "Result"

    allPass = True
    If Not CheckCase(ws, 5, "Brief: royalties not deducted, no startup deduction, no land sale", -26.58, False, False, False) Then allPass = False
    If Not CheckCase(ws, 6, "Brief: royalties deducted, no startup deduction, no land sale", 3.53, True, False, False) Then allPass = False
    If Not CheckCase(ws, 7, "Final model, royalties box unticked", -19.84, False, True, True) Then allPass = False
    ' The final model runs last, so the Main sheet is left showing it
    If Not CheckCase(ws, 8, "FINAL MODEL, royalties box ticked", 10.27, True, True, True) Then allPass = False

    ws.Range("A1").Font.Bold = True
    ws.Range("A4:E4").Font.Bold = True
    ws.Range("A8:E8").Font.Bold = True
    ws.Range("B5:D8").NumberFormat = "0.00"
    ws.Columns(1).ColumnWidth = 66
    ws.Range("B:E").ColumnWidth = 12
    ws.Activate

    If allPass Then
        MsgBox "PASS. All four cases match in both the VBA and the Main sheet." & vbCrLf & _
               "Final model NPV: " & Format(ws.Range("C8").Value, "0.00"), vbInformation, "Fixed case check"
    Else
        MsgBox "FAIL. At least one case does not match. See the Fixed Case sheet.", vbExclamation, "Fixed case check"
    End If
End Sub

Private Function CheckCase(ByVal ws As Worksheet, ByVal r As Long, ByVal label As String, _
        ByVal expected As Double, ByVal deductRoyalties As Boolean, _
        ByVal deductStartup As Boolean, ByVal sellLand As Boolean) As Boolean
    Dim fromVba As Double, fromSheet As Double, wsMain As Worksheet

    fromVba = ProjectNPV(40, 10, 15, 18.5, 15, 45, 8, 0.35, 0.12, _
                         deductRoyalties, deductStartup, sellLand)

    Set wsMain = ThisWorkbook.Worksheets("Main")
    wsMain.Range("M3").Value = IIf(deductRoyalties, 1, 0)
    wsMain.Range("M4").Value = IIf(deductStartup, 1, 0)
    wsMain.Range("M5").Value = IIf(sellLand, 1, 0)
    Application.Calculate
    fromSheet = wsMain.Range("N24").Value

    ' "Match" means the same to two decimals
    CheckCase = (Abs(fromVba - expected) < 0.005) And (Abs(fromSheet - expected) < 0.005)

    ws.Cells(r, 1).Value = label
    ws.Cells(r, 2).Value = expected
    ws.Cells(r, 3).Value = fromVba
    ws.Cells(r, 4).Value = fromSheet
    If CheckCase Then
        ws.Cells(r, 5).Value = "PASS"
    Else
        ws.Cells(r, 5).Value = "FAIL"
    End If
End Function

' Corrects the formulas on the hidden Main sheet and shows it.
' Main keeps its own sign rule: costs are negative there, except production cost.
' Safe to run more than once.
Private Sub FixMainSheet()
    Dim ws As Worksheet, r As Long
    Set ws = ThisWorkbook.Worksheets("Main")
    ws.Visible = xlSheetVisible

    ' Fixed-case inputs
    ws.Range("B3").Value = -10       ' land
    ws.Range("B4").Value = -15       ' royalties
    ws.Range("B5").Value = -40       ' depreciable capital
    ws.Range("B6").Value = -18.5     ' working capital
    ws.Range("B7").Value = -15       ' startup
    ws.Range("E3").Value = 45        ' sales
    ws.Range("E4").Value = 0.35      ' tax rate
    ws.Range("H3").Value = 8         ' production cost: now POSITIVE, because column K subtracts it
    ws.Range("H4").Value = 0.12      ' interest rate

    ' Switches for the modeling decisions (1 = yes, 0 = no)
    ws.Range("J3").Value = "Royalties deducted (1/0)"
    ws.Range("J4").Value = "Startup deducted (1/0)"
    ws.Range("J5").Value = "Land sold in yr 15 (1/0)"

    ' Year 2: tax saved on startup costs
    ws.Range("L11").Formula = "=B12+C12+F11*(1-tax*$M$4)"

    ' Years 3 to 15: royalties come out before tax or after tax, depending on the switch
    For r = 12 To 24
        ws.Range("K" & r).Formula = "=(1-tax)*(I" & r & "-J" & r & "-H" & r & "+$M$3*E" & r & ")"
        ws.Range("L" & r).Formula = "=K" & r & "+H" & r & "+(1-$M$3)*E" & r
    Next r

    ' Year 15: working capital comes BACK (V9 took it out a second time), and land is sold
    ws.Range("L24").Formula = "=K24+H24+(1-$M$3)*E24+G24-C24-$M$5*D24"
End Sub

Private Function GetFixedCaseSheet() As Worksheet
    Dim ws As Worksheet
    For Each ws In ThisWorkbook.Worksheets
        If ws.Name = "Fixed Case" Then
            Set GetFixedCaseSheet = ws
            Exit Function
        End If
    Next ws
    Set ws = ThisWorkbook.Worksheets.Add(After:=ThisWorkbook.Sheets(ThisWorkbook.Sheets.Count))
    ws.Name = "Fixed Case"
    Set GetFixedCaseSheet = ws
End Function
