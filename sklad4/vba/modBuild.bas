Attribute VB_Name = "modBuild"
Option Compare Database
Option Explicit

' Построение запросов, форм и отчетов базы "Складской учет" (вариант на оценку 4).
'
' Таблицы, связи и данные лежат в заготовке базы (их создали заранее), а все остальное
' этот модуль строит автоматически: так все формы получаются одинаковыми по стилю,
' а имена объектов - понятными. Запустить построение можно из окна Immediate (Ctrl+G):
'     ? BuildAll("C:\путь\sql\", "C:\путь\ресурсы\", "C:\путь\построение.log")
' Все сообщения о ходе работы и ошибках пишутся в файл журнала.

Private Const BANNER_H As Double = 1.6      ' высота шапки, см
Private Const PANEL_W As Double = 9.3       ' ширина панели ввода слева
Private Const LBL_W As Double = 3.4
Private Const CTL_X As Double = 3.7
Private Const CTL_W As Double = 5.3
Private Const ROW_H As Double = 0.65
Private Const PITCH As Double = 0.95
Private Const FONT_NAME As String = "Segoe UI"

Private mSqlDir As String
Private mResDir As String
Private mLogPath As String
Private mTroubles As Long


' ================================================================ служебное

Private Function Cm(ByVal value As Double) As Long
    Cm = CLng(value * 567)
End Function

Private Function ColorNavy() As Long
    ColorNavy = RGB(24, 54, 94)
End Function

Private Function ColorBlue() As Long
    ColorBlue = RGB(31, 111, 176)
End Function

Private Function ColorTeal() As Long
    ColorTeal = RGB(0, 140, 134)
End Function

Private Function ColorPage() As Long
    ColorPage = RGB(232, 239, 247)
End Function

Private Function ColorText() As Long
    ColorText = RGB(33, 43, 54)
End Function

Private Sub Say(ByVal message As String)
    Dim f As Integer
    On Error Resume Next
    f = FreeFile
    Open mLogPath For Append As #f
    Print #f, Format$(Now, "hh:nn:ss") & "  " & message
    Close #f
    SysCmd acSysCmdSetStatus, message
End Sub

Private Sub Trouble(ByVal message As String)
    mTroubles = mTroubles + 1
    Say "ОШИБКА: " & message
End Sub

Private Sub CheckStep(ByVal title As String)
    If Err.Number <> 0 Then
        Trouble title & ": " & Err.Description & " (код " & Err.Number & ")"
        Err.Clear
    Else
        Say "готово: " & title
    End If
End Sub

Private Function AddSlash(ByVal path As String) As String
    If Right$(path, 1) <> "\" Then path = path & "\"
    AddSlash = path
End Function

Private Function FileExists(ByVal path As String) As Boolean
    On Error Resume Next
    FileExists = (Len(Dir$(path)) > 0)
End Function

' Безопасно задает свойство: если что-то не получилось, пишет в журнал и идет дальше.
Private Sub Prop(ByVal obj As Object, ByVal propName As String, ByVal value As Variant)
    If obj Is Nothing Then Exit Sub
    On Error Resume Next
    CallByName obj, propName, VbLet, value
    If Err.Number <> 0 Then
        Say "  предупреждение: свойство " & propName & " не задано (" & Err.Description & ")"
        Err.Clear
    End If
End Sub

Private Sub DeleteIfExists(ByVal kind As Long, ByVal objName As String)
    On Error Resume Next
    DoCmd.DeleteObject kind, objName
    Err.Clear
End Sub

Private Function ReadUtf8(ByVal path As String) As String
    Dim st As Object
    Set st = CreateObject("ADODB.Stream")
    st.Type = 2
    st.Charset = "utf-8"
    st.Open
    st.LoadFromFile path
    ReadUtf8 = st.ReadText
    st.Close
End Function


' ================================================================ запросы

Private Sub CreateQueries()
    Dim db As DAO.Database
    Dim names() As String, sorted As Boolean
    Dim count As Long, i As Long, j As Long
    Dim fileName As String, queryName As String, sqlText As String, tmp As String

    Set db = CurrentDb
    ReDim names(0 To 200)
    fileName = Dir$(mSqlDir & "*.sql")
    Do While Len(fileName) > 0
        names(count) = fileName
        count = count + 1
        fileName = Dir$
    Loop
    If count = 0 Then
        Trouble "в папке " & mSqlDir & " нет файлов запросов"
        Exit Sub
    End If

    ' файлы названы с номерами (01, 02...), по номерам и создаем: так запросы,
    ' которые опираются на другие запросы, создаются позже тех, на которые опираются
    For i = 0 To count - 2
        For j = i + 1 To count - 1
            If StrComp(names(i), names(j), vbBinaryCompare) > 0 Then
                tmp = names(i)
                names(i) = names(j)
                names(j) = tmp
            End If
        Next j
    Next i

    For i = 0 To count - 1
        queryName = Mid$(names(i), 4, Len(names(i)) - 3 - 4)
        sqlText = ReadUtf8(mSqlDir & names(i))
        On Error Resume Next
        db.QueryDefs.Delete queryName
        Err.Clear
        db.CreateQueryDef queryName, sqlText
        If Err.Number <> 0 Then
            Trouble "запрос " & queryName & ": " & Err.Description
            Err.Clear
        End If
        On Error GoTo 0
    Next i
    db.QueryDefs.Refresh
    Say "создано запросов: " & count
End Sub


' ================================================================ общие элементы форм

Private Function NewCtl(frm As Form, ByVal kind As Long, ByVal x As Double, ByVal y As Double, _
                        ByVal w As Double, ByVal h As Double, Optional ByVal src As String = "") As Control
    Dim made As Control
    On Error Resume Next
    Set made = CreateControl(frm.Name, kind, acDetail, "", src, Cm(x), Cm(y), Cm(w), Cm(h))
    If made Is Nothing Then Trouble "не создан элемент на форме " & frm.Name & " (тип " & kind & ")"
    Set NewCtl = made
End Function

' Создает пустую форму с шапкой: картинка, логотип и название.
' Ширина формы выбирается под содержимое: узкая - для форм ввода, широкая - для главной.
Private Function NewForm(ByVal title As String, ByVal heightCm As Double, Optional ByVal widthCm As Double = 10.4) As Form
    Dim frm As Form, banner As Control, logo As Control, head As Control
    Dim bannerFile As String

    Set frm = CreateForm
    Prop frm, "Caption", title
    Prop frm, "NavigationButtons", False
    Prop frm, "RecordSelectors", False
    Prop frm, "ScrollBars", 0
    Prop frm, "DividingLines", False
    Prop frm, "AutoCenter", True
    Prop frm, "MinMaxButtons", 0
    Prop frm, "BorderStyle", 1
    Prop frm, "Width", Cm(widthCm)
    Prop frm, "OnLoad", "=InitForm([Form])"
    Prop frm.Section(0), "BackColor", ColorPage()
    Prop frm.Section(0), "Height", Cm(heightCm)

    If widthCm <= 12 Then
        bannerFile = "шапка_узкая.png"
    ElseIf widthCm <= 18 Then
        bannerFile = "шапка_средняя.png"
    Else
        bannerFile = "шапка_широкая.png"
    End If

    If FileExists(mResDir & bannerFile) Then
        Set banner = NewCtl(frm, acImage, 0, 0, widthCm, BANNER_H)
        Prop banner, "Name", "рис_Шапка"
        Prop banner, "PictureType", 0
        Prop banner, "Picture", mResDir & bannerFile
        Prop banner, "SizeMode", 1
        Prop banner, "BorderStyle", 0
    Else
        Set banner = NewCtl(frm, acRectangle, 0, 0, widthCm, BANNER_H)
        Prop banner, "BackColor", ColorNavy()
        Prop banner, "BorderStyle", 0
    End If

    If FileExists(mResDir & "логотип.png") Then
        Set logo = NewCtl(frm, acImage, 0.3, 0.15, 1.3, 1.3)
        Prop logo, "Name", "рис_Логотип"
        Prop logo, "PictureType", 0
        Prop logo, "Picture", mResDir & "логотип.png"
        Prop logo, "SizeMode", 3
        Prop logo, "BackStyle", 0
        Prop logo, "BorderStyle", 0
    End If

    Set head = NewCtl(frm, acLabel, 1.9, 0.28, widthCm - 2.2, 1.05)
    Prop head, "Name", "подпись_Заголовок"
    Prop head, "Caption", title
    Prop head, "BackStyle", 0
    Prop head, "ForeColor", RGB(255, 255, 255)
    Prop head, "FontName", FONT_NAME
    Prop head, "FontSize", 16
    Prop head, "FontBold", True

    Set NewForm = frm
