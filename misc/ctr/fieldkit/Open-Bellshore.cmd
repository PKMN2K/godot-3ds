@echo off
setlocal
set "editor=%~dp0..\Godot-CTR.exe"
if exist "%~dp0Godot-CTR.exe" set "editor=%~dp0Godot-CTR.exe"
if defined GODOT_EDITOR set "editor=%GODOT_EDITOR%"
if not exist "%editor%" (
    echo Open Godot and import project.godot from this folder.
    echo To use this launcher, put the Bellshore folder beside Godot-CTR.exe.
    pause
    exit /b 1
)
start "" "%editor%" --editor --path "%~dp0." --rendering-method gl_compatibility
