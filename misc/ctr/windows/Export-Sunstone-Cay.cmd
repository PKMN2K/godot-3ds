@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"
"%~dp0Godot-CTR.console.exe" --headless --path "%~dp0Sunstone-Cay" --import
if errorlevel 1 goto failed
"%~dp0Godot-CTR.console.exe" --headless --path "%~dp0Sunstone-Cay" --export-release "Nintendo 3DS" "%~dp0Sunstone-Cay.3ds"
if errorlevel 1 goto failed
echo Created "%~dp0Sunstone-Cay.3ds"
"%~dp0Godot-CTR.console.exe" --headless --path "%~dp0Sunstone-Cay" --export-release "Nintendo 3DS" "%~dp0Sunstone-Cay.3dsx"
if errorlevel 1 goto failed
echo Created "%~dp0Sunstone-Cay.3dsx"
pause
exit /b 0
:failed
echo Export failed. Review the messages above.
pause
exit /b 1
