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
Dim app, answer, result, lastImportError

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

' Записывает последний шаг и ошибку в журнал, чтобы было понятно, где остановилось.
Sub LogLine(text)
    Dim ts
    On Error Resume Next
    Set ts = fso.OpenTextFile(logPath, 8, True)
    ts.WriteLine Now & "  " & text
    ts.Close
    On Error GoTo 0
End Sub

' Показывает окно с номером и текстом ошибки и названием шага, на котором она случилась.
Sub ShowFailure(stage, num, desc)
    LogLine "ОШИБКА на шаге: " & stage & " | код " & num & " | " & desc
    MsgBox "Ошибка на шаге: " & stage & vbCrLf & vbCrLf & _
           "Код ошибки: " & num & vbCrLf & _
           "Описание: " & desc & vbCrLf & vbCrLf & _
           "Сделайте снимок этого окна и пришлите его. Подробности лежат в файле " & logPath, _
           vbCritical, MSG_TITLE
End Sub

Function ModuleExists(moduleName)
    Dim m
    ModuleExists = False
    On Error Resume Next
    For Each m In app.CurrentProject.AllModules
        If m.Name = moduleName Then ModuleExists = True
    Next
    Err.Clear
    On Error GoTo 0
End Function

' Пишет текст модуля во временный файл в нужной кодировке, без строки Attribute.
Function TempModuleFile(moduleName, source, charset)
    Dim lines, i, clean, tempFile
    lines = Split(source, vbLf)
    clean = ""
    For i = 0 To UBound(lines)
        If Left(lines(i), 9) <> "Attribute" Then clean = clean & Replace(lines(i), vbCr, "") & vbCrLf
    Next
    tempFile = fso.GetSpecialFolder(2) & "\" & moduleName & ".bas"
    WriteText tempFile, clean, charset
    TempModuleFile = tempFile
End Function

' Загружает модуль из файла .bas. Пробуем три способа по очереди:
' загрузка Access в Юникоде, загрузка в кодировке Windows-1251 и вставка текста через редактор VBA.
Function ImportModule(moduleName)
    Dim source, tempFile, code, comp, clean, charsets, c, i

    ImportModule = False
    lastImportError = ""
    source = ReadUtf8(vbaDir & moduleName & ".bas")

    charsets = Array("unicode", "windows-1251")
    For Each c In charsets
        On Error Resume Next
        Err.Clear
        tempFile = TempModuleFile(moduleName, source, c)
        app.LoadFromText acModule, moduleName, tempFile
        If Err.Number <> 0 Then
            lastImportError = lastImportError & "LoadFromText (" & c & "): " & Err.Number & " " & Err.Description & vbCrLf
            LogLine "Модуль " & moduleName & ", LoadFromText " & c & ": " & Err.Number & " " & Err.Description
            Err.Clear
        End If
        If fso.FileExists(tempFile) Then fso.DeleteFile tempFile
        On Error GoTo 0
        If ModuleExists(moduleName) Then
            ImportModule = True
            Exit Function
        End If
    Next

    ' запасной способ: вставка текста через редактор VBA (нужно разрешить доступ к объектной модели VBA)
    clean = ""
    code = Split(source, vbLf)
    For i = 0 To UBound(code)
        If Left(code(i), 9) <> "Attribute" Then clean = clean & Replace(code(i), vbCr, "") & vbCrLf
    Next
    On Error Resume Next
    Err.Clear
    Set comp = app.VBE.ActiveVBProject.VBComponents.Add(1)
    If Err.Number = 0 Then
        comp.Name = moduleName
        comp.CodeModule.AddFromString clean
    End If
    If Err.Number <> 0 Then
        lastImportError = lastImportError & "Редактор VBA: " & Err.Number & " " & Err.Description & vbCrLf
        LogLine "Модуль " & moduleName & ", редактор VBA: " & Err.Number & " " & Err.Description
        Err.Clear
    End If
    On Error GoTo 0
    If ModuleExists(moduleName) Then ImportModule = True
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

If fso.FileExists(logPath) Then fso.DeleteFile logPath, True
LogLine "Начало сборки. Папка: " & folder

On Error Resume Next
fso.CopyFile templatePath, targetPath, True
If Err.Number <> 0 Then
    ShowFailure "копирование заготовки в Склад.accdb (папка только для чтения, путь слишком длинный или файл занят)", Err.Number, Err.Description
    WScript.Quit 1
End If
fso.GetFile(targetPath).Attributes = 0
Err.Clear

Set app = CreateObject("Access.Application")
If Err.Number <> 0 Then
    ShowFailure "запуск Microsoft Access (он не установлен или установлен не полностью)", Err.Number, Err.Description
    WScript.Quit 1
End If

app.AutomationSecurity = 1
Err.Clear
app.Visible = True
Err.Clear
app.OpenCurrentDatabase targetPath
If Err.Number <> 0 Then
    ShowFailure "открытие Склад.accdb в Access", Err.Number, Err.Description
    app.Quit
    WScript.Quit 1
End If
On Error GoTo 0
LogLine "База открыта в Access, версия " & app.Version

If Not ImportModule("modHandlers") Then
    ShowFailure "загрузка модуля modHandlers" & vbCrLf & lastImportError & vbCrLf & _
        "Если в тексте ошибки есть слова про доступ к объектной модели VBA: в Access откройте " & _
        "Файл - Параметры - Центр управления безопасностью - Параметры центра управления безопасностью - " & _
        "Параметры макросов, включите 'Доверять доступ к объектной модели проектов VBA' и запустите скрипт снова.", 0, "см. выше"
    app.Quit
    WScript.Quit 1
End If
LogLine "Модуль modHandlers загружен"
If Not ImportModule("modBuild") Then
    ShowFailure "загрузка модуля modBuild" & vbCrLf & lastImportError, 0, "см. выше"
    app.Quit
    WScript.Quit 1
End If
LogLine "Модуль modBuild загружен"

On Error Resume Next
app.RunCommand 126
If Err.Number <> 0 Then
    LogLine "Компиляция модулей: " & Err.Number & " " & Err.Description
    Err.Clear
End If
result = app.Run("BuildAll", sqlDir, resDir, logPath)
If Err.Number <> 0 Then
    ShowFailure "построение запросов, форм и отчетов (процедура BuildAll)." & vbCrLf & _
        "Если ошибка про компиляцию: откройте Склад.accdb, нажмите Alt+F11, затем Отладка - Компилировать и сообщите, какая строка подсвечена", _
        Err.Number, Err.Description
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