End Function

' Сохраняет форму под нужным именем (пока строили, у нее было временное имя).
Private Sub FinishForm(frm As Form, ByVal finalName As String)
    Dim tmp As String
    tmp = frm.Name
    DeleteIfExists acForm, finalName
    On Error Resume Next
    DoCmd.Close acForm, tmp, acSaveYes
    DoCmd.Rename finalName, acForm, tmp
    If Err.Number <> 0 Then
        Trouble "форма " & finalName & " не сохранена: " & Err.Description
        Err.Clear
    Else
        Say "форма " & finalName
    End If
End Sub

' Белая панель с заголовком, внутри которой стоят поля ввода.
Private Sub AddPanel(frm As Form, ByVal title As String, ByVal x As Double, ByVal y As Double, _
                     ByVal w As Double, ByVal h As Double)
    Dim box As Control, cap As Control
    Set box = NewCtl(frm, acRectangle, x, y, w, h)
    Prop box, "BackColor", RGB(255, 255, 255)
    Prop box, "BorderColor", RGB(190, 203, 219)
    Prop box, "BorderStyle", 1
    Prop box, "SpecialEffect", 0
    Set cap = NewCtl(frm, acLabel, x + 0.3, y + 0.12, w - 0.6, 0.65)
    Prop cap, "Caption", title
    Prop cap, "BackStyle", 0
    Prop cap, "ForeColor", ColorTeal()
    Prop cap, "FontName", FONT_NAME
    Prop cap, "FontSize", 11
    Prop cap, "FontBold", True
End Sub

Private Sub PlaceLabel(ctl As Control, ByVal caption As String, ByVal x As Double, ByVal y As Double, _
                       Optional ByVal w As Double = LBL_W)
    Dim lbl As Object
    If ctl Is Nothing Then Exit Sub
    On Error Resume Next
    Set lbl = ctl.Controls(0)
    On Error GoTo 0
    If lbl Is Nothing Then Exit Sub
    Prop lbl, "Caption", caption
    Prop lbl, "Left", Cm(x)
    Prop lbl, "Top", Cm(y)
    Prop lbl, "Width", Cm(w)
    Prop lbl, "Height", Cm(ROW_H)
    Prop lbl, "BackStyle", 0
    Prop lbl, "TextAlign", 1
    Prop lbl, "ForeColor", ColorText()
    Prop lbl, "FontName", FONT_NAME
    Prop lbl, "FontSize", 10
End Sub

Private Sub StyleInput(ctl As Control)
    Prop ctl, "BackColor", RGB(255, 255, 255)
    Prop ctl, "BorderColor", RGB(150, 166, 186)
    Prop ctl, "BorderStyle", 1
    Prop ctl, "ForeColor", ColorText()
    Prop ctl, "FontName", FONT_NAME
    Prop ctl, "FontSize", 10
End Sub

Private Function AddText(frm As Form, ByVal ctlName As String, ByVal caption As String, _
                         ByVal x As Double, ByVal y As Double, Optional ByVal tagText As String = "") As Control
    Dim ctl As Control
    Set ctl = NewCtl(frm, acTextBox, x + CTL_X, y, CTL_W, ROW_H)
    Prop ctl, "Name", ctlName
    StyleInput ctl
    Prop ctl, "Tag", tagText
    Prop ctl, "OnGotFocus", "=RussianKeyboard()"
    PlaceLabel ctl, caption, x + 0.3, y
    Set AddText = ctl
End Function

Private Function AddNumber(frm As Form, ByVal ctlName As String, ByVal caption As String, _
                           ByVal x As Double, ByVal y As Double, ByVal decimals As Long) As Control
    Dim ctl As Control
    Set ctl = NewCtl(frm, acTextBox, x + CTL_X, y, CTL_W, ROW_H)
    Prop ctl, "Name", ctlName
    StyleInput ctl
    Prop ctl, "Format", "Standard"
    Prop ctl, "DecimalPlaces", decimals
    Prop ctl, "TextAlign", 3
    PlaceLabel ctl, caption, x + 0.3, y
    Set AddNumber = ctl
End Function

Private Function AddDate(frm As Form, ByVal ctlName As String, ByVal caption As String, _
                         ByVal x As Double, ByVal y As Double) As Control
    Dim ctl As Control
    Set ctl = NewCtl(frm, acTextBox, x + CTL_X, y, CTL_W, ROW_H)
    Prop ctl, "Name", ctlName
    StyleInput ctl
    Prop ctl, "Format", "Short Date"
    Prop ctl, "ShowDatePicker", 1
    Prop ctl, "Tag", "сегодня"
    PlaceLabel ctl, caption, x + 0.3, y
    Set AddDate = ctl
End Function

Private Function AddCombo(frm As Form, ByVal ctlName As String, ByVal caption As String, _
                          ByVal x As Double, ByVal y As Double, ByVal sql As String, _
                          ByVal columns As Long, ByVal widths As String, _
                          Optional ByVal afterUpdate As String = "", _
                          Optional ByVal labelW As Double = LBL_W, Optional ByVal ctlW As Double = CTL_W, _
                          Optional ByVal ctlOffset As Double = CTL_X) As Control
    Dim ctl As Control
    Set ctl = NewCtl(frm, acComboBox, x + ctlOffset, y, ctlW, ROW_H)
    Prop ctl, "Name", ctlName
    StyleInput ctl
    Prop ctl, "RowSourceType", "Table/Query"
    Prop ctl, "RowSource", sql
    Prop ctl, "ColumnCount", columns
    Prop ctl, "ColumnWidths", widths
    Prop ctl, "BoundColumn", 1
    Prop ctl, "LimitToList", True
    Prop ctl, "AutoExpand", True
    Prop ctl, "ListRows", 12
    If afterUpdate <> "" Then Prop ctl, "AfterUpdate", afterUpdate
    PlaceLabel ctl, caption, x + 0.3, y, labelW
    Set AddCombo = ctl
End Function

