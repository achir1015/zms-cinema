#!/bin/bash
# 兩廳各四視角合成一張：dev/look.sh 標籤 室內燈 銀幕亮度 [影片圖]
cd "$(dirname "$0")/.."; P="${4:-E:/Meta Quest Pro雙影廳3D電影院/zms-cinema/assets/tex/city_night.jpg}"
for h in ${HALLS:-vip imax}; do dev/shot.sh $h $2 $3 "$P" $1 & done; wait
python - $1 ${HALLS:-vip imax} <<'P'
import sys
from PIL import Image
for h in sys.argv[2:]:
    o=Image.new('RGB',(1920,1080))
    for i in range(4): o.paste(Image.open(f'../build/shots/{h}_{sys.argv[1]}_{i}.jpg').resize((960,540)),((i%2)*960,(i//2)*540))
    o.save(f'../build/shots/sheet_{h}.jpg',quality=88)
P
