Attribute VB_Name = "modHandlers"
Option Compare Database
Option Explicit

' Обработчики кнопок и полей для всех форм базы "Складской учет".
'
' Идея такая: на форме каждое поле ввода называется так же, как параметр запроса
' (например p_НазваниеКатегории). В свойстве Тег кнопки записано, какой запрос выполнить.
' Поэтому одна и та же процедура RunAction работает для всех форм: она сама находит
' параметры запроса, берет значения из одноименных полей, проверяет их и выполняет запрос.
'
' Формат тега кнопки действия:  Запрос[+Запрос2]|Текст после успеха|Вопрос перед выполнением|Проверка

#If VBA7 Then
    Private Declare PtrSafe Function LoadKeyboardLayout Lib "user32" Alias "LoadKeyboardLayoutA" _
        (ByVal pwszKLID As String, ByVal Flags As Long) As LongPtr
    Private Declare PtrSafe Function ActivateKeyboardLayout Lib "user32" _
        (ByVal hkl As LongPtr, ByVal Flags As Long) As LongPtr
#Else
    Private Declare Function LoadKeyboardLayout Lib "user32" Alias "LoadKeyboardLayoutA" _
        (ByVal pwszKLID As String, ByVal Flags As Long) As Long
    Private Declare Function ActivateKeyboardLayout Lib "user32" _
        (ByVal hkl As Long, ByVal Flags As Long) As Long
#End If

Private Const MSG_TITLE As String = "Складской учет"


' ---------------------------------------------------------------- язык ввода

' Проверочная процедура: скрипт сборки вызывает ее, чтобы убедиться, что код загрузился без искажений.
Public Function Ping() As String
    Ping = "OK"
End Function

' Включает русскую раскладку, когда пользователь попадает в поле ввода.
Public Function RussianKeyboard() As Boolean
    On Error Resume Next
#If VBA7 Then
    Dim layout As LongPtr
#Else
    Dim layout As Long
#End If
    layout = LoadKeyboardLayout("00000419", 1)
    If layout <> 0 Then ActivateKeyboardLayout layout, 0
    RussianKeyboard = True
End Function

' Проверяет, есть ли в строке латинские буквы.
Private Function HasLatin(ByVal text As String) As Boolean
    Dim i As Long, code As Long
    For i = 1 To Len(text)
        code = AscW(Mid$(text, i, 1))
        If (code >= 65 And code <= 90) Or (code >= 97 And code <= 122) Then
            HasLatin = True
            Exit Function
        End If
    Next i
End Function


' ---------------------------------------------------------------- подготовка формы

' Вызывается при открытии формы: ставит в поля значения по умолчанию (например сегодняшнюю дату).
Public Function InitForm(ByVal frm As Object) As Boolean
    ApplyDefaults frm
    InitForm = True
End Function

Private Sub ApplyDefaults(ByVal frm As Object)
    Dim ctl As Control
    On Error Resume Next
    For Each ctl In frm.Controls
        If InStr(1, ctl.Tag, "сегодня", vbTextCompare) > 0 Then ctl.Value = Date
    Next ctl
End Sub

' После выбора товара подставляет в форму его цену из справочника.
' В списке товаров колонки такие: 0 - код, 1 - название, 2 - закупочная цена, 3 - отпускная цена.
Public Function FillPrice() As Boolean
    Dim frm As Form, combo As Control
    On Error Resume Next
    Set frm = Screen.ActiveForm
    Set combo = Screen.ActiveControl
    If IsNull(combo.Value) Then Exit Function
    frm.Controls("p_ЦенаЗакупки").Value = combo.Column(2)
    frm.Controls("p_ЦенаОтпуска").Value = combo.Column(3)
    FillPrice = True
End Function