' Кнопка. kind: "добавить", "основная", "переход", "выход".
Private Function AddButton(frm As Form, ByVal btnName As String, ByVal caption As String, _
                           ByVal x As Double, ByVal y As Double, ByVal w As Double, ByVal h As Double, _
                           ByVal kind As String, ByVal onClick As String, ByVal tagText As String, _
                           Optional ByVal hint As String = "") As Control
    Dim btn As Control, back As Long, hover As Long
    Select Case kind
        Case "добавить"
            back = RGB(0, 140, 134): hover = RGB(0, 108, 103)
        Case "основная"
            back = RGB(31, 111, 176): hover = RGB(22, 84, 138)
        Case "выход"
            back = RGB(176, 52, 52): hover = RGB(136, 36, 36)
        Case Else
            back = RGB(70, 94, 128): hover = RGB(48, 68, 98)
    End Select
    Set btn = NewCtl(frm, acCommandButton, x, y, w, h)
    Prop btn, "Name", btnName
    Prop btn, "Caption", caption
    Prop btn, "OnClick", onClick
    Prop btn, "Tag", tagText
    Prop btn, "BackColor", back
    Prop btn, "ForeColor", RGB(255, 255, 255)
    Prop btn, "HoverColor", hover
    Prop btn, "HoverForeColor", RGB(255, 255, 255)
    Prop btn, "PressedColor", hover
    Prop btn, "PressedForeColor", RGB(255, 255, 255)
    Prop btn, "BorderColor", back
    Prop btn, "FontName", FONT_NAME
    Prop btn, "FontSize", 10.5
    Prop btn, "FontBold", True
    If hint <> "" Then Prop btn, "ControlTipText", hint
    Set AddButton = btn
End Function

Private Sub AddHomeButton(frm As Form, ByVal y As Double)
    AddButton frm, "кн_На_главную", "На главную", 0.5, y, 4.2, 0.9, "переход", "=GoForm()", "ф_Главная", _
              "Вернуться в главное меню"
End Sub

Private Function AddSubform(frm As Form, ByVal heading As String, ByVal subName As String, _
                            ByVal x As Double, ByVal y As Double, ByVal w As Double, ByVal h As Double, _
                            Optional ByVal linkChild As String = "", Optional ByVal linkMaster As String = "") As Control
    Dim cap As Control, sf As Control
    Set cap = NewCtl(frm, acLabel, x, y, w, 0.55)
    Prop cap, "Caption", heading
    Prop cap, "BackStyle", 0
    Prop cap, "ForeColor", ColorNavy()
    Prop cap, "FontName", FONT_NAME
    Prop cap, "FontSize", 11
    Prop cap, "FontBold", True

    Set sf = NewCtl(frm, acSubform, x, y + 0.6, w, h)
    Prop sf, "Name", "пф_" & subName
    Prop sf, "SourceObject", "Form." & subName
    If linkChild <> "" Then
        Prop sf, "LinkChildFields", linkChild
        Prop sf, "LinkMasterFields", linkMaster
    End If
    Prop sf, "BorderStyle", 1
    Prop sf, "BorderColor", RGB(150, 166, 186)
    On Error Resume Next
    sf.Controls(0).Visible = False
    Set AddSubform = sf
End Function


' ================================================================ подчиненная форма с возможностью правки

' Подчиненная форма с возможностью исправлять данные (строки приходной накладной).
Private Sub MakeEditableLinesForm(ByVal formName As String)
    Dim frm As Form, ctl As Control

    On Error GoTo Fail
    Set frm = CreateForm
    Prop frm, "RecordSource", "Выборка_Строки_прихода_для_правки"
    Prop frm, "DefaultView", 2
    Prop frm, "ViewsAllowed", 1
    Prop frm, "AllowEdits", True
    Prop frm, "AllowAdditions", False
    Prop frm, "AllowDeletions", False
    Prop frm, "NavigationButtons", False
    Prop frm, "RecordSelectors", True
    Prop frm, "DatasheetFontName", FONT_NAME
    Prop frm, "DatasheetFontHeight", 10
    Prop frm, "DatasheetBackColor", RGB(255, 252, 232)
    Prop frm, "DatasheetGridlinesColor", RGB(205, 214, 226)
    Prop frm, "AfterUpdate", "=RefreshAfterEdit()"

    Set ctl = NewCtl(frm, acTextBox, 0.2, 0.2, 3, 0.6, "КодСтрокиПрихода")
    Prop ctl, "ColumnHidden", True
    Set ctl = NewCtl(frm, acTextBox, 0.2, 1, 3, 0.6, "КодПриходной")
    Prop ctl, "ColumnHidden", True

    Set ctl = NewCtl(frm, acComboBox, 0.2, 1.8, 7, 0.6, "КодТовара")
    Prop ctl, "Name", "КодТовара"
    Prop ctl, "RowSourceType", "Table/Query"
    Prop ctl, "RowSource", "SELECT КодТовара, Артикул & ' ' & НаименованиеТовара FROM Товары ORDER BY Артикул;"
    Prop ctl, "ColumnCount", 2
    Prop ctl, "ColumnWidths", "0cm;7cm"
    Prop ctl, "BoundColumn", 1
    Prop ctl, "LimitToList", True
    Prop ctl, "ColumnWidth", Cm(8)
    On Error Resume Next
    ctl.Controls(0).Caption = "Товар"
    On Error GoTo Fail

    Set ctl = NewCtl(frm, acTextBox, 0.2, 2.6, 3, 0.6, "Количество")
    Prop ctl, "ColumnWidth", Cm(3)
    Prop ctl, "Format", "#,##0"
    Set ctl = NewCtl(frm, acTextBox, 0.2, 3.4, 3, 0.6, "ЦенаЗакупки")
    Prop ctl, "ColumnWidth", Cm(3.4)
    Prop ctl, "Format", "#,##0.00"
    On Error Resume Next
    ctl.Controls(0).Caption = "Цена закупки"
    On Error GoTo Fail

    FinishForm frm, formName
    Exit Sub
Fail:
    Trouble "форма " & formName & ": " & Err.Description
End Sub

' Форма на основе таблицы: данные таблицы «Поставщики» показаны в виде таблицы, их можно править.
Private Sub MakeSuppliersTableForm(ByVal formName As String)
    Dim frm As Form, ctl As Control

    On Error GoTo Fail
    Set frm = CreateForm
    Prop frm, "Caption", "Поставщики (таблица)"
    Prop frm, "RecordSource", "Поставщики"
    Prop frm, "DefaultView", 2
    Prop frm, "ViewsAllowed", 1
    Prop frm, "AllowEdits", True
    Prop frm, "AllowAdditions", False
    Prop frm, "AllowDeletions", False
    Prop frm, "NavigationButtons", False
    Prop frm, "RecordSelectors", True
    Prop frm, "DatasheetFontName", FONT_NAME
    Prop frm, "DatasheetFontHeight", 10
    Prop frm, "DatasheetBackColor", RGB(255, 255, 255)
    Prop frm, "DatasheetGridlinesColor", RGB(205, 214, 226)

    Set ctl = NewCtl(frm, acTextBox, 0.2, 0.2, 3, 0.6, "КодПоставщика")
    Prop ctl, "ColumnHidden", True

    Set ctl = NewCtl(frm, acTextBox, 0.2, 1, 3, 0.6, "НазваниеПоставщика")
    Prop ctl, "ColumnWidth", Cm(6)
    On Error Resume Next
    ctl.Controls(0).Caption = "Название"
    On Error GoTo Fail

    Set ctl = NewCtl(frm, acTextBox, 0.2, 1.8, 3, 0.6, "КонтактноеЛицо")
    Prop ctl, "ColumnWidth", Cm(4.5)
    On Error Resume Next
    ctl.Controls(0).Caption = "Контактное лицо"
    On Error GoTo Fail

    Set ctl = NewCtl(frm, acTextBox, 0.2, 2.6, 3, 0.6, "Телефон")
    Prop ctl, "ColumnWidth", Cm(3.5)

    Set ctl = NewCtl(frm, acTextBox, 0.2, 3.4, 3, 0.6, "Город")
    Prop ctl, "ColumnWidth", Cm(3.5)

    FinishForm frm, formName
    Exit Sub
