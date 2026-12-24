#!/bin/bash
# 用法：dev/shot.sh vip|imax 室內燈 銀幕亮度 圖檔 標籤
G="/e/從零建置 Godot 賽車遊戲/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
timeout 60 "$G" --path . --rendering-method ${RM:-gl_compatibility} --resolution 1280x720 -w res://dev/t.tscn -- "$@" 2>&1 | grep -E "ERROR|SCRIPT" | grep -vE "net.gd|main.gd|oculus|JSON|OpenXR|autoload" | sort | uniq -c | head
