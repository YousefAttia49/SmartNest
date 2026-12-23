@echo off
cd /d "%~dp0"
set "PATH=C:\Windows\System32;C:\Windows;C:\Windows\System32\Wbem;C:\Windows\System32\WindowsPowerShell\v1.0;C:\Program Files\Git\cmd;G:\CS_G3_S1\dev\flutter_sdk\flutter\bin"
set "PATHEXT=.COM;.EXE;.BAT;.CMD"
echo Checking Flutter and preparing the app. This can take a few minutes...
where flutter >nul 2>nul
if errorlevel 1 (
  echo FLUTTER NOT FOUND in PATH > setup_log.txt
  echo Flutter was not found. Tell Claude, or add flutter\bin to PATH.
  if not "%TERM_PROGRAM%"=="vscode" pause
  exit /b 1
)
(
  call flutter --version
  call flutter create . --platforms=android --project-name smartnest_app
  call flutter doctor
) > setup_log.txt 2>&1
powershell -NoProfile -Command "$f='android\app\src\main\AndroidManifest.xml'; $t=[IO.File]::ReadAllText($f); if($t -notmatch 'permission.INTERNET'){ $t=([regex]'<application').Replace($t,('<uses-permission android:name=\"android.permission.INTERNET\"/>'+[Environment]::NewLine+'    <application'),1); [IO.File]::WriteAllText($f,$t) }" >> setup_log.txt 2>&1
(
  call flutter pub get
  call flutter analyze
  call flutter test
) >> setup_log.txt 2>&1
type setup_log.txt
echo.
echo Finished. The full result is in setup_log.txt
if not "%TERM_PROGRAM%"=="vscode" pause