Fail:
    Trouble "форма " & formName & ": " & Err.Description
End Sub

Private Sub BuildSubforms()
    On Error Resume Next
    MakeEditableLinesForm "пф_Строки_для_правки"
    MakeSuppliersTableForm "ф_Таблица_поставщиков"
End Sub


' ================================================================ запросы для выпадающих списков

Private Function SqlCategories() As String
    SqlCategories = "SELECT КодКатегории, НазваниеКатегории FROM Категории_товаров ORDER BY НазваниеКатегории;"
End Function

Private Function SqlPositions() As String
    SqlPositions = "SELECT КодДолжности, НазваниеДолжности FROM Должности ORDER BY НазваниеДолжности;"
End Function

Private Function SqlSuppliers() As String
    SqlSuppliers = "SELECT КодПоставщика, НазваниеПоставщика FROM Поставщики ORDER BY НазваниеПоставщика;"
End Function

Private Function SqlReceivers() As String
    SqlReceivers = "SELECT КодПолучателя, НазваниеПолучателя FROM Получатели ORDER BY НазваниеПолучателя;"
End Function

Private Function SqlEmployees() As String
    SqlEmployees = "SELECT КодСотрудника, Фамилия & ' ' & Имя FROM Сотрудники ORDER BY Фамилия;"
End Function

Private Function SqlIncomeDocs() As String
    SqlIncomeDocs = "SELECT КодПриходной, НомерНакладной FROM Приходные_накладные ORDER BY КодПриходной DESC;"
End Function

Private Function SqlExpenseDocs() As String
    SqlExpenseDocs = "SELECT КодРасходной, НомерНакладной FROM Расходные_накладные ORDER BY КодРасходной DESC;"
End Function

Private Function SqlProductsWithPrices() As String
    SqlProductsWithPrices = "SELECT КодТовара, Артикул & ' ' & НаименованиеТовара, ЗакупочнаяЦена, ОтпускнаяЦена " & _
                            "FROM Товары ORDER BY Артикул;"
End Function

Private Function SqlProducts() As String
    SqlProducts = "SELECT КодТовара, Артикул & ' ' & НаименованиеТовара FROM Товары ORDER BY Артикул;"
End Function


' ================================================================ формы ввода данных

Private Sub BuildDirectoriesForm()
    Dim frm As Form
    Set frm = NewForm("Категории и должности", 10)

    AddPanel frm, "Новая категория товаров", 0.5, 2, PANEL_W, 3
    AddText frm, "p_НазваниеКатегории", "Название категории", 0.5, 2.85
    AddButton frm, "кн_Добавить_категорию", "Добавить категорию", 0.8, 3.75, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Категории|Категория добавлена.", "Добавить категорию в справочник"

    AddPanel frm, "Новая должность сотрудника", 0.5, 5.4, PANEL_W, 3
    AddText frm, "p_НазваниеДолжности", "Название должности", 0.5, 6.25
    AddButton frm, "кн_Добавить_должность", "Добавить должность", 0.8, 7.15, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Должности|Должность добавлена.", "Добавить должность в справочник"

    AddHomeButton frm, 8.85
    FinishForm frm, "ф_Справочники"
End Sub

Private Sub BuildEmployeesForm()
    Dim frm As Form
    Set frm = NewForm("Сотрудники склада", 10.4)

    AddPanel frm, "Новый сотрудник", 0.5, 2, PANEL_W, 6.8
    AddText frm, "p_Фамилия", "Фамилия", 0.5, 2.85
    AddText frm, "p_Имя", "Имя", 0.5, 3.8
    AddText frm, "p_Отчество", "Отчество", 0.5, 4.75, "необязательно"
    AddText frm, "p_Телефон", "Телефон", 0.5, 5.7
    AddCombo frm, "p_КодДолжности", "Должность", 0.5, 6.65, SqlPositions(), 2, "0cm;5cm"
    AddButton frm, "кн_Добавить_сотрудника", "Добавить сотрудника", 0.8, 7.7, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Сотрудника|Сотрудник добавлен.", "Записать нового сотрудника"

    AddHomeButton frm, 9.25
    FinishForm frm, "ф_Сотрудники"
End Sub

Private Sub BuildSuppliersForm()
    Dim frm As Form
    Set frm = NewForm("Поставщики", 9.7)

    AddPanel frm, "Новый поставщик", 0.5, 2, PANEL_W, 5.85
    AddText frm, "p_НазваниеПоставщика", "Название", 0.5, 2.85
    AddText frm, "p_КонтактноеЛицо", "Контактное лицо", 0.5, 3.8
    AddText frm, "p_Телефон", "Телефон", 0.5, 4.75
    AddText frm, "p_Город", "Город", 0.5, 5.7
    AddButton frm, "кн_Добавить_поставщика", "Добавить поставщика", 0.8, 6.75, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Поставщика|Поставщик добавлен.", "Записать нового поставщика"

    AddHomeButton frm, 8.3
    FinishForm frm, "ф_Поставщики"
End Sub

Private Sub BuildReceiversForm()
    Dim frm As Form
    Set frm = NewForm("Получатели товара", 8.7)

    AddPanel frm, "Новый получатель", 0.5, 2, PANEL_W, 4.9
    AddText frm, "p_НазваниеПолучателя", "Название", 0.5, 2.85
    AddText frm, "p_Адрес", "Адрес", 0.5, 3.8
    AddText frm, "p_Телефон", "Телефон", 0.5, 4.75
    AddButton frm, "кн_Добавить_получателя", "Добавить получателя", 0.8, 5.8, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Получателя|Получатель добавлен.", "Записать нового получателя"

    AddHomeButton frm, 7.3
    FinishForm frm, "ф_Получатели"
End Sub

Private Sub BuildProductsForm()
    Dim frm As Form
    Set frm = NewForm("Товары", 12.5)

    AddPanel frm, "Новый товар", 0.5, 2, PANEL_W, 8.7
    AddText frm, "p_Артикул", "Артикул", 0.5, 2.85
    AddText frm, "p_НаименованиеТовара", "Наименование", 0.5, 3.8
    AddCombo frm, "p_КодКатегории", "Категория", 0.5, 4.75, SqlCategories(), 2, "0cm;5cm"
    AddText frm, "p_ЕдиницаИзмерения", "Единица (шт, уп...)", 0.5, 5.7
    AddNumber frm, "p_ЗакупочнаяЦена", "Закупочная цена", 0.5, 6.65, 2
    AddNumber frm, "p_ОтпускнаяЦена", "Отпускная цена", 0.5, 7.6, 2
    AddNumber frm, "p_МинимальныйОстаток", "Минимальный остаток", 0.5, 8.55, 0
    AddButton frm, "кн_Добавить_товар", "Добавить товар", 0.8, 9.6, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Товара|Товар добавлен в справочник.", "Записать новый товар"

    AddHomeButton frm, 11.1
    FinishForm frm, "ф_Товары"
