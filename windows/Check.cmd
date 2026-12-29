@echo off
setlocal
pushd "%~dp0"
if not exist DeadLine.exe (
  echo Please run Check.cmd from the fully extracted DeadLine folder.
  pause
  exit /b 5
)
echo Testing the local interface and encrypted storage. No sign-in needed.
start "" /wait "%~dp0DeadLine.exe" --smoke-test
set "rc=%ERRORLEVEL%"
echo.
if "%rc%"=="0" echo PASS. Next, open DeadLine.exe and test the tray.
if "%rc%"=="1" echo Startup failed. Check Microsoft Edge WebView2 Runtime.
if "%rc%"=="2" echo Window startup timed out.
if "%rc%"=="3" echo WebView2 failed to initialize.
if "%rc%"=="4" echo Cannot read or write temporary app data.
if "%rc%"=="5" echo Incomplete folder. Please extract the entire ZIP.
echo Exit code: %rc%
popd
pause
exit /b %rc%
