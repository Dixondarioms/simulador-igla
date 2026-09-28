@echo off
rem Importa en Godot los modelos (modelos\) y ambientes (ambientes\) nuevos,
rem para que carguen rapido. Hace falta Godot: variable GODOT o la copia del
rem simulador de tiro.
setlocal
cd /d "%~dp0"
set "EXE=%GODOT%"
if "%EXE%"=="" if exist "herramientas\godot\Godot_v4.7.2-stable_win64_console.exe" set "EXE=herramientas\godot\Godot_v4.7.2-stable_win64_console.exe"
if "%EXE%"=="" if exist "..\simulador\herramientas\godot\Godot_v4.7.2-stable_win64_console.exe" set "EXE=..\simulador\herramientas\godot\Godot_v4.7.2-stable_win64_console.exe"
if "%EXE%"=="" (
  echo No se encontro Godot. Defina la variable GODOT con la ruta del .exe
  pause
  exit /b 1
)
echo Importando modelos y ambientes...
"%EXE%" --headless --path "%~dp0." --import
echo Listo.
pause
endlocal