End Sub

Private Sub BuildIncomeForm()
    Dim frm As Form
    Set frm = NewForm("Приход товара", 15.8)

    AddPanel frm, "1. Новая приходная накладная", 0.5, 2, PANEL_W, 5.85
    AddText frm, "p_НомерПриходной", "Номер накладной", 0.5, 2.85
    AddDate frm, "p_ДатаПоступления", "Дата поступления", 0.5, 3.8
    AddCombo frm, "p_КодПоставщика", "Поставщик", 0.5, 4.75, SqlSuppliers(), 2, "0cm;5cm"
    AddCombo frm, "p_КодСотрудникаПриемка", "Принял сотрудник", 0.5, 5.7, SqlEmployees(), 2, "0cm;5cm"
    AddButton frm, "кн_Создать_приходную", "Создать накладную", 0.8, 6.75, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Приходной_накладной|Приходная накладная создана. Теперь добавьте в нее товары.", _
              "Записать шапку накладной"

    AddPanel frm, "2. Добавить товар в накладную", 0.5, 8.1, PANEL_W, 5.85
    AddCombo frm, "p_КодПриходной", "Накладная", 0.5, 8.95, SqlIncomeDocs(), 2, "0cm;5cm"
    AddCombo frm, "p_КодТовараПриход", "Товар", 0.5, 9.9, SqlProductsWithPrices(), 4, "0cm;8cm;0cm;0cm", "=FillPrice()"
    AddNumber frm, "p_КоличествоПриход", "Количество", 0.5, 10.85, 0
    AddNumber frm, "p_ЦенаЗакупки", "Цена закупки", 0.5, 11.8, 2
    AddButton frm, "кн_Добавить_строку_прихода", "Добавить товар в накладную", 0.8, 12.85, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Строки_прихода|Товар добавлен в приходную накладную.", _
              "Записать строку накладной"

    AddHomeButton frm, 14.4
    FinishForm frm, "ф_Приход_товара"
End Sub

Private Sub BuildExpenseForm()
    Dim frm As Form
    Set frm = NewForm("Расход товара", 15.8)

    AddPanel frm, "1. Новая расходная накладная", 0.5, 2, PANEL_W, 5.85
    AddText frm, "p_НомерРасходной", "Номер накладной", 0.5, 2.85
    AddDate frm, "p_ДатаОтпуска", "Дата отпуска", 0.5, 3.8
    AddCombo frm, "p_КодПолучателя", "Получатель", 0.5, 4.75, SqlReceivers(), 2, "0cm;5cm"
    AddCombo frm, "p_КодСотрудникаОтпуск", "Отпустил сотрудник", 0.5, 5.7, SqlEmployees(), 2, "0cm;5cm"
    AddButton frm, "кн_Создать_расходную", "Создать накладную", 0.8, 6.75, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Расходной_накладной|Расходная накладная создана. Теперь добавьте в нее товары.", _
              "Записать шапку накладной"

    AddPanel frm, "2. Добавить товар в накладную", 0.5, 8.1, PANEL_W, 5.85
    AddCombo frm, "p_КодРасходной", "Накладная", 0.5, 8.95, SqlExpenseDocs(), 2, "0cm;5cm"
    AddCombo frm, "p_КодТовараРасход", "Товар", 0.5, 9.9, SqlProductsWithPrices(), 4, "0cm;8cm;0cm;0cm", "=FillPrice()"
    AddNumber frm, "p_КоличествоРасход", "Количество", 0.5, 10.85, 0
    AddNumber frm, "p_ЦенаОтпуска", "Цена отпуска", 0.5, 11.8, 2
    AddButton frm, "кн_Добавить_строку_расхода", "Добавить товар в накладную", 0.8, 12.85, 8.7, 0.9, "добавить", _
              "=RunAction()", "Добавление_Строки_расхода|Товар добавлен в расходную накладную.||остаток", _
              "Записать строку накладной (проверяется остаток на складе)"

    AddHomeButton frm, 14.4
    FinishForm frm, "ф_Расход_товара"
End Sub


' ================================================================ формы изменения данных

Private Sub BuildPricesForm()
    Dim frm As Form
    Set frm = NewForm("Цены и индексация", 16.2)

    AddPanel frm, "Изменить цену одного товара", 0.5, 2, PANEL_W, 3.95
    AddCombo frm, "p_КодТовараЦена", "Товар", 0.5, 2.85, SqlProducts(), 2, "0cm;8cm"
    AddNumber frm, "p_НоваяОтпускнаяЦена", "Новая цена", 0.5, 3.8, 2
    AddButton frm, "кн_Изменить_цену", "Изменить цену", 0.8, 4.85, 8.7, 0.9, "добавить", "=RunAction()", _
              "Обновление_Отпускная_цена_товара|Цена товара изменена."

    AddPanel frm, "Индексация цен категории", 0.5, 6.2, PANEL_W, 3.95
    AddCombo frm, "p_КодКатегорииИндекс", "Категория", 0.5, 7.05, SqlCategories(), 2, "0cm;5cm"
    AddNumber frm, "p_ПроцентИндексации", "Процент (можно -)", 0.5, 8, 1
    AddButton frm, "кн_Индексация", "Проиндексировать цены", 0.8, 9.05, 8.7, 0.9, "добавить", "=RunAction()", _
              "Обновление_Индексация_цен_категории|Цены категории пересчитаны.|Изменить цены всех товаров выбранной категории?"

    AddPanel frm, "Минимальный остаток товара", 0.5, 10.4, PANEL_W, 3.95
    AddCombo frm, "p_КодТовараМинимум", "Товар", 0.5, 11.25, SqlProducts(), 2, "0cm;8cm"
    AddNumber frm, "p_НовыйМинимум", "Новый минимум", 0.5, 12.2, 0
    AddButton frm, "кн_Изменить_минимум", "Изменить минимум", 0.8, 13.25, 8.7, 0.9, "добавить", "=RunAction()", _
              "Обновление_Минимальный_остаток_товара|Минимальный остаток изменен."

    AddHomeButton frm, 14.8
    FinishForm frm, "ф_Цены_товаров"
End Sub

Private Sub BuildServiceForm()
    Dim frm As Form, note As Control
    Set frm = NewForm("Обслуживание склада", 9.2)

    AddPanel frm, "Товары без движения", 0.5, 2, PANEL_W, 5.3
    Set note = NewCtl(frm, acLabel, 0.8, 2.85, 8.7, 2.3)
    Prop note, "Caption", "Если по товару не было ни прихода, ни расхода, его можно убрать из справочника. " & _
                          "Перед удалением такие товары сохраняются в таблицу «Архив_товаров_без_движения»."
    Prop note, "BackStyle", 0
    Prop note, "ForeColor", ColorText()
    Prop note, "FontName", FONT_NAME
    Prop note, "FontSize", 10
    AddButton frm, "кн_Архивировать_и_удалить", "Архивировать и удалить", 0.8, 6.2, 8.7, 0.9, "выход", "=RunAction()", _
              "Создание_Архив_товаров_без_движения+Удаление_Товары_без_движения|Готово: товары без движения перенесены в архив и удалены из справочника.|Перенести товары без движения в архив и удалить их из справочника?"

    AddHomeButton frm, 7.8
    FinishForm frm, "ф_Обслуживание_склада"