' Обновляет все списки (подчиненные формы и выпадающие списки) на форме.
Public Sub RefreshLists(ByVal frm As Object)
    Dim ctl As Control
    On Error Resume Next
    For Each ctl In frm.Controls
        Select Case ctl.ControlType
            Case acSubform
                ' таблицу, которую пользователь правит, не трогаем: она и так актуальна
                If Not ctl.Form.AllowEdits Then ctl.Form.Requery
            Case acComboBox
                ctl.Requery
        End Select
    Next ctl
End Sub


' ---------------------------------------------------------------- навигация

' Кнопка перехода на другую форму. В теге кнопки записано имя формы.
Public Function GoForm() As Boolean
    Dim target As String, current As String
    On Error GoTo Problem
    target = Screen.ActiveControl.Tag
    current = Screen.ActiveForm.Name
    DoCmd.OpenForm target
    DoCmd.Close acForm, current
    GoForm = True
    Exit Function
Problem:
    MsgBox "Не удалось открыть форму " & target & "." & vbCrLf & Err.Description, vbExclamation, MSG_TITLE
End Function

' Открывает форму, не закрывая текущую (так открываются формы-таблицы: их просто закрывают крестиком).
Public Function OpenFormKeep() As Boolean
    Dim target As String
    On Error GoTo Problem
    target = Screen.ActiveControl.Tag
    DoCmd.OpenForm target
    OpenFormKeep = True
    Exit Function
Problem:
    MsgBox "Не удалось открыть форму " & target & "." & vbCrLf & Err.Description, vbExclamation, MSG_TITLE
End Function

' Кнопка открытия отчета (в теге имя отчета).
Public Function OpenRep() As Boolean
    Dim target As String
    On Error GoTo Problem
    target = Screen.ActiveControl.Tag
    DoCmd.OpenReport target, acViewPreview
    OpenRep = True
    Exit Function
Problem:
    MsgBox "Не удалось открыть отчет " & target & "." & vbCrLf & Err.Description, vbExclamation, MSG_TITLE
End Function

' Кнопка открытия запроса с параметрами: Access сам спросит значения у пользователя.
Public Function OpenQ() As Boolean
    Dim target As String
    On Error GoTo Problem
    target = Screen.ActiveControl.Tag
    DoCmd.OpenQuery target, acViewNormal, acReadOnly
    OpenQ = True
    Exit Function
Problem:
    MsgBox "Не удалось открыть запрос " & target & "." & vbCrLf & Err.Description, vbExclamation, MSG_TITLE
End Function

' Выбор записи в форме на основе таблицы: в теге списка записано имя ключевого поля.
Public Function GoToRecord() As Boolean
    Dim frm As Form, cbo As Control, rs As DAO.Recordset
    On Error GoTo Problem
    Set frm = Screen.ActiveForm
    Set cbo = Screen.ActiveControl
    If IsNull(cbo.Value) Then Exit Function
    Set rs = frm.RecordsetClone
    rs.FindFirst cbo.Tag & " = " & cbo.Value
    If Not rs.NoMatch Then frm.Bookmark = rs.Bookmark
    GoToRecord = True
    Exit Function
Problem:
    MsgBox "Не удалось перейти к записи." & vbCrLf & Err.Description, vbExclamation, MSG_TITLE
End Function

' После правки данных в редактируемой таблице обновляем остальные списки на форме.
Public Function RefreshAfterEdit() As Boolean
    On Error Resume Next
    RefreshLists Screen.ActiveForm
    RefreshAfterEdit = True
End Function

' Кнопка "Выход".
Public Function QuitApp() As Boolean
    If MsgBox("Закрыть программу?", vbQuestion + vbYesNo, MSG_TITLE) = vbYes Then
        DoCmd.Quit acQuitSaveNone
    End If
    QuitApp = True
End Function


' ---------------------------------------------------------------- выполнение запросов

Private Function PartOf(parts() As String, ByVal index As Long) As String
    If index <= UBound(parts) Then PartOf = parts(index)
End Function

