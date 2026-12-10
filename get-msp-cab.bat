@echo off
setlocal enableextensions
chcp 65001 >nul

:: ================= 配置区（按需修改） =================
set "ARIA2C=aria2c"
set "URL_FILE="
if not "%~1"=="" set "URL_FILE=%~f1"
if not defined URL_FILE (
    echo [ERROR] 缺少参数：请传入链接文件路径。
    echo 用法: %~nx0 ^<链接文件路径^>
    exit /b 1
)

if not exist "%URL_FILE%" (
    echo [ERROR] 未找到链接文件 "%URL_FILE%"。
    exit /b 1
)
set "DOWNLOAD_DIR=%~dp0mspcab"
set "LOG_FILE=%~dp0get-mspcab.log"
set "MAX_RETRY=8"
set "RETRY_WAIT_SEC=10"
:: =====================================================

:: 检查 aria2c 是否可用（来自 runner 预装的 PATH）
"%ARIA2C%" --version >nul 2>&1
if errorlevel 1 (
    echo [ERROR] aria2c 未找到，请确认 runner 为 windows-latest 或手动安装 aria2。
    exit /b 1
)

:: 检查链接文件是否存在
if not exist "%URL_FILE%" (
    echo [ERROR] 未找到链接文件 "%URL_FILE%"。
    exit /b 1
)

:: 下载目录不存在则创建
if not exist "%DOWNLOAD_DIR%" md "%DOWNLOAD_DIR%"

:: 写入日志头
echo ============================================================ >> "%LOG_FILE%"
echo [%date% %time%] 开始批量下载任务 >> "%LOG_FILE%"
echo 链接文件: %URL_FILE%    保存目录: %DOWNLOAD_DIR% >> "%LOG_FILE%"
echo ============================================================ >> "%LOG_FILE%"

set /a TRY=0

:retry
set /a TRY+=1
echo. >> "%LOG_FILE%"
echo ---------- [%date% %time%] 第 %TRY%/%MAX_RETRY% 轮 ---------- >> "%LOG_FILE%"
echo [运行中] 第 %TRY%/%MAX_RETRY% 轮，输出已写入日志：%LOG_FILE%

"%ARIA2C%" ^
  --input-file="%URL_FILE%" ^
  --dir="%DOWNLOAD_DIR%" ^
  --split=32 ^
  --max-connection-per-server=16 ^
  --min-split-size=16M ^
  --file-allocation=none ^
  --continue=true ^
  --max-tries=4 ^
  --retry-wait=60 ^
  --timeout=120 ^
  --connect-timeout=60 ^
  --disk-cache=64M ^
  --console-log-level=warn ^
  --summary-interval=3 ^
  --async-dns=true ^
  --content-disposition-default-utf8=true ^
  --max-file-not-found=10 ^
  --lowest-speed-limit=10K ^
  --user-agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36" ^
  >> "%LOG_FILE%" 2>&1

set "RC=%errorlevel%"
echo [%date% %time%] 第 %TRY% 轮结束，aria2c 退出码 %RC% >> "%LOG_FILE%"

if "%RC%"=="0" goto done

if %TRY% lss %MAX_RETRY% (
    echo [%date% %time%] 存在失败任务，%RETRY_WAIT_SEC% 秒后自动重试 >> "%LOG_FILE%"
    echo [WARN] 存在失败任务，%RETRY_WAIT_SEC% 秒后自动重试...
    timeout /t %RETRY_WAIT_SEC% /nobreak >nul
    goto retry
)

echo [%date% %time%] [WARN] 已重试 %MAX_RETRY% 轮仍有失败，请检查日志后重跑 >> "%LOG_FILE%"
echo [WARN] 已重试 %MAX_RETRY% 轮仍有失败，详见日志
goto end

:done
echo [%date% %time%] [OK] 全部任务下载完成 >> "%LOG_FILE%"
echo [OK] 全部任务下载完成
goto end

:end
endlocal & exit /b %RC%