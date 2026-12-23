@echo off
cd /d "%~dp0"
set "PATH=C:\Python314;C:\Windows\System32;C:\Windows"
set "PATHEXT=.COM;.EXE;.BAT;.CMD"
set "PY=python"
if not exist "C:\Python314\python.exe" set "PY=py"
%PY% -c "import serial" 2>nul || %PY% -m pip install pyserial
%PY% gateway.py
pause
