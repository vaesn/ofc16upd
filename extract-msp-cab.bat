@echo off
setlocal enableextensions
chcp 65001 >nul

:: ================= 配置区 =================
set "SRC=%~dp0mspcab"
set "OUT=%~dp0extracted-msp"
set "ZIP=C:\Program Files\7-Zip\7z.exe"
set "FORCE=0"
set "QUIET7Z=1"
set "HANDLE_MSU=1"
set "AUTOFB=1"
set "DEBUGTREE=1"
:: ==========================================

if "%QUIET7Z%"=="1" (set "QSW=-bso0 -bsp0") else (set "QSW=")

if not "%~1"=="" set "SRC=%~1"
if "%SRC:~-1%" neq "\" set "SRC=%SRC%\"

:: 校验 7z.exe 是否存在
if not exist "%ZIP%" (
    echo [ERROR] 未找到 7z.exe: "%ZIP%"
    exit /b 1
)

if "%FORCE%"=="1" if exist "%OUT%" rd /s /q "%OUT%"

set "TS="
for /f %%I in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss" 2^>nul') do set "TS=%%I"
if defined TS goto TsOk
call :FallbackTS
:TsOk
set "LOG=%~dp0extract_%TS%.log"

if not exist "%OUT%" md "%OUT%"
if not exist "%OUT%\msp" md "%OUT%\msp"
set "COLLECTED=%OUT%\msp\collected.txt"
set "MANIFEST=%OUT%\msp_manifest.csv"
if not exist "%MANIFEST%" >"%MANIFEST%" echo MSP文件,大小字节,来源路径

echo [%date% %time%] 开始提取 > "%LOG%"
>>"%LOG%" echo [INFO] 7z=%ZIP% FORCE=%FORCE% QUIET7Z=%QUIET7Z% AUTOFB=%AUTOFB% HANDLE_MSU=%HANDLE_MSU%

set /a N_EXE=0, N_CAB=0, N_MSU=0, N_MSP=0, N_COLL=0, N_FAIL=0, N_FAILC=0, N_SKIP=0, Z_MSP=0, FB=0
set "FAILLIST="
set "NOMSP="

set /a T_EXE=0, T_CAB=0, T_MSU=0
for /f %%C in ('dir /b /a:-d "%SRC%*.exe" 2^>nul ^| findstr /v /i /c:"7za.exe" /c:"7z.exe" ^| find /c /v ""') do set /a T_EXE=%%C
for /f %%C in ('dir /b /a:-d "%SRC%*.cab" 2^>nul ^| find /c /v ""') do set /a T_CAB=%%C
if "%HANDLE_MSU%"=="1" for /f %%C in ('dir /b /a:-d "%SRC%*.msu" 2^>nul ^| find /c /v ""') do set /a T_MSU=%%C

echo ====== 1/6 EXE 提取 ======
for %%F in ("%SRC%*.exe") do (
    if /i not "%%~nxF"=="7za.exe" if /i not "%%~nxF"=="7z.exe" (
        set /a N_EXE+=1
        call :Progress %%N_EXE%% %T_EXE% "%%~nxF"
        call :ExtractOne "%%~fF" "%OUT%\%%~nF"
    )
)

echo ====== 2/6 CAB 提取 ======
for %%F in ("%SRC%*.cab") do (
    set /a N_CAB+=1
    call :Progress %%N_CAB%% %T_CAB% "%%~nxF"
    call :ExtractOne "%%~fF" "%OUT%\cab_%%~nF"
)

if "%HANDLE_MSU%"=="0" goto NoMsu
echo ====== 3/6 MSU 提取（可选） ======
for %%F in ("%SRC%*.msu") do (
    set /a N_MSU+=1
    call :Progress %%N_MSU%% %T_MSU% "%%~nxF"
    call :ExtractOne "%%~fF" "%OUT%\msu_%%~nF"
)
:NoMsu

echo ====== 4/6 递归解压嵌套 CAB ======
call :ExpandCabs

echo ====== 5/6 汇总 MSP ======
call :CollectAll

