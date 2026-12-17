@echo off
setlocal
set "editor=%~dp0..\Godot-CTR.exe"
if exist "%~dp0Godot-CTR.exe" set "editor=%~dp0Godot-CTR.exe"
if defined GODOT_EDITOR set "editor=%GODOT_EDITOR%"
if not exist "%editor%" (
    echo Set GODOT_EDITOR to the Godot executable or put Fieldkit beside Godot-CTR.exe.
    pause
    exit /b 1
)
if not exist "%~dp0.godot\imported" (
    "%editor%" --headless --path "%~dp0." --import
    if errorlevel 1 exit /b 1
)
start "Monster Tamer Essentials OR" "%editor%" --path "%~dp0." --rendering-method gl_compatibility res://mte/studio.tscn