' Главная процедура: добавление, изменение и удаление данных по нажатию кнопки.
Public Function RunAction() As Boolean
    Dim frm As Form
    Dim parts() As String, queryNames() As String
    Dim okText As String, askText As String, hook As String
    Dim db As DAO.Database, qd As DAO.QueryDef, prm As DAO.Parameter
    Dim value As Variant
    Dim i As Long
    Dim used As New Collection

    On Error GoTo Problem
    Set frm = Screen.ActiveForm
    parts = Split(Screen.ActiveControl.Tag, "|")
    queryNames = Split(parts(0), "+")
    okText = PartOf(parts, 1)
    askText = PartOf(parts, 2)
    hook = PartOf(parts, 3)
    If okText = "" Then okText = "Готово."

    If hook <> "" Then
        If Not CheckHook(hook, frm) Then Exit Function
    End If

    Set db = CurrentDb

    ' сначала проверяем все поля, чтобы не выполнять запрос наполовину
    For i = 0 To UBound(queryNames)
        Set qd = db.QueryDefs(queryNames(i))
        For Each prm In qd.Parameters
            If Not ReadParam(frm, prm, value) Then Exit Function
        Next prm
    Next i

    If askText <> "" Then
        If MsgBox(askText, vbQuestion + vbYesNo + vbDefaultButton2, MSG_TITLE) = vbNo Then Exit Function
    End If

    For i = 0 To UBound(queryNames)
        Set qd = db.QueryDefs(queryNames(i))
        For Each prm In qd.Parameters
            ReadParam frm, prm, value
            qd.Parameters(prm.Name).Value = value
            used.Add prm.Name
        Next prm
        If qd.Type = dbQMakeTable Then DropTargetTable db, qd.SQL
        qd.Execute dbFailOnError
        If qd.Type = dbQUpdate Or qd.Type = dbQDelete Then
            okText = okText & vbCrLf & "Обработано записей: " & qd.RecordsAffected
        End If
    Next i

    ClearInputs frm, used
    RefreshLists frm
    MsgBox okText, vbInformation, MSG_TITLE
    RunAction = True
    Exit Function

Problem:
    Select Case Err.Number
        Case 3022
            MsgBox "Такая запись уже есть. Номер накладной, артикул и название должны быть уникальными," & _
                   vbCrLf & "а один и тот же товар нельзя добавить в накладную дважды.", vbExclamation, MSG_TITLE
        Case 3200, 3201
            MsgBox "Операцию выполнить нельзя: запись связана с другими данными.", vbExclamation, MSG_TITLE
        Case Else
            MsgBox "Операция не выполнена." & vbCrLf & Err.Description, vbExclamation, MSG_TITLE
    End Select
End Function

' Читает значение поля формы для параметра запроса и приводит его к нужному типу.
Private Function ReadParam(frm As Form, prm As DAO.Parameter, ByRef result As Variant) As Boolean
    Dim ctl As Control
    Dim caption As String
    Dim raw As Variant
    Dim isOptional As Boolean

    On Error Resume Next
    Set ctl = frm.Controls(prm.Name)
    If Err.Number <> 0 Then
        MsgBox "На форме нет поля " & prm.Name & ".", vbCritical, MSG_TITLE
        Exit Function
    End If
    caption = prm.Name
    caption = ctl.Controls(0).Caption
    On Error GoTo 0

    caption = Replace(caption, ":", "")
    isOptional = (InStr(1, ctl.Tag, "необязательно", vbTextCompare) > 0)
    raw = ctl.Value

    If IsNull(raw) Then
        If isOptional Then
            result = Null
            ReadParam = True
        Else
            Complain ctl, "Заполните поле «" & caption & "»."
        End If
        Exit Function
    End If
    If Trim$(CStr(raw)) = "" Then
        If isOptional Then
            result = Null
            ReadParam = True
        Else
            Complain ctl, "Заполните поле «" & caption & "»."
        End If
        Exit Function
    End If

    Select Case prm.Type
        Case dbText
            If HasLatin(CStr(raw)) Then
                Complain ctl, "В поле «" & caption & "» используйте русские буквы."
                Exit Function
            End If
            result = Trim$(CStr(raw))
        Case dbLong, dbInteger
            If Not IsNumeric(raw) Then
                Complain ctl, "В поле «" & caption & "» нужно ввести число."
                Exit Function
            End If
            If CDbl(raw) <> Int(CDbl(raw)) Then
                Complain ctl, "В поле «" & caption & "» нужно целое число."
                Exit Function
            End If
            result = CLng(raw)
        Case dbCurrency
            If Not IsNumeric(raw) Then
                Complain ctl, "В поле «" & caption & "» нужно ввести сумму числом."
                Exit Function
            End If
            result = CCur(raw)
        Case dbDouble
            If Not IsNumeric(raw) Then
                Complain ctl, "В поле «" & caption & "» нужно ввести число."
                Exit Function
            End If
            result = CDbl(raw)
        Case dbDate
            If Not IsDate(raw) Then
                Complain ctl, "В поле «" & caption & "» нужна дата, например 15.11.2026."
                Exit Function
            End If
            result = CDate(raw)
        Case Else
            result = raw
    End Select
    ReadParam = True
