' Сборка базы данных "Складской учет".
'
' Что делает скрипт:
'   1. копирует заготовку (в ней уже есть таблицы, связи и данные) в файл Склад.accdb;
'   2. открывает его в Microsoft Access;
'   3. загружает два модуля с программным кодом (папка vba);
'   4. запускает построение запросов, форм и отчетов (процедура BuildAll);
'   5. сохраняет результат и открывает готовую базу.
'
' Для работы нужен установленный Microsoft Access (2010 или новее).

Option Explicit

Const acModule = 5
Const MSG_TITLE = "Сборка базы данных Складской учет"

Dim fso, shell, folder
Dim templatePath, targetPath, logPath, sqlDir, resDir, vbaDir
Dim app, answer, result

Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

folder = fso.GetParentFolderName(WScript.ScriptFullName)
templatePath = folder & "\заготовка\Склад_заготовка.accdb"
targetPath = folder & "\Склад.accdb"
logPath = folder & "\построение.log"
sqlDir = folder & "\sql\"
resDir = folder & "\ресурсы\"
vbaDir = folder & "\vba\"

Function ReadUtf8(path)
    Dim st
    Set st = CreateObject("ADODB.Stream")
    st.Type = 2
    st.Charset = "utf-8"
    st.Open
    st.LoadFromFile path
    ReadUtf8 = st.ReadText
    st.Close
End Function

Sub WriteText(path, text, charset)
    Dim st
    Set st = CreateObject("ADODB.Stream")
    st.Type = 2
    st.Charset = charset
    st.Open
    st.WriteText text
    st.SaveToFile path, 2
    st.Close
End Sub

' Загружает модуль из файла .bas. Сначала пробуем встроенную загрузку Access,
' если не вышло - вставляем код через редактор VBA.
Function ImportModule(moduleName)
    Dim source, tempFile, code, comp, lines, i, clean

    ImportModule = False
    source = ReadUtf8(vbaDir & moduleName & ".bas")
    tempFile = fso.GetSpecialFolder(2) & "\" & moduleName & ".bas"

    On Error Resume Next
    WriteText tempFile, source, "unicode"
    Err.Clear
    app.LoadFromText acModule, moduleName, tempFile
    If Err.Number = 0 Then
        ImportModule = True
        fso.DeleteFile tempFile
        Exit Function
    End If
    Err.Clear

    ' запасной способ: вставка текста через редактор VBA (нужно разрешить доступ к объектной модели VBA)
    lines = Split(source, vbLf)
    clean = ""
    For i = 0 To UBound(lines)
        If Left(lines(i), 9) <> "Attribute" Then clean = clean & Replace(lines(i), vbCr, "") & vbCrLf
    Next
    Set comp = app.VBE.ActiveVBProject.VBComponents.Add(1)
    comp.Name = moduleName
    comp.CodeModule.DeleteLines 1, comp.CodeModule.CountOfLines
    comp.CodeModule.AddFromString clean
    If Err.Number = 0 Then ImportModule = True
    Err.Clear
    On Error GoTo 0
    If fso.FileExists(tempFile) Then fso.DeleteFile tempFile
End Function

' Добавляет папку с базой в список надежных расположений Access, чтобы не появлялось
' предупреждение о заблокированном содержимом (иначе кнопки не будут работать).
Sub TrustThisFolder(path)
    Dim versions, v, key
    versions = Array("16.0", "15.0", "14.0")
    On Error Resume Next
    For Each v In versions
        key = "HKCU\Software\Microsoft\Office\" & v & "\Access\Security\Trusted Locations\LocationSklad\"
        shell.RegWrite key & "Path", path & "\", "REG_SZ"
        shell.RegWrite key & "AllowSubfolders", 1, "REG_DWORD"
        shell.RegWrite key & "Description", "Складской учет", "REG_SZ"
    Next
    On Error GoTo 0
End Sub