if "%AUTOFB%"=="0" goto NoFb
echo ====== 6/6 原生兜底：对仍无 MSP 的来源 ======
for %%F in ("%SRC%*.exe") do if /i not "%%~nxF"=="7za.exe" if /i not "%%~nxF"=="7z.exe" call :FbExe "%%~fF"
for %%F in ("%SRC%*.cab") do call :FbCab "%%~fF"
if %FB% EQU 0 goto NoFb
echo   [..] 兜底产出了新文件，继续展开嵌套 CAB 并二次汇总...
call :ExpandCabs
call :CollectAll
:NoFb

echo ====== 校验 ======
for /d %%D in ("%OUT%\*") do if /i not "%%~nxD"=="msp" call :CheckOne "%%~fD"

echo ====== 文件类型统计（输出目录内，含隐藏） ======
call :Census

echo.
echo [OK] 全部完成
echo       源 EXE:%N_EXE%  源 CAB:%N_CAB%  源 MSU:%N_MSU%  跳过已提取:%N_SKIP%
echo       收集 MSP:%N_MSP% 个（重名改名 %N_COLL% 个，0 字节跳过 %Z_MSP% 个）
if %FB% GTR 0 echo       原生兜底触发:%FB% 个来源
if %N_FAIL% GTR 0 echo   [!] 解压失败 %N_FAIL% 个:%FAILLIST%
if %N_FAILC% GTR 0 echo   [!] MSP 复制/改名失败 %N_FAILC% 个，详见日志
if defined NOMSP echo   [i] 仍未发现 MSP 的来源:%NOMSP%
echo       MSP 目录:%OUT%\msp\
echo       MSP 清单:%MANIFEST%
echo       日志:%LOG%

if "%DEBUGTREE%"=="1" call :DumpTree

>>"%LOG%" echo [%date% %time%] 完成 EXE=%N_EXE% CAB=%N_CAB% MSU=%N_MSU% MSP=%N_MSP% 改名=%N_COLL% 0字节=%Z_MSP% 兜底=%FB% 解压失败=%N_FAIL% 复制失败=%N_FAILC%
set /a RC_TOT=N_FAIL+N_FAILC
set "EXITCODE=0"
if %RC_TOT% GTR 0 set "EXITCODE=1"
echo.
echo [DONE] 脚本正常执行完毕。若窗口没等到这一行就消失，说明脚本被提前终止。

endlocal & exit /b %EXITCODE%


:: ================ 子过程 ================

