Attribute VB_Name = "modResults"
Option Explicit

' ============================================================
' modResults: writes the results, summary numbers and histogram.
'   Histogram Data, column A   : one NPV per simulation
'   Histogram Data, columns F:H: counts behind the histogram
'   HistogramView              : summary numbers and the chart
' ============================================================

Public Sub ShowResults(ByRef results() As Double, ByVal deductRoyalties As Boolean)
    Dim wsData As Worksheet, wsView As Worksheet, rng As Range
    Dim n As Long, i As Long, numPositive As Long, numBins As Long
    Dim sharePositive As Double

    Set wsData = ThisWorkbook.Worksheets("Histogram Data")
    Set wsView = ThisWorkbook.Worksheets("HistogramView")

    ' Clear everything from the last run first
    DeleteCharts wsData
    DeleteCharts wsView
    wsData.Columns(1).ClearContents
    wsData.Range("F:H").ClearContents
    wsView.Range("A:B").ClearContents

    ' Write all results in one step (much faster than one cell at a time)
    n = UBound(results, 1)
    Set rng = wsData.Range("A1").Resize(n, 1)
    rng.Value = results

    numPositive = 0
    For i = 1 To n
        If results(i, 1) > 0 Then numPositive = numPositive + 1
    Next i
    sharePositive = numPositive / n

    ' Summary numbers
    wsView.Range("A1").Value = "NPV summary ($M)"
    wsView.Range("A2").Value = "Share of positive results"
    wsView.Range("B2").Value = sharePositive
    wsView.Range("A3").Value = "Average"
    wsView.Range("B3").Value = WorksheetFunction.Average(rng)
    wsView.Range("A4").Value = "Median"
    wsView.Range("B4").Value = WorksheetFunction.Median(rng)
    wsView.Range("A5").Value = "5th percentile"
    wsView.Range("B5").Value = WorksheetFunction.Percentile(rng, 0.05)
    wsView.Range("A6").Value = "95th percentile"
    wsView.Range("B6").Value = WorksheetFunction.Percentile(rng, 0.95)
    wsView.Range("A7").Value = "Simulations"
    wsView.Range("B7").Value = n
    wsView.Range("A8").Value = "Royalties deducted before tax"
    If deductRoyalties Then
        wsView.Range("B8").Value = "Yes"
    Else
        wsView.Range("B8").Value = "No"
    End If

    wsView.Range("A1").Font.Bold = True
    wsView.Range("B2").NumberFormat = "0.0%"
    wsView.Range("B3:B6").NumberFormat = "0.00"
    wsView.Range("B7").NumberFormat = "#,##0"
    wsView.Range("B2:B8").HorizontalAlignment = xlRight
    wsView.Columns(1).ColumnWidth = 30
    wsView.Columns(2).ColumnWidth = 12

    numBins = WriteBins(wsData, results)

    ' The numbers are already saved, so a chart problem shouldn't lose them
    On Error Resume Next
    DrawHistogram wsData, wsView, numBins
    If Err.Number <> 0 Then
        MsgBox "The numbers are ready, but the chart could not be drawn. Error " & _
               Err.Number & ": " & Err.Description, vbExclamation, "Monte Carlo Simulation"
    End If
    On Error GoTo 0
End Sub

' Counts results into bars of equal width. One bar always starts at exactly 0,
' so no bar mixes losses with gains. Returns the number of bars.
Private Function WriteBins(ByVal wsData As Worksheet, ByRef results() As Double) As Long
    Dim n As Long, i As Long, k As Long, numBins As Long, firstBin As Long
    Dim lo As Double, hi As Double, binWidth As Double, power As Double
    Dim counts() As Long, table() As Variant

    n = UBound(results, 1)
    lo = results(1, 1)
    hi = results(1, 1)
    For i = 2 To n
        If results(i, 1) < lo Then lo = results(i, 1)
        If results(i, 1) > hi Then hi = results(i, 1)
    Next i

    ' Round the bar width to 1, 2, 5 or 10 times a power of ten, for about 20 to 35 bars
    If hi - lo < 0.000001 Then
        binWidth = 1
    Else
        binWidth = (hi - lo) / 25
        power = 10 ^ Int(Log(binWidth) / Log(10))
        If binWidth / power < 1.5 Then
            binWidth = power
        ElseIf binWidth / power < 3.5 Then
            binWidth = 2 * power
        ElseIf binWidth / power < 7.5 Then
            binWidth = 5 * power
        Else
            binWidth = 10 * power
        End If
    End If

    firstBin = Int(lo / binWidth)
    numBins = Int(hi / binWidth) - firstBin + 1
    ReDim counts(1 To numBins)
    For i = 1 To n
        k = Int(results(i, 1) / binWidth) - firstBin + 1
        counts(k) = counts(k) + 1
    Next i

    ReDim table(1 To numBins, 1 To 3)
    For k = 1 To numBins
        table(k, 1) = (firstBin + k - 1) * binWidth
        If firstBin + k - 1 < 0 Then
            table(k, 2) = counts(k)
            table(k, 3) = 0
        Else
            table(k, 2) = 0
            table(k, 3) = counts(k)
        End If
    Next k

    wsData.Range("F1").Value = "Bar starts at ($M)"
    wsData.Range("G1").Value = "NPV below zero"
    wsData.Range("H1").Value = "NPV zero or above"
    wsData.Range("F2").Resize(numBins, 3).Value = table
    WriteBins = numBins
End Function

Private Sub DrawHistogram(ByVal wsData As Worksheet, ByVal wsView As Worksheet, ByVal numBins As Long)
    Dim co As ChartObject, s As Series

    Set co = wsView.ChartObjects.Add(wsView.Range("D1").Left, 5, 720, 400)
    co.Name = "NPV Histogram"

    With co.Chart
        .ChartType = xlColumnClustered
        Do While .SeriesCollection.Count > 0
            .SeriesCollection(1).Delete
        Loop

        Set s = .SeriesCollection.NewSeries
        s.Name = "NPV below zero"
        s.XValues = wsData.Range("F2").Resize(numBins, 1)
        s.Values = wsData.Range("G2").Resize(numBins, 1)
        s.Format.Fill.ForeColor.RGB = RGB(217, 95, 14)

        Set s = .SeriesCollection.NewSeries
        s.Name = "NPV zero or above"
        s.XValues = wsData.Range("F2").Resize(numBins, 1)
        s.Values = wsData.Range("H2").Resize(numBins, 1)
        s.Format.Fill.ForeColor.RGB = RGB(33, 102, 172)

        .ChartGroups(1).Overlap = 100
        .ChartGroups(1).GapWidth = 5
        .HasTitle = True
        .ChartTitle.Text = "Histogram of Simulated NPV"
        .HasLegend = True
        .Legend.Position = xlLegendPositionBottom
        .Axes(xlCategory).HasTitle = True
        .Axes(xlCategory).AxisTitle.Text = "NPV in $M (label shows where each bar starts)"
        .Axes(xlValue).HasTitle = True
        .Axes(xlValue).AxisTitle.Text = "Number of simulations"
    End With
End Sub

' Removes every chart on a sheet and leaves the buttons alone
Private Sub DeleteCharts(ByVal ws As Worksheet)
    Dim k As Long
    For k = ws.ChartObjects.Count To 1 Step -1
        ws.ChartObjects(k).Delete
    Next k
End Sub
