@echo off
chcp 65001 >nul
cd /d "%~dp0"
"E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://tests/BotTest.tscn
pause
