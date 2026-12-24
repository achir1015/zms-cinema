#!/bin/bash
# 用法：dev/run.sh 名稱 參數…  → 執行主程式並截圖 ../build/shots/名稱.png
G="/e/從零建置 Godot 賽車遊戲/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
n=$1; shift; mkdir -p ../build/shots
timeout ${T:-55} "$G" --path . --rendering-method gl_compatibility --resolution 1600x900 -w -- --test ${SRV:---no-server} "--shot=E:/Meta Quest Pro雙影廳3D電影院/build/shots/$n.png" "$@" > ../build/shots/$n.log 2>&1
echo "== $n"; grep -vE "oculus|get_file_as_string|Parse JSON|parse_string|OpenXR|^Godot|^OpenGL|^$|PowerPoint" ../build/shots/$n.log | sort | uniq -c | sort -rn | head -${L:-14}
