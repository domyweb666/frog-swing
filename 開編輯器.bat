@echo off
cd /d "%~dp0"
set "GODOT=E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64.exe"
set "GODOTC=E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%GODOT%" (
  echo 找不到 Godot：%GODOT%
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0." --editor