End Sub

' Форма с подчиненной формой, в которой данные можно исправлять прямо в таблице.
Private Sub BuildCorrectionForm()
    Dim frm As Form, note As Control
    Set frm = NewForm("Корректировка прихода", 13.6, 16)

    AddCombo frm, "p_КодПриходнойПравка", "Приходная накладная", 0.5, 2, SqlIncomeDocs(), 2, "0cm;5cm", "", 4, 5, 4.4

    Set note = NewCtl(frm, acLabel, 0.5, 2.8, 15, 0.9)
    Prop note, "Caption", "Выберите накладную и исправьте количество, товар или цену прямо в желтой таблице. " & _
                          "Изменения сохраняются сразу."
    Prop note, "BackStyle", 0
    Prop note, "ForeColor", ColorText()
    Prop note, "FontName", FONT_NAME
    Prop note, "FontSize", 10

    AddSubform frm, "Строки накладной (эту таблицу можно исправлять)", "пф_Строки_для_правки", 0.5, 3.9, 15, 7.2, _
               "КодПриходной", "p_КодПриходнойПравка"

    AddHomeButton frm, 12.2
    FinishForm frm, "ф_Корректировка_прихода"
End Sub


' ================================================================ главная кнопочная форма

Private Sub BuildMainForm()
    Dim frm As Form, cap As Control
    Dim titles As Variant, i As Long, x As Double

    Set frm = NewForm("Складской учет", 12.6, 24)

    titles = Array("Ввод данных", "Изменение данных", "Отчеты и запросы")
    For i = 0 To 2
        x = 0.6 + i * 7.8
        Set cap = NewCtl(frm, acLabel, x, 2, 7.2, 0.7)
        Prop cap, "Caption", titles(i)
        Prop cap, "BackStyle", 0
        Prop cap, "ForeColor", ColorTeal()
        Prop cap, "FontName", FONT_NAME
        Prop cap, "FontSize", 12
        Prop cap, "FontBold", True
    Next i

    ' первая колонка: формы добавления данных
    AddMenuButton frm, "кн_Категории_и_должности", "Категории и должности", 0.6, 2.8, "=GoForm()", "ф_Справочники"
    AddMenuButton frm, "кн_Сотрудники", "Сотрудники", 0.6, 3.9, "=GoForm()", "ф_Сотрудники"
    AddMenuButton frm, "кн_Поставщики", "Поставщики", 0.6, 5, "=GoForm()", "ф_Поставщики"
    AddMenuButton frm, "кн_Получатели", "Получатели", 0.6, 6.1, "=GoForm()", "ф_Получатели"
    AddMenuButton frm, "кн_Товары", "Товары", 0.6, 7.2, "=GoForm()", "ф_Товары"
    AddMenuButton frm, "кн_Приход_товара", "Приход товара", 0.6, 8.3, "=GoForm()", "ф_Приход_товара"
    AddMenuButton frm, "кн_Расход_товара", "Расход товара", 0.6, 9.4, "=GoForm()", "ф_Расход_товара"

    ' вторая колонка: изменение данных
    AddMenuButton frm, "кн_Корректировка", "Корректировка прихода", 8.4, 2.8, "=GoForm()", "ф_Корректировка_прихода"
    AddMenuButton frm, "кн_Цены", "Цены и индексация", 8.4, 3.9, "=GoForm()", "ф_Цены_товаров"
    AddMenuButton frm, "кн_Обслуживание", "Обслуживание склада", 8.4, 5, "=GoForm()", "ф_Обслуживание_склада"
    AddMenuButton frm, "кн_Таблица_поставщиков", "Таблица поставщиков", 8.4, 6.1, "=OpenFormKeep()", "ф_Таблица_поставщиков"

    ' третья колонка: отчеты и запросы с параметрами
    AddMenuButton frm, "кн_Отчет_остатки", "Отчет: остатки на складе", 16.2, 2.8, "=OpenRep()", "о_Остатки_на_складе"
    AddMenuButton frm, "кн_Отчет_поступления", "Отчет: поступления", 16.2, 3.9, "=OpenRep()", "о_Поступления_по_накладным"
    AddMenuButton frm, "кн_Отчет_отгрузки", "Отчет: отгрузки", 16.2, 5, "=OpenRep()", "о_Отгрузки_по_получателям"
    AddMenuButton frm, "кн_Отчет_прибыль", "Отчет: выручка и прибыль", 16.2, 6.1, "=OpenRep()", "о_Выручка_и_прибыль_по_товарам"
    AddMenuButton frm, "кн_Отчет_к_заказу", "Отчет: товары к заказу", 16.2, 7.2, "=OpenRep()", "о_Товары_к_заказу"
    AddMenuButton frm, "кн_Запрос_период", "Поступления за период...", 16.2, 8.3, "=OpenQ()", "Параметр_Поступления_за_период"
    AddMenuButton frm, "кн_Запрос_поиск", "Поиск товара по названию...", 16.2, 9.4, "=OpenQ()", "Параметр_Поиск_товара_по_названию"

    AddButton frm, "кн_Выход", "Выход", 19.4, 11.2, 4, 0.9, "выход", "=QuitApp()", "", "Закрыть программу"
    FinishForm frm, "ф_Главная"
End Sub

Private Sub AddMenuButton(frm As Form, ByVal btnName As String, ByVal caption As String, _
                          ByVal x As Double, ByVal y As Double, ByVal onClick As String, ByVal target As String)
    AddButton frm, btnName, caption, x, y, 7.2, 0.95, "основная", onClick, target
End Sub

Private Sub BuildEntryForms()
    On Error Resume Next
    BuildDirectoriesForm
    CheckStep "форма ф_Справочники"
    BuildEmployeesForm
    CheckStep "форма ф_Сотрудники"
    BuildSuppliersForm
    CheckStep "форма ф_Поставщики"
    BuildReceiversForm
    CheckStep "форма ф_Получатели"
    BuildProductsForm
    CheckStep "форма ф_Товары"
    BuildIncomeForm
    CheckStep "форма ф_Приход_товара"
    BuildExpenseForm
    CheckStep "форма ф_Расход_товара"
End Sub

Private Sub BuildViewForms()
    On Error Resume Next
    BuildPricesForm
    CheckStep "форма ф_Цены_товаров"
    BuildServiceForm
    CheckStep "форма ф_Обслуживание_склада"
    BuildCorrectionForm
    CheckStep "форма ф_Корректировка_прихода"
    BuildMainForm
    CheckStep "форма ф_Главная"
End Sub


' ================================================================ отчеты

' Убирает подпись, которую Access автоматически добавляет к полю в отчете.
Private Sub KillLabel(rpt As Report, ctl As Control)
    Dim lblName As String
    If ctl Is Nothing Then Exit Sub
    On Error Resume Next
    lblName = ctl.Controls(0).Name
    If Len(lblName) > 0 Then DeleteReportControl rpt.Name, lblName
    Err.Clear
End Sub

Private Function RCtl(rpt As Report, ByVal kind As Long, ByVal section As Long, ByVal x As Double, _
                      ByVal y As Double, ByVal w As Double, ByVal h As Double, _
                      Optional ByVal src As String = "") As Control
    Dim made As Control
    On Error Resume Next
    Set made = CreateReportControl(rpt.Name, kind, section, "", src, Cm(x), Cm(y), Cm(w), Cm(h))
    If made Is Nothing Then
        Trouble "не создан элемент отчета " & rpt.Name & " (раздел " & section & ")"
    Else
        If kind = acTextBox Then KillLabel rpt, made
    End If
    Set RCtl = made