:Progress
<nul set /p "=[%1/%2] %~3"
echo(
goto :eof

:FallbackTS
set "RAW=%date% %time%"
set "TS="
:FTS_Loop
if not defined RAW goto :eof
set "C=%RAW:~0,1%"
set "RAW=%RAW:~1%"
if "%C%" GEQ "0" if "%C%" LEQ "9" set "TS=%TS%%C%"
goto FTS_Loop

:HasFiles
dir /b /a "%~1" 2>nul | findstr /r ".*" >nul 2>&1 && exit /b 0
exit /b 1

:MarkFail
echo   [FAIL] %~1 解压失败 rc=%2，详见日志
>>"%LOG%" echo [FAIL] %~1 rc=%2
set /a N_FAIL+=1
set "FAILLIST=%FAILLIST% %~1"
goto :eof

:ExtractOne
rem %1=源文件  %2=输出目录
if "%FORCE%"=="1" goto EO_Go
call :HasFiles "%~2"
if errorlevel 1 goto EO_Go
echo   [SKIP] %~nx1 已提取过，跳过
>>"%LOG%" echo [SKIP] %~nx1 目标已存在
set /a N_SKIP+=1
goto :eof
:EO_Go
if not exist "%~2" md "%~2"
>>"%LOG%" echo [%date% %time%] CMD: "%ZIP%" x "%~1" %QSW% -o"%~2" -y
"%ZIP%" x "%~1" %QSW% -o"%~2" -y >> "%LOG%" 2>&1
set "RC=%errorlevel%"
>>"%LOG%" echo [%~nx1] rc=%RC%
if %RC% EQU 0 echo   [OK] %~nx1
if %RC% EQU 1 echo   [WARN] %~nx1 完成但有警告，详见日志
if %RC% GEQ 2 call :MarkFail "%~nx1" %RC%
attrib -r -h -s "%~2\*" /S /D >nul 2>&1
goto :eof

:ExpandCabs
set /a ROUND=0
:EC_Round
set /a ROUND+=1
set "CABLIST=%TEMP%\extract_cablist_%ROUND%_%RANDOM%.tmp"
dir /s /b /a:-d "%OUT%\*.cab" 2>nul | findstr /v /i /r "\.done$ \.fail$" > "%CABLIST%"
set /a FOUND=0
for /f "usebackq delims=" %%F in ("%CABLIST%") do (
    set /a FOUND+=1
    call :DoCab "%%F"
)
del /f /q "%CABLIST%" >nul 2>&1
echo   第 %ROUND% 轮：解压 CAB %FOUND% 个
>>"%LOG%" echo [CAB] 第 %ROUND% 轮解压 %FOUND% 个
if %FOUND% GTR 0 if %ROUND% LSS 20 goto EC_Round
if %FOUND% GTR 0 echo   [WARN] 嵌套超过 20 轮仍未收敛，中止以防死循环
goto :eof

:DoCab
if not exist "%~dpn1\" md "%~dpn1"
>>"%LOG%" echo [%date% %time%] CMD: "%ZIP%" x "%~1" %QSW% -o"%~dpn1" -y
"%ZIP%" x "%~1" %QSW% -o"%~dpn1" -y >> "%LOG%" 2>&1
set "RC=%errorlevel%"
>>"%LOG%" echo [CAB] %~nx1 rc=%RC%
attrib -r -h -s "%~1" >nul 2>&1
attrib -r -h -s "%~dpn1\*" /S /D >nul 2>&1
if %RC% EQU 0 echo   [OK] 嵌套CAB %~nx1
if %RC% EQU 1 echo   [WARN] 嵌套CAB %~nx1 完成但有警告
if %RC% GEQ 2 call :MarkFail "嵌套CAB %~nx1" %RC%
set "TAG=done"
if %RC% GEQ 2 set "TAG=fail"
ren "%~1" "%~nx1.%TAG%" >nul 2>&1
if errorlevel 1 del /f /q "%~1" >nul 2>&1
goto :eof

:CollectAll
set "MSPLIST=%TEMP%\extract_msplist_%RANDOM%.tmp"
dir /s /b /a:-d "%OUT%\*.msp" 2>nul > "%MSPLIST%"
set /a MSC=0
for /f %%K in ('type "%MSPLIST%" ^| find /c /v ""') do set /a MSC=%%K
echo   [..] 递归扫描到 MSP 候选 %MSC% 个，开始汇总...
for /f "usebackq delims=" %%P in ("%MSPLIST%") do call :CollectOne "%%P"
del /f /q "%MSPLIST%" >nul 2>&1
for %%M in ("%SRC%*.msp") do call :CollectOne "%%~fM"
echo   [..] 累计收集 MSP %N_MSP% 个
goto :eof

:: ---------- 核心收集逻辑（已修复重名计数） ----------
:CollectOne
rem %1=MSP 完整路径
if /i "%~dp1"=="%OUT%\msp\" goto :eof
findstr /x /i /c:"%~f1" "%COLLECTED%" >nul 2>&1 && goto :eof
set "RENAMED="
set "ZB="
for %%Z in ("%~f1") do if "%%~zZ"=="0" set "ZB=1"
if not defined ZB goto CO_SizeOk
echo   [WARN] 跳过 0 字节 MSP，源文件可能未解完整
>>"%LOG%" echo [MSP] [WARN] 0字节 %~f1
set /a Z_MSP+=1
goto :eof

:CO_SizeOk
set "DST=%OUT%\msp\%~nx1"
if not exist "%DST%" goto CO_Copy
rem ---- 重名：比较文件修改时间（用 PowerShell 直接比较，避免 64 位整数溢出） ----
set "NEWER="
for /f %%T in ('powershell -NoProfile -Command "try{if((Get-Item -LiteralPath '%~f1').LastWriteTime -gt (Get-Item -LiteralPath '%DST%').LastWriteTime){'1'}else{'0'}}catch{'0'}"') do set "NEWER=%%T"
if "%NEWER%"=="1" goto CO_OldExist
rem ---- 新文件较旧（或相同）：新文件加前缀 ----
set /a MCNT=0
set "DST=%OUT%\msp\pre_%~nx1"
:CO_WaitN
if not exist "%DST%" (
    set "RENAMED=1"
    goto CO_Copy
)
set /a MCNT+=1
set "DST=%OUT%\msp\pre%MCNT%_%~nx1"
if %MCNT% LSS 500 goto CO_WaitN
echo   [FAIL] MSP 命名异常（pre_ 溢出），详见日志
>>"%LOG%" echo [MSP] [FAIL] pre_ 命名溢出 %~f1
set /a N_FAILC+=1
goto :eof

:CO_OldExist
rem ---- 已存在的文件较旧：把它改名，新文件占原名 ----
set /a MCNT=0
set "OLD=%OUT%\msp\pre_%~nx1"
:CO_WaitO
if not exist "%OLD%" goto CO_RenOld
set /a MCNT+=1
set "OLD=%OUT%\msp\pre%MCNT%_%~nx1"
if %MCNT% LSS 500 goto CO_WaitO
echo   [FAIL] MSP 命名异常（旧文件改名溢出），详见日志
>>"%LOG%" echo [MSP] [FAIL] 旧文件改名溢出 %~f1
set /a N_FAILC+=1
goto :eof

:CO_RenOld
move /y "%DST%" "%OLD%" >>"%LOG%" 2>&1
if errorlevel 1 (
    echo   [WARN] 旧文件改名失败，改为保留新文件副本
    >>"%LOG%" echo [MSP] [WARN] 旧文件改名失败 %DST% -^> %OLD%，改为保留新文件副本
    set /a MCNT=0
    set "DST=%OUT%\msp\pre_%~nx1"
    :CO_FbPre
    if not exist "%DST%" (
        set "RENAMED=1"
        goto CO_Copy
    )
    set /a MCNT+=1
    set "DST=%OUT%\msp\pre%MCNT%_%~nx1"
    if %MCNT% LSS 500 goto CO_FbPre
    echo   [FAIL] MSP 命名异常（退化 pre_ 溢出），详见日志
    >>"%LOG%" echo [MSP] [FAIL] 退化 pre_ 命名溢出 %~f1
    set /a N_FAILC+=1
    goto :eof
)
>>"%LOG%" echo [MSP] 旧文件 %DST% 较早，已改名为 %OLD%
set "DST=%OUT%\msp\%~nx1"
set "RENAMED=1"
goto CO_Copy


:CO_Copy
copy /y "%~f1" "%DST%" >nul 2>&1
if errorlevel 1 goto CO_Fail
set /a N_MSP+=1
if defined RENAMED (
    set /a N_COLL+=1
    >>"%LOG%" echo [MSP] [RENAME] 因重名改名：源=%~f1 目标=%DST%
)
>>"%COLLECTED%" echo %~f1
call :LogMsp "%DST%" "%~f1"
goto :eof

:CO_Fail
echo   [FAIL] MSP 复制失败，详见日志
>>"%LOG%" echo [MSP] [FAIL] 复制失败 %~f1
set /a N_FAILC+=1
goto :eof

:LogMsp
rem %1=目标  %2=来源
for %%D in ("%~1") do (
    set "MSN=%%~nxD"
    set "MSZ=%%~zD"
)
echo   [OK] %MSN%
>>"%MANIFEST%" echo %MSN%,%MSZ%,%~2
>>"%LOG%" echo [MSP] %~2 收集为 %~1
set "MSN="
set "MSZ="
goto :eof

:: ---------- 兜底（不变） ----------
:FbExe
set /a C=0
for /f %%K in ('dir /s /b /a:-d "%OUT%\%~n1\*.msp" 2^>nul ^| find /c /v ""') do set /a C=%%K
if %C% GTR 0 goto :eof
set "FBOUT=%OUT%\%~n1\_native"
call :HasFiles "%FBOUT%"
if not errorlevel 1 goto :eof
echo   [..] %~nx1 未见 MSP，尝试原生 /extract 兜底...
if not exist "%FBOUT%" md "%FBOUT%"
>>"%LOG%" echo [%date% %time%] [FB] "%~f1" /extract:"%FBOUT%"
"%~f1" /extract:"%FBOUT%" /quiet /norestart /log:"%TEMP%\msxfb_%~n1.log" >> "%LOG%" 2>&1
set "RC=%errorlevel%"
>>"%LOG%" echo [FB] %~nx1 rc=%RC%
attrib -r -h -s "%FBOUT%\*" /S /D >nul 2>&1
set "FBOK=1"
if %RC% GEQ 2 if not "%RC%"=="3010" if not "%RC%"=="1641" set "FBOK=0"
if "%FBOK%"=="1" goto FbExeOk
echo   [FAIL] 原生提取 %~nx1 rc=%RC%
>>"%LOG%" echo [FAIL] 原生提取 %~nx1 rc=%RC%
set /a N_FAIL+=1
set "FAILLIST=%FAILLIST% %~nx1(fb)"
goto :eof
:FbExeOk
echo   [OK] 原生提取 %~nx1
set /a FB+=1
goto :eof

:FbCab
set /a C=0
for /f %%K in ('dir /s /b /a:-d "%OUT%\cab_%~n1\*.msp" 2^>nul ^| find /c /v ""') do set /a C=%%K
if %C% GTR 0 goto :eof
set "FBOUT=%OUT%\cab_%~n1\_native"
call :HasFiles "%FBOUT%"
if not errorlevel 1 goto :eof
echo   [..] %~nx1 未见 MSP，尝试 expand 兜底...
if not exist "%FBOUT%" md "%FBOUT%"
>>"%LOG%" echo [%date% %time%] [FB] expand -F:* "%~f1" "%FBOUT%"
expand -F:* "%~f1" "%FBOUT%" >> "%LOG%" 2>&1
set "RC=%errorlevel%"
>>"%LOG%" echo [FB] %~nx1 rc=%RC%
attrib -r -h -s "%FBOUT%\*" /S /D >nul 2>&1
if %RC% LEQ 1 goto FbCabOk
echo   [FAIL] expand 提取 %~nx1 rc=%RC%
>>"%LOG%" echo [FAIL] expand %~nx1 rc=%RC%
set /a N_FAIL+=1
set "FAILLIST=%FAILLIST% %~nx1(fb)"
goto :eof
:FbCabOk
echo   [OK] expand 提取 %~nx1
set /a FB+=1
goto :eof

:CheckOne
call :HasFiles "%~1"
if errorlevel 1 goto ChkEmpty
set /a CNT=0
for /f %%K in ('dir /s /b /a:-d "%~1\*.msp" 2^>nul ^| find /c /v ""') do set /a CNT=%%K
if %CNT% GTR 0 goto :eof
echo   [提示] 未发现 MSP：%~nx1
>>"%LOG%" echo [CHECK] 未发现 MSP：%~f1
set "NOMSP=%NOMSP% %~nx1"
goto :eof
:ChkEmpty
echo   [提示] 解压结果为空：%~nx1
>>"%LOG%" echo [CHECK] 解压结果为空：%~f1
set "NOMSP=%NOMSP% %~nx1"
goto :eof

:Census
set "FLIST=%TEMP%\extract_files_%RANDOM%.tmp"
dir /s /b /a:-d "%OUT%" 2>nul > "%FLIST%"
for /f "usebackq delims=" %%P in ("%FLIST%") do call :CntExt "%%~xP"
del /f /q "%FLIST%" >nul 2>&1
echo   （C_后缀 即扩展名）
for /f "tokens=1,2 delims==" %%A in ('set C_ 2^>nul') do (
    echo   %%A = %%B
    >>"%LOG%" echo [CENSUS] %%A=%%B
)
goto :eof

:CntExt
set "E=%~1"
if "%E%"=="" set "E=.none"
if "%E%"=="." set "E=.none"
set "E=%E:.=%"
if "%E%"=="" set "E=none"
set /a "C_%E%+=1" 2>nul
goto :eof

:DumpTree
echo [%date% %time%] [TREE] 输出目录完整清单 >> "%LOG%"
dir /s /b /a "%OUT%" >> "%LOG%" 2>&1
goto :eof