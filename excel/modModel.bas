Attribute VB_Name = "modModel"
Option Explicit

' ============================================================
' modModel: the calculation. No form or sheet code in here.
' All costs are entered as POSITIVE numbers, in $M.
' Rates are decimals (0.35 means 35%). Odds are percents (40 means 40%).
' ============================================================

' Same seed + same inputs = same results every time.
' Set this to 0 if you want different random numbers on each run.
Public Const RANDOM_SEED As Long = 42

Public Type ProjectInputs
    LandLow As Double
    LandMid As Double
    LandHigh As Double
    LandOddsLow As Double
    LandOddsMid As Double
    LandOddsHigh As Double
    RoyaltyLow As Double
    RoyaltyMode As Double
    RoyaltyHigh As Double
    CapitalAve As Double
    CapitalStdev As Double
    WorkCapMin As Double
    WorkCapMax As Double
    StartupAve As Double
    StartupStdev As Double
    SalesLow As Double
    SalesMode As Double
    SalesHigh As Double
    ProdLow As Double
    ProdMode As Double
    ProdHigh As Double
    TaxOddsLow As Double
    TaxOddsHigh As Double
    TaxRateLow As Double
    TaxRateHigh As Double
    InterestMin As Double
    InterestMax As Double
    NumSims As Long
    DeductRoyalties As Boolean
End Type

' ------------------------------------------------------------
' NPV of one project over 15 years
' ------------------------------------------------------------
Public Function ProjectNPV(ByVal capital As Double, ByVal land As Double, _
        ByVal royalties As Double, ByVal workCap As Double, ByVal startup As Double, _
        ByVal sales As Double, ByVal prodCost As Double, ByVal taxRate As Double, _
        ByVal rate As Double, ByVal deductRoyalties As Boolean, _
        Optional ByVal deductStartup As Boolean = True, _
        Optional ByVal sellLand As Boolean = True) As Double

    ' Decisions built in (see docs/model_spec.md):
    '  1. Royalties are deducted before tax when deductRoyalties is True.
    '  2. A loss year earns a tax benefit that year (assumes other company profits).
    '  3. Startup costs are deducted in year 2, when they are paid.
    '  4. Land is sold in year 15 at its purchase price, so there is no gain to tax.
    ' deductStartup and sellLand exist so the fixed-case check can turn them off.

    Dim macrs As Variant, yr As Long
    Dim ramp As Double, dep As Double, taxable As Double, cf As Double, total As Double

    macrs = Array(0.1429, 0.2449, 0.1749, 0.1249, 0.0893, 0.0892, 0.0893, 0.0446)

    total = 0
    For yr = 1 To 15
        Select Case yr
            Case 1      ' half the capital, plus land
                cf = -(0.5 * capital + land)

            Case 2      ' other half, plus working capital and startup
                cf = -(0.5 * capital + workCap + startup)
                If deductStartup Then cf = cf + startup * taxRate

            Case Else   ' operating years
                ramp = 1
                If yr = 3 Then ramp = 0.5
                If yr = 4 Then ramp = 0.8

                dep = 0
                If yr <= 10 Then dep = capital * macrs(LBound(macrs) + yr - 3)

                taxable = ramp * (sales - prodCost) - dep
                If deductRoyalties Then taxable = taxable - royalties

                ' Depreciation lowers tax but is not cash, so add it back
                cf = taxable * (1 - taxRate) + dep
                If Not deductRoyalties Then cf = cf - royalties

                If yr = 15 Then
                    cf = cf + workCap
                    If sellLand Then cf = cf + land
                End If
        End Select

        total = total + cf / (1 + rate) ^ (yr - 1)
    Next yr

    ProjectNPV = total
End Function

' ------------------------------------------------------------
' Run every simulation and put the NPVs in results(1 To n, 1 To 1)
' ------------------------------------------------------------
Public Sub RunSimulations(ByRef p As ProjectInputs, ByRef results() As Double)
    Dim i As Long
    Dim land As Double, royalties As Double, capital As Double, workCap As Double
    Dim startup As Double, sales As Double, prodCost As Double
    Dim taxRate As Double, rate As Double

    ReDim results(1 To p.NumSims, 1 To 1)

    If RANDOM_SEED = 0 Then
        Randomize
    Else
        Rnd -1                  ' this line is needed to make the seed repeatable
        Randomize RANDOM_SEED
    End If

    For i = 1 To p.NumSims
        land = DrawThree(p.LandLow, p.LandOddsLow, p.LandMid, p.LandOddsMid, p.LandHigh)
        royalties = DrawPert(p.RoyaltyLow, p.RoyaltyMode, p.RoyaltyHigh)
        capital = DrawNormal(p.CapitalAve, p.CapitalStdev)
        workCap = DrawUniform(p.WorkCapMin, p.WorkCapMax)
        startup = DrawNormal(p.StartupAve, p.StartupStdev)
        sales = DrawPert(p.SalesLow, p.SalesMode, p.SalesHigh)
        prodCost = DrawTriangular(p.ProdLow, p.ProdMode, p.ProdHigh)
        taxRate = DrawTwo(p.TaxRateLow, p.TaxOddsLow, p.TaxRateHigh)
        rate = DrawUniform(p.InterestMin, p.InterestMax)

        results(i, 1) = ProjectNPV(capital, land, royalties, workCap, startup, _
                                   sales, prodCost, taxRate, rate, p.DeductRoyalties)
    Next i
End Sub

' ------------------------------------------------------------
' Random draws, one function per distribution
' ------------------------------------------------------------

' Random number above 0 and below 1. (Rnd can return exactly 0,
' which would crash the normal distribution formula.)
Public Function RandomU() As Double
    Dim u As Double
    Do
        u = Rnd
    Loop While u <= 0
    RandomU = u
End Function

Public Function DrawThree(ByVal v1 As Double, ByVal odds1 As Double, _
        ByVal v2 As Double, ByVal odds2 As Double, ByVal v3 As Double) As Double
    Dim u As Double
    u = RandomU()
    If u < odds1 / 100 Then
        DrawThree = v1
    ElseIf u < (odds1 + odds2) / 100 Then
        DrawThree = v2
    Else
        DrawThree = v3
    End If
End Function

Public Function DrawTwo(ByVal v1 As Double, ByVal odds1 As Double, ByVal v2 As Double) As Double
    If RandomU() < odds1 / 100 Then
        DrawTwo = v1
    Else
        DrawTwo = v2
    End If
End Function

Public Function DrawUniform(ByVal minVal As Double, ByVal maxVal As Double) As Double
    DrawUniform = minVal + RandomU() * (maxVal - minVal)
End Function

' Normal, redrawn if negative (decision 5)
Public Function DrawNormal(ByVal ave As Double, ByVal stdev As Double) As Double
    Dim x As Double
    If stdev = 0 Then
        DrawNormal = ave
        Exit Function
    End If
    Do
        x = WorksheetFunction.Norm_Inv(RandomU(), ave, stdev)
    Loop While x < 0
    DrawNormal = x
End Function

Public Function DrawPert(ByVal low As Double, ByVal mode As Double, ByVal high As Double) As Double
    Dim a As Double, b As Double
    If high = low Then              ' avoids dividing by zero
        DrawPert = low
        Exit Function
    End If
    a = 1 + 4 * (mode - low) / (high - low)
    b = 1 + 4 * (high - mode) / (high - low)
    DrawPert = WorksheetFunction.Beta_Inv(RandomU(), a, b, low, high)
End Function

Public Function DrawTriangular(ByVal low As Double, ByVal mode As Double, ByVal high As Double) As Double
    Dim u As Double
    If high = low Then              ' avoids dividing by zero
        DrawTriangular = low
        Exit Function
    End If
    u = RandomU()
    If u < (mode - low) / (high - low) Then
        DrawTriangular = low + Sqr(u * (high - low) * (mode - low))
    Else
        DrawTriangular = high - Sqr((1 - u) * (high - low) * (high - mode))
    End If
End Function

' ------------------------------------------------------------
' Input check. Returns "" when everything is fine.
' ------------------------------------------------------------
Public Function CheckInputs(ByRef p As ProjectInputs) As String
    Dim m As String
    m = ""

    If p.LandLow < 0 Or p.LandMid < 0 Or p.LandHigh < 0 Then m = m & "- Land costs can't be negative." & vbCrLf
    If p.LandOddsLow < 0 Or p.LandOddsMid < 0 Or p.LandOddsHigh < 0 Then m = m & "- Land odds can't be negative." & vbCrLf
    If Abs(p.LandOddsLow + p.LandOddsMid + p.LandOddsHigh - 100) > 0.001 Then m = m & "- Land odds must add to 100." & vbCrLf

    m = m & CheckOrder("Royalties", p.RoyaltyLow, p.RoyaltyMode, p.RoyaltyHigh)
    m = m & CheckOrder("Sales revenue", p.SalesLow, p.SalesMode, p.SalesHigh)
    m = m & CheckOrder("Production costs", p.ProdLow, p.ProdMode, p.ProdHigh)

    If p.CapitalAve < 0 Or p.StartupAve < 0 Then m = m & "- Averages can't be negative. Enter costs as positive numbers." & vbCrLf
    If p.CapitalStdev < 0 Or p.StartupStdev < 0 Then m = m & "- Standard deviations can't be negative." & vbCrLf

    If p.WorkCapMin < 0 Then m = m & "- Working capital can't be negative." & vbCrLf
    If p.WorkCapMin > p.WorkCapMax Then m = m & "- Working capital: min is above max." & vbCrLf

    If p.TaxOddsLow < 0 Or p.TaxOddsHigh < 0 Then m = m & "- Tax odds can't be negative." & vbCrLf
    If Abs(p.TaxOddsLow + p.TaxOddsHigh - 100) > 0.001 Then m = m & "- Tax odds must add to 100." & vbCrLf
    If p.TaxRateLow < 0 Or p.TaxRateLow >= 1 Or p.TaxRateHigh < 0 Or p.TaxRateHigh >= 1 Then
        m = m & "- Enter tax rates as decimals, such as 0.35 for 35%." & vbCrLf
    End If

    If p.InterestMin < 0 Or p.InterestMin >= 1 Or p.InterestMax < 0 Or p.InterestMax >= 1 Then
        m = m & "- Enter interest rates as decimals, such as 0.10 for 10%." & vbCrLf
    End If
    If p.InterestMin > p.InterestMax Then m = m & "- Interest rate: min is above max." & vbCrLf

    If p.NumSims < 1 Or p.NumSims > 100000 Then m = m & "- Number of simulations must be from 1 to 100,000." & vbCrLf

    CheckInputs = m
End Function

Private Function CheckOrder(ByVal label As String, ByVal low As Double, _
        ByVal mode As Double, ByVal high As Double) As String
    CheckOrder = ""
    If low < 0 Then CheckOrder = "- " & label & " can't be negative." & vbCrLf
    If low > mode Or mode > high Then
        CheckOrder = CheckOrder & "- " & label & ": low, mode and high must be in order." & vbCrLf
    End If
End Function