End Function

' Задает свойство раздела отчета; если раздела нет, пишет в журнал и идет дальше.
Private Sub SecProp(rpt As Report, ByVal index As Long, ByVal propName As String, ByVal value As Variant)
    Dim sec As Object
    On Error Resume Next
    Set sec = rpt.Section(index)
    If sec Is Nothing Then
        Say "  предупреждение: у отчета " & rpt.Name & " нет раздела " & index
        Exit Sub
    End If
    Prop sec, propName, value
End Sub

Private Sub StyleReportCtl(ctl As Control, ByVal size As Double, ByVal bold As Boolean, ByVal align As String)
    Prop ctl, "FontName", FONT_NAME
    Prop ctl, "FontSize", size
    Prop ctl, "FontBold", bold
    Prop ctl, "ForeColor", ColorText()
    Prop ctl, "BorderStyle", 0
    Select Case align
        Case "r": Prop ctl, "TextAlign", 3
        Case "c": Prop ctl, "TextAlign", 2
        Case Else: Prop ctl, "TextAlign", 1
    End Select
End Sub

Private Function SumExpr(ByVal code As String, ByVal fieldName As String) As String
    If Left$(code, 1) = "=" Then
        SumExpr = code
    Else
        SumExpr = "=Sum([" & fieldName & "])"
    End If
End Function

' Строит отчет по описанию колонок. Колонка описывается строкой:
' поле|заголовок|ширина в см|выравнивание (l, c, r)|формат|итог (s - сумма, либо свое выражение)
Private Sub MakeReport(ByVal reportName As String, ByVal title As String, ByVal source As String, _
                       ByVal cols As Variant, ByVal groupField As String, ByVal groupExpr As String, _
                       ByVal groupTotalText As String, ByVal grandText As String, ByVal secondSort As String)
    Dim rpt As Report, c As Control
    Dim i As Long, x As Double, firstSumX As Double, parts() As String, hasSum As Boolean
    Dim fieldText As String

    DeleteIfExists acReport, reportName
    Set rpt = CreateReport
    If rpt Is Nothing Then
        Trouble "отчет " & reportName & " не создан"
        Exit Sub
    End If
    Prop rpt, "RecordSource", source
    Prop rpt, "Caption", title

    On Error Resume Next
    DoCmd.RunCommand acCmdReportHdrFtr
    If Err.Number <> 0 Then
        Trouble "отчет " & reportName & ": не включены заголовок и примечание отчета (" & Err.Description & ")"
        Err.Clear
    End If
    On Error GoTo 0

    If groupField <> "" Then CreateGroupLevel rpt.Name, groupField, True, True
    If secondSort <> "" Then CreateGroupLevel rpt.Name, secondSort, False, False

    ' верх страницы: название, дата и заголовки колонок
    SecProp rpt, 3, "Height", Cm(1.8)
    Set c = RCtl(rpt, acLabel, 3, 0, 0.1, 12, 0.8)
    Prop c, "Caption", title
    Prop c, "BackStyle", 0
    Prop c, "FontName", FONT_NAME
    Prop c, "FontSize", 15
    Prop c, "FontBold", True
    Prop c, "ForeColor", ColorNavy()
    Set c = RCtl(rpt, acTextBox, 3, 12, 0.2, 6, 0.6)
    Prop c, "ControlSource", "=""Сформировано: "" & Format(Date(), ""dd.mm.yyyy"")"
    StyleReportCtl c, 9, False, "r"

    x = 0
    firstSumX = -1
    For i = 0 To UBound(cols)
        parts = Split(cols(i), "|")
        Set c = RCtl(rpt, acLabel, 3, x, 1.1, Val(parts(2)), 0.65)
        Prop c, "Caption", parts(1)
        Prop c, "BackStyle", 1
        Prop c, "BackColor", ColorNavy()
        Prop c, "ForeColor", RGB(255, 255, 255)
        Prop c, "FontName", FONT_NAME
        Prop c, "FontSize", 9
        Prop c, "FontBold", True
        Prop c, "TextAlign", IIf(parts(3) = "r", 3, IIf(parts(3) = "c", 2, 1))
        If UBound(parts) >= 5 Then
            If parts(5) <> "" And firstSumX < 0 Then firstSumX = x
        End If
        x = x + Val(parts(2))
    Next i
    If firstSumX < 0 Then firstSumX = x

    ' строки отчета
    SecProp rpt, 0, "Height", Cm(0.6)
    x = 0
    For i = 0 To UBound(cols)
        parts = Split(cols(i), "|")
        fieldText = parts(0)
        If Left$(fieldText, 1) = "=" Then
            Set c = RCtl(rpt, acTextBox, 0, x, 0.02, Val(parts(2)), 0.55)
            Prop c, "ControlSource", fieldText
        Else
            Set c = RCtl(rpt, acTextBox, 0, x, 0.02, Val(parts(2)), 0.55, fieldText)
        End If
        StyleReportCtl c, 9.5, False, CStr(parts(3))
        If UBound(parts) >= 4 Then
            If parts(4) <> "" Then Prop c, "Format", parts(4)
        End If
        x = x + Val(parts(2))
    Next i

    ' заголовок и итог группы
    If groupField <> "" Then
        SecProp rpt, 5, "Height", Cm(0.8)
        Set c = RCtl(rpt, acTextBox, 5, 0, 0.1, x, 0.6)
        Prop c, "ControlSource", groupExpr
        StyleReportCtl c, 10.5, True, "l"
        Prop c, "BackColor", RGB(214, 228, 244)
        Prop c, "BackStyle", 1

        SecProp rpt, 6, "Height", Cm(0.9)
        AddTotalsRow rpt, 6, cols, groupTotalText, firstSumX
    End If

    ' итог всего отчета
    SecProp rpt, 2, "Height", Cm(1.1)
    AddTotalsRow rpt, 2, cols, grandText, firstSumX

    ' низ страницы
    SecProp rpt, 4, "Height", Cm(0.7)
    Set c = RCtl(rpt, acLabel, 4, 0, 0.1, 10, 0.5)
    Prop c, "Caption", "Складской учет"
    Prop c, "BackStyle", 0
    Prop c, "FontName", FONT_NAME
    Prop c, "FontSize", 8
    Prop c, "ForeColor", RGB(110, 120, 135)
    Set c = RCtl(rpt, acTextBox, 4, 12, 0.1, 6, 0.5)
    Prop c, "ControlSource", "=""Страница "" & [Page] & "" из "" & [Pages]"
    StyleReportCtl c, 8, False, "r"

    FinishReport rpt, reportName
End Sub