End Function

Private Sub Complain(ctl As Control, ByVal message As String)
    MsgBox message, vbExclamation, MSG_TITLE
    On Error Resume Next
    ctl.SetFocus
End Sub

' Дополнительные проверки перед выполнением запроса (имя проверки записано в теге кнопки).
Private Function CheckHook(ByVal hook As String, frm As Form) As Boolean
    Dim product As Variant, qty As Variant, have As Variant

    CheckHook = True
    On Error Resume Next
    Select Case hook
        Case "остаток"
            product = frm.Controls("p_КодТовараРасход").Value
            qty = frm.Controls("p_КоличествоРасход").Value
            If IsNull(product) Or IsNull(qty) Then Exit Function
            If Not IsNumeric(qty) Then Exit Function
            have = DLookup("Остаток", "Выборка_Остатки_на_складе", "КодТовара=" & CLng(product))
            If IsNull(have) Then have = 0
            If CDbl(qty) > CDbl(have) Then
                MsgBox "Нельзя отпустить больше, чем есть на складе." & vbCrLf & _
                       "Остаток этого товара: " & have & ", а вы хотите отпустить: " & qty & ".", _
                       vbExclamation, MSG_TITLE
                frm.Controls("p_КоличествоРасход").SetFocus
                CheckHook = False
            End If
    End Select
End Function

' После успешного запроса очищаем поля, которые в нем участвовали.
Private Sub ClearInputs(frm As Form, used As Collection)
    Dim ctlName As Variant
    Dim isFirst As Boolean
    isFirst = True
    On Error Resume Next
    For Each ctlName In used
        frm.Controls(CStr(ctlName)).Value = Null
    Next ctlName
    ApplyDefaults frm
    For Each ctlName In used
        If isFirst Then
            frm.Controls(CStr(ctlName)).SetFocus
            isFirst = False
        End If
    Next ctlName
End Sub

' Для запроса на создание таблицы: если таблица с таким именем уже есть, удаляем ее.
Private Sub DropTargetTable(db As DAO.Database, ByVal sql As String)
    Dim pos As Long, tail As String, target As String
    ' Access хранит текст запроса с переносами строк, поэтому сначала превращаем их в пробелы
    sql = Replace(Replace(sql, vbCr, " "), vbLf, " ")
    pos = InStr(1, sql, " INTO ", vbTextCompare)
    If pos = 0 Then Exit Sub
    tail = Trim$(Mid$(sql, pos + 6))
    target = tail
    pos = InStr(tail, " ")
    If pos > 0 Then target = Left$(tail, pos - 1)
    target = Replace(Replace(Replace(target, "[", ""), "]", ""), ";", "")
    On Error Resume Next
    db.TableDefs.Delete target
End Sub