Function ErrorLines()
    Dim ts, line, text, count
    text = ""
    count = 0
    If Not fso.FileExists(logPath) Then Exit Function
    Set ts = fso.OpenTextFile(logPath, 1)
    Do While Not ts.AtEndOfStream
        line = ts.ReadLine
        If InStr(line, "ОШИБКА") > 0 And count < 12 Then
            text = text & line & vbCrLf
            count = count + 1
        End If
    Loop
    ts.Close
    ErrorLines = text
End Function


' ---------------------------------------------------------------- начало работы

If Not fso.FileExists(templatePath) Then
    MsgBox "Не найдена заготовка базы:" & vbCrLf & templatePath & vbCrLf & vbCrLf & _
           "Распакуйте архив целиком и запустите скрипт из его папки.", vbCritical, MSG_TITLE
    WScript.Quit 1
End If

If fso.FileExists(targetPath) Then
    answer = MsgBox("Файл Склад.accdb уже есть. Собрать заново и заменить его?", vbQuestion + vbYesNo, MSG_TITLE)
    If answer <> vbYes Then WScript.Quit 0
    On Error Resume Next
    fso.DeleteFile targetPath, True
    If Err.Number <> 0 Then
        MsgBox "Не удалось заменить Склад.accdb. Закройте его в Access и повторите запуск.", vbCritical, MSG_TITLE
        WScript.Quit 1
    End If
    On Error GoTo 0
End If

answer = MsgBox("Добавить эту папку в надежные расположения Access?" & vbCrLf & _
                "Тогда база будет открываться без предупреждения о безопасности, и кнопки сразу заработают.", _
                vbQuestion + vbYesNo, MSG_TITLE)
If answer = vbYes Then TrustThisFolder folder

fso.CopyFile templatePath, targetPath, True
fso.GetFile(targetPath).Attributes = 0

On Error Resume Next
Set app = CreateObject("Access.Application")
If Err.Number <> 0 Then
    MsgBox "Не удалось запустить Microsoft Access. Проверьте, что он установлен.", vbCritical, MSG_TITLE
    WScript.Quit 1
End If
On Error GoTo 0

If fso.FileExists(logPath) Then fso.DeleteFile logPath, True

app.AutomationSecurity = 1
app.Visible = True
app.OpenCurrentDatabase targetPath

If Not ImportModule("modHandlers") Then
    MsgBox "Не удалось загрузить модуль modHandlers." & vbCrLf & _
           "Откройте Access: Файл - Параметры - Центр управления безопасностью - Параметры макросов -" & vbCrLf & _
           "включите 'Доверять доступ к объектной модели проектов VBA' и запустите скрипт снова.", vbCritical, MSG_TITLE
    app.Quit
    WScript.Quit 1
End If
If Not ImportModule("modBuild") Then
    MsgBox "Не удалось загрузить модуль modBuild.", vbCritical, MSG_TITLE
    app.Quit
    WScript.Quit 1
End If

On Error Resume Next
app.RunCommand 126
Err.Clear
result = app.Run("BuildAll", sqlDir, resDir, logPath)
If Err.Number <> 0 Then
    MsgBox "Построение остановилось с ошибкой: " & Err.Description & vbCrLf & vbCrLf & _
           "Скорее всего, в одном из модулей есть ошибка компиляции. Откройте Склад.accdb, " & _
           "нажмите Alt+F11, затем Отладка - Компилировать, и сообщите, какая строка подсвечена.", vbCritical, MSG_TITLE
    WScript.Quit 1
End If
On Error GoTo 0

On Error Resume Next
app.RunCommand 126
app.CloseCurrentDatabase
app.Quit
On Error GoTo 0

If result = "OK" Then
    MsgBox "База данных собрана: " & targetPath & vbCrLf & "Сейчас она откроется.", vbInformation, MSG_TITLE
Else
    MsgBox "База собрана, но при построении были ошибки (" & result & ")." & vbCrLf & _
           "Подробности записаны в файл:" & vbCrLf & logPath & vbCrLf & vbCrLf & ErrorLines(), vbExclamation, MSG_TITLE
End If

shell.Run """" & targetPath & """"