' Строка итогов: подпись слева и суммы под нужными колонками.
Private Sub AddTotalsRow(rpt As Report, ByVal section As Long, ByVal cols As Variant, _
                         ByVal labelText As String, ByVal firstSumX As Double)
    Dim c As Control, i As Long, x As Double, parts() As String

    If firstSumX > 0.3 Then
        If Left$(labelText, 1) = "=" Then
            Set c = RCtl(rpt, acTextBox, section, 0, 0.12, firstSumX - 0.1, 0.6)
            Prop c, "ControlSource", labelText
        Else
            Set c = RCtl(rpt, acLabel, section, 0, 0.12, firstSumX - 0.1, 0.6)
            Prop c, "Caption", labelText
        End If
        StyleReportCtl c, 10, True, "r"
        Prop c, "BackStyle", 0
    End If
    x = 0
    For i = 0 To UBound(cols)
        parts = Split(cols(i), "|")
        If UBound(parts) >= 5 Then
            If parts(5) <> "" Then
                Set c = RCtl(rpt, acTextBox, section, x, 0.12, Val(parts(2)), 0.6)
                Prop c, "ControlSource", SumExpr(CStr(parts(5)), CStr(parts(0)))
                StyleReportCtl c, 10, True, CStr(parts(3))
                If parts(4) <> "" Then Prop c, "Format", parts(4)
                Prop c, "BackColor", RGB(236, 242, 249)
                Prop c, "BackStyle", 1
            End If
        End If
        x = x + Val(parts(2))
    Next i
End Sub

Private Sub FinishReport(rpt As Report, ByVal finalName As String)
    Dim tmp As String
    tmp = rpt.Name
    On Error Resume Next
    DoCmd.Close acReport, tmp, acSaveYes
    DoCmd.Rename finalName, acReport, tmp
    If Err.Number <> 0 Then
        Trouble "отчет " & finalName & " не сохранен: " & Err.Description
        Err.Clear
    Else
        Say "отчет " & finalName
    End If
End Sub

Private Sub BuildReports()
    On Error Resume Next
    MakeReport "о_Остатки_на_складе", "Остатки товаров на складе", "Выборка_Остатки_на_складе", _
        Array("Артикул|Артикул|2.2|l||", "НаименованиеТовара|Наименование товара|6.4|l||", _
              "ЕдиницаИзмерения|Ед.|1.3|c||", "Поступило|Приход|1.8|r|#,##0|", "Выдано|Расход|1.7|r|#,##0|", _
              "Остаток|Остаток|1.8|r|#,##0|", "СтоимостьОстатка|Стоимость, руб.|2.8|r|#,##0.00|s"), _
        "НазваниеКатегории", "=""Категория: "" & [НазваниеКатегории]", "Итого по категории:", _
        "Общая стоимость остатков:", "НаименованиеТовара"
    CheckStep "отчет"

    MakeReport "о_Поступления_по_накладным", "Поступления товаров по накладным", "Выборка_Приход_подробно", _
        Array("Артикул|Артикул|2.4|l||", "НаименованиеТовара|Наименование товара|7|l||", _
              "ЕдиницаИзмерения|Ед.|1.4|c||", "Количество|Кол-во|2|r|#,##0|", _
              "ЦенаЗакупки|Цена, руб.|2.4|r|#,##0.00|", "Сумма|Сумма, руб.|2.8|r|#,##0.00|s"), _
        "НомерНакладной", "=""Накладная № "" & [НомерНакладной] & "" от "" & Format([ДатаПоступления], ""dd.mm.yyyy"") & " & _
        """, поставщик: "" & [НазваниеПоставщика] & "", принял: "" & [Принял]", "Итого по накладной:", _
        "Всего поступило на сумму:", ""
    CheckStep "отчет"

    MakeReport "о_Отгрузки_по_получателям", "Отгрузки товаров по получателям", "Выборка_Расход_подробно", _
        Array("НомерНакладной|Накладная|2.6|l||", "ДатаОтпуска|Дата|2.3|c|dd.mm.yyyy|", _
              "НаименованиеТовара|Наименование товара|6.4|l||", "Количество|Кол-во|1.8|r|#,##0|", _
              "ЦенаОтпуска|Цена, руб.|2.3|r|#,##0.00|", "Сумма|Сумма, руб.|2.6|r|#,##0.00|s"), _
        "НазваниеПолучателя", "=""Получатель: "" & [НазваниеПолучателя]", "Итого по получателю:", _
        "Всего отгружено на сумму:", "НомерНакладной"
    CheckStep "отчет"

    MakeReport "о_Выручка_и_прибыль_по_товарам", "Выручка и прибыль по товарам", "Итог_Прибыль_по_товарам", _
        Array("Артикул|Артикул|2.1|l||", "НаименованиеТовара|Наименование товара|5.4|l||", _
              "Продано|Продано|1.6|r|#,##0|s", "Выручка|Выручка, руб.|2.5|r|#,##0.00|s", _
              "Себестоимость|Себестоимость, руб.|2.7|r|#,##0.00|s", "Прибыль|Прибыль, руб.|2.3|r|#,##0.00|s", _
              "=IIf([Себестоимость]=0,0,[Прибыль]/[Себестоимость])|Рентабельность|1.4|r|0.0%|" & _
              "=IIf(Sum([Себестоимость])=0,0,Sum([Прибыль])/Sum([Себестоимость]))"), _
        "", "", "", "ИТОГО по всем товарам:", ""

    MakeReport "о_Товары_к_заказу", "Товары, которые нужно заказать", "Выборка_Товары_ниже_минимума", _
        Array("Артикул|Артикул|2.2|l||", "НаименованиеТовара|Наименование товара|6.2|l||", _
              "НазваниеКатегории|Категория|3.6|l||", "ЕдиницаИзмерения|Ед.|1.2|c||", _
              "МинимальныйОстаток|Минимум|1.6|r|#,##0|", "Остаток|Остаток|1.6|r|#,##0|", _
              "Дозаказать|Заказать|1.6|r|#,##0|s"), _
        "", "", "", "=""Позиций к заказу: "" & Count(*) & ""   Всего единиц:""", ""
    CheckStep "отчет"
End Sub


' ================================================================ параметры базы

Private Sub SetDbProperty(ByVal propName As String, ByVal propType As Long, ByVal propValue As Variant)
    Dim db As DAO.Database, p As DAO.Property
    Set db = CurrentDb
    On Error Resume Next
    db.Properties(propName).Value = propValue
    If Err.Number <> 0 Then
        Err.Clear
        Set p = db.CreateProperty(propName, propType, propValue)
        db.Properties.Append p
        If Err.Number <> 0 Then
            Trouble "параметр базы " & propName & ": " & Err.Description
            Err.Clear
        End If
    End If
End Sub

Private Sub SetStartup()
    SetDbProperty "AppTitle", dbText, "Складской учет"
    SetDbProperty "StartUpForm", dbText, "ф_Главная"
    SetDbProperty "StartUpShowDBWindow", dbBoolean, False
End Sub


' ================================================================ главная процедура

Public Function BuildAll(ByVal sqlDir As String, ByVal resDir As String, ByVal logPath As String) As String
    mSqlDir = AddSlash(sqlDir)
    mResDir = AddSlash(resDir)
    mLogPath = logPath
    mTroubles = 0
    Say "Начало построения базы " & Format$(Now, "dd.mm.yyyy hh:nn")

    DoCmd.SetWarnings False
    On Error Resume Next

    CreateQueries
    CheckStep "запросы"
    BuildSubforms
    CheckStep "подчиненная форма для правки"
    BuildEntryForms
    CheckStep "формы ввода данных"
    BuildViewForms
    CheckStep "формы изменения данных и главная форма"
    BuildReports
    CheckStep "отчеты"
    SetStartup
    CheckStep "параметры запуска"

    DoCmd.SetWarnings True
    Say "Построение закончено. Ошибок: " & mTroubles
    If mTroubles = 0 Then
        BuildAll = "OK"
    Else
        BuildAll = "Ошибок: " & mTroubles
    End If
End Function
