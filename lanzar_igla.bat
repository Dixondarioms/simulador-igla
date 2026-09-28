@echo off
rem Simulador Igla: arranca el puente del facsimil y el simulador.
rem
rem   lanzar_igla.bat                      menu normal
rem   lanzar_igla.bat --completa --pantalla=1   a pantalla completa en el proyector
rem
rem Godot: la variable GODOT, o herramientas\godot\ de este repo, o la copia
rem del simulador de tiro (..\simulador\herramientas\godot\).
rem Python: venv\ de este repo, el venv del simulador de tiro, o "py".
setlocal
cd /d "%~dp0"

set "EXE=%GODOT%"
if "%EXE%"=="" if exist "herramientas\godot\Godot_v4.7.2-stable_win64.exe" set "EXE=herramientas\godot\Godot_v4.7.2-stable_win64.exe"
if "%EXE%"=="" if exist "..\simulador\herramientas\godot\Godot_v4.7.2-stable_win64.exe" set "EXE=..\simulador\herramientas\godot\Godot_v4.7.2-stable_win64.exe"
if "%EXE%"=="" (
  echo No se encontro Godot 4.4 o posterior. Defina la variable GODOT con la ruta del .exe
  pause
  exit /b 1
)

rem La primera vez, Godot importa modelos y ambientes (tarda un minuto).
rem Si despues se agregan modelos nuevos, correr importar_modelos.bat (sin
rem importar tambien funcionan, pero cargan mas lento).
if not exist ".godot\imported" (
  echo Preparando modelos por primera vez, espere...
  "%EXE%" --headless --path "%~dp0." --import >nul 2>&1
)

set "PY="
if exist "venv\Scripts\python.exe" set "PY=venv\Scripts\python.exe"
if "%PY%"=="" if exist "..\simulador\venv\Scripts\python.exe" set "PY=..\simulador\venv\Scripts\python.exe"
if "%PY%"=="" set "PY=py"

"%PY%" -c "import serial" 2>nul
if errorlevel 1 (
  echo Aviso: falta pyserial, el facsimil no se conectara. Instalar con:
  echo   "%PY%" -m pip install -r hardware\requirements.txt
) else (
  start "puente_igla" /min "%PY%" hardware\puente_serial.py
)

"%EXE%" --path "%~dp0." -- %*

taskkill /fi "WINDOWTITLE eq puente_igla*" >nul 2>&1
endlocal
