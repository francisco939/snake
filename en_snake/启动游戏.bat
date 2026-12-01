@echo off
setlocal
chcp 65001 >nul
set "GAME=%~dp0game"
if not exist "%GAME%\project.godot" set "GAME=%~dp0en_snake\game"
if not exist "%GAME%\project.godot" set "GAME=d:\code\snake\en_snake\game"
if not exist "%GAME%\project.godot" goto nogame

set "GODOT=D:\Apps\godot\Godot_v4.7.2-stable_win64.exe"
if exist "%GODOT%" goto run

set "GODOT=C:\Program Files\Godot\Godot_v4.7.2-stable_win64.exe"
if exist "%GODOT%" goto run

set "GODOT=C:\Program Files (x86)\Godot\Godot_v4.7.2-stable_win64.exe"
if exist "%GODOT%" goto run

echo 未找到 Godot 4.7.2，改用 PATH 中的 godot...
start "" godot --path "%GAME%"
exit /b 0

:run
start "" "%GODOT%" --path "%GAME%"
exit /b 0

:nogame
echo 未找到游戏工程 game\project.godot，请把本文件放在 en_snake 目录下。
pause
exit /b 1