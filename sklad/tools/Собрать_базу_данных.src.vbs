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

' Загружает один модуль из файла .bas указанным способом.
' Способы: "windows-1251" и "unicode" - загрузка средствами Access, "vbe" - вставка текста через редактор VBA.
Function ImportModuleBy(moduleName, mode)
    Dim source, tempFile, comp, clean, code, i

    ImportModuleBy = False
    source = ReadUtf8(vbaDir & moduleName & ".bas")

    If mode = "vbe" Then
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
    Else
        On Error Resume Next
        Err.Clear
        tempFile = TempModuleFile(moduleName, source, mode)
        app.LoadFromText acModule, moduleName, tempFile
        If Err.Number <> 0 Then
            lastImportError = lastImportError & "LoadFromText (" & mode & "): " & Err.Number & " " & Err.Description & vbCrLf
            LogLine "Модуль " & moduleName & ", LoadFromText " & mode & ": " & Err.Number & " " & Err.Description
            Err.Clear
        End If
        If fso.FileExists(tempFile) Then fso.DeleteFile tempFile
        On Error GoTo 0
    End If

    If ModuleExists(moduleName) Then ImportModuleBy = True
End Function

' Удаляет модуль из базы (нужно, чтобы попробовать другой способ загрузки).
Sub RemoveModule(moduleName)
    On Error Resume Next
    app.DoCmd.Close 5, moduleName, 2
    Err.Clear
    app.DoCmd.DeleteObject 5, moduleName
    If Err.Number <> 0 Then
        LogLine "Не удалось удалить модуль " & moduleName & ": " & Err.Number & " " & Err.Description
        Err.Clear
    End If
    On Error GoTo 0
End Sub

' Проверка, что модули загрузились без искажений: процедура Ping из modHandlers должна выполниться.
Function ModulesWork()
    Dim answer
    ModulesWork = False
    On Error Resume Next
    app.RunCommand 126
    If Err.Number <> 0 Then
        LogLine "Компиляция: " & Err.Number & " " & Err.Description
        Err.Clear
    End If
    answer = app.Run("Ping")
    If Err.Number <> 0 Then
        LogLine "Проверочный вызов Ping через Run: " & Err.Number & " " & Err.Description
        Err.Clear
        answer = app.Eval("Ping()")
        If Err.Number <> 0 Then
            LogLine "Проверочный вызов Ping через Eval: " & Err.Number & " " & Err.Description
            Err.Clear
        End If
    End If
    If answer = "OK" Then ModulesWork = True
    On Error GoTo 0
End Function

' Записывает в журнал, что лежит в модуле: число строк и первые строки (чтобы видеть, не исказился ли текст).
Sub DescribeModule(moduleName)
    Dim cm, n, i, t
    On Error Resume Next
    Set cm = app.VBE.ActiveVBProject.VBComponents(moduleName).CodeModule
    If Err.Number <> 0 Then
        LogLine "Модуль " & moduleName & " в редакторе VBA не найден: " & Err.Number & " " & Err.Description
        Err.Clear
        Exit Sub
    End If
    n = cm.CountOfLines
    LogLine "Модуль " & moduleName & ": строк " & n
    For i = 1 To 6
        If i <= n Then LogLine "    " & i & ": " & cm.Lines(i, 1)
    Next
    LogLine "    процедура Ping на строке: " & cm.ProcStartLine("Ping", 0)
    Err.Clear
    On Error GoTo 0
End Sub

' Подключает к проекту библиотеку DAO (работа с запросами). В базе, созданной не в Access,
' этой ссылки нет, и без нее код не компилируется: "User-defined type not defined".
Sub EnsureDaoReference()
    Dim r, found, guids, g
    found = False
    On Error Resume Next
    For Each r In app.References
        If r.Name = "DAO" Then found = True
    Next
    Err.Clear
    If found Then
        LogLine "Ссылка на DAO уже есть"
        On Error GoTo 0
        Exit Sub
    End If
    app.References.AddFromGuid "{4AC9E1DA-5BAD-4AC7-86E3-24F4CDCECA28}", 12, 0
    If Err.Number <> 0 Then
        LogLine "Ссылка на DAO 12.0 (ACE): " & Err.Number & " " & Err.Description
        Err.Clear
        app.References.AddFromGuid "{00025E01-0000-0000-C000-000000000046}", 5, 0
        If Err.Number <> 0 Then
            LogLine "Ссылка на DAO 3.6: " & Err.Number & " " & Err.Description
            Err.Clear
        End If
    End If
    For Each r In app.References
        LogLine "    ссылка: " & r.Name & " (" & r.FullPath & ")"
    Next
    Err.Clear
    On Error GoTo 0
End Sub

