@echo off
cd /d "%~dp0"
set "PATH=C:\Windows\System32;C:\Windows;C:\Windows\System32\Wbem;C:\Windows\System32\WindowsPowerShell\v1.0;C:\Program Files\Git\cmd;G:\CS_G3_S1\dev\flutter_sdk\flutter\bin"
set "PATHEXT=.COM;.EXE;.BAT;.CMD"
echo Building the app. The first time can take 5 to 15 minutes...
call flutter build apk --release > build_log.txt 2>&1
if exist "build\app\outputs\flutter-apk\app-release.apk" copy /y "build\app\outputs\flutter-apk\app-release.apk" "SmartNest.apk" >nul
echo BUILD FINISHED >> build_log.txt
type build_log.txt
pause