' Находит строку, на которой Access останавливает компиляцию, и записывает ее в журнал.
' Access сам покажет окно с ошибкой компиляции - его нужно закрыть кнопкой OK.
Function DiagnoseCompile()
    Dim ctl, pane, sl, sc, el, ec, modName, i, first, last, cm
    DiagnoseCompile = ""
    On Error Resume Next
    app.VBE.MainWindow.Visible = True
    Set ctl = app.VBE.CommandBars.FindControl(1, 578)
    If ctl Is Nothing Then
        DiagnoseCompile = "не удалось получить доступ к редактору VBA"
        Err.Clear
        Exit Function
    End If
    ctl.Execute
    Err.Clear
    Set pane = app.VBE.ActiveCodePane
    If pane Is Nothing Then
        DiagnoseCompile = "ошибка компиляции не найдена (или нет доступа к редактору VBA)"
        Err.Clear
        Exit Function
    End If
    sl = CLng(0): sc = CLng(0): el = CLng(0): ec = CLng(0)
    pane.GetSelection sl, sc, el, ec
    Set cm = pane.CodeModule
    modName = cm.Name
    DiagnoseCompile = "модуль " & modName & ", строка " & sl & ": " & Trim(cm.Lines(sl, 1))
    LogLine "Окно вокруг ошибки (модуль " & modName & ", выделено с " & sl & " по " & el & ", верхняя видимая строка " & pane.TopLine & "):"
    first = sl - 3
    If first < 1 Then first = 1
    last = sl + 3
    For i = first To last
        LogLine "    " & i & ": " & cm.Lines(i, 1)
    Next
    Err.Clear
    On Error GoTo 0
End Function

' Загружает оба модуля. Способы пробуем по очереди; после каждого проверяем, что код работает.
Function ImportAllModules()
    Dim modes, mode, ok1, ok2, where

    ImportAllModules = False
    lastImportError = ""
    modes = Array("windows-1251", "unicode", "vbe")
    For Each mode In modes
        LogLine "Загрузка модулей способом: " & mode
        ok1 = ImportModuleBy("modHandlers", mode)
        ok2 = ImportModuleBy("modBuild", mode)
        If ok1 And ok2 Then
            EnsureDaoReference
            If ModulesWork() Then
                LogLine "Модули загружены и работают (способ " & mode & ")"
                ImportAllModules = True
                Exit Function
            End If
            LogLine "Модули загрузились, но не работают (способ " & mode & ")"
        End If
        RemoveModule "modHandlers"
        RemoveModule "modBuild"
    Next

    ' ничего не сработало: загружаем код еще раз и просим Access показать место ошибки
    ImportModuleBy "modHandlers", "windows-1251"
    ImportModuleBy "modBuild", "windows-1251"
    EnsureDaoReference
    DescribeModule "modHandlers"
    DescribeModule "modBuild"
    MsgBox "Код загружен, но Access не может его откомпилировать." & vbCrLf & _
           "Сейчас Access покажет сообщение об ошибке компиляции. Нажмите в нем OK - скрипт запишет, где ошибка.", _
           vbExclamation, MSG_TITLE
    where = DiagnoseCompile()
    lastImportError = lastImportError & "Место ошибки: " & where & vbCrLf
    LogLine "Место ошибки компиляции: " & where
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

' Снимает с файлов метку "загружено из интернета": из-за нее Access блокирует программный код в базе,
' и процедуры "не находятся", даже когда с кодом все в порядке.
Sub UnblockFiles(path)
    On Error Resume Next
    shell.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ""Get-ChildItem -LiteralPath '" & _
              Replace(path, "'", "''") & "' -Recurse -Force | Unblock-File""", 0, True
    LogLine "Метка загрузки из интернета снята с файлов папки (код " & Err.Number & ")"
    Err.Clear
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
UnblockFiles folder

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
EnsureDaoReference

If Not ImportAllModules() Then
    ShowFailure "загрузка модулей с программным кодом" & vbCrLf & lastImportError & vbCrLf & _
        "Код загрузился, но Access не смог его откомпилировать. Откройте Склад.accdb, нажмите Alt+F11, " & _
        "затем Отладка - Компилировать. Access подсветит строку с ошибкой - сделайте ее снимок. " & _
        "Если в тексте выше есть слова про объектную модель VBA, включите в Центре управления безопасностью " & _
        "параметр 'Доверять доступ к объектной модели проектов VBA'.", 0, "см. выше"
    app.Visible = True
    WScript.Quit 1
End If

On Error Resume Next
app.RunCommand 126
If Err.Number <> 0 Then
    LogLine "Компиляция модулей: " & Err.Number & " " & Err.Description
    Err.Clear
End If
result = app.Run("BuildAll", sqlDir, resDir, logPath)
If Err.Number = 2517 Then
    Err.Clear
    result = app.Eval("BuildAll('" & sqlDir & "','" & resDir & "','" & logPath & "')")
End If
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
