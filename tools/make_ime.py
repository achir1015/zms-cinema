"""輸入法資料：倉頡字碼（rime-cangjie，LGPL-3.0）、詞庫、拼音對照。輸出 assets/data/{ime,cangjie,pinyin}.json"""
import json, sys
sys.stdout.reconfigure(encoding='utf8')
src = open(r'E:\倉頡輸入與教學\zms-cangjie\assets\data\cjdata.js', encoding='utf8').read()
d = json.loads(src[src.index('window.CJ_DATA') + len('window.CJ_DATA ='):].strip().rstrip(';'))
freq = {c: i for i, c in enumerate(d['freq'])}
ime = json.load(open('assets/data/ime.json', encoding='utf8'))
ok = set(''.join(ime['syl'].values())) | set(freq)
out = {}
for l in d['codes'].split('\n'):
    if '\t' not in l:
        continue
    c, z = l.split('\t')
    z = [x for x in z if x in ok]
    if z:
        out[c] = ''.join(sorted(z, key=lambda x: freq.get(x, 9e9)))
read = {}
for sy, cs in ime['syl'].items():
    for i, ch in enumerate(cs):
        if ch not in read or i < read[ch][0]:
            read[ch] = (i, sy)
words = [w for w in d['words'].split() if 2 <= len(w) <= 4 and all(c in read for c in w)]
movie = '電影 影片 動畫 紀錄片 太空 宇宙 地球 月球 火星 黑洞 海洋 海底 鯨魚 鯊魚 恐龍 森林 城市 台灣 日本 風景 瀑布 火山 極光 滑雪 飛行 飛機 賽車 雲霄飛車 立體 左右 上下 全景 科學 自然 動物 鳥類 兔子 機器人 太空人 太空梭 太空站 演唱會 音樂 舞蹈 歷史 古蹟 建築 博物館 水族館 美國 歐洲 阿波羅 哈伯 韋伯 旅行 潛水 珊瑚 冰川 沙漠 夜景 煙火 謝謝 你好 大家好 晚安 好看 請問 座位 幾點 開演'.split()
seen, ph = set(), []
for w in movie:
    if all(c in read for c in w) and w not in seen:
        ph.append([w, ' '.join(read[c][1] for c in w), 200]); seen.add(w)
for i, w in enumerate(words):
    if w not in seen:
        ph.append([w, ' '.join(read[c][1] for c in w), max(5, 100 - i // 60)]); seen.add(w)
for p in ime['ph']:
    if p[0] not in seen:
        ph.append(p); seen.add(p[0])
ime['ph'] = ph
# 注音 → 漢語拼音
I = dict(zip('ㄅㄆㄇㄈㄉㄊㄋㄌㄍㄎㄏㄐㄑㄒㄓㄔㄕㄖㄗㄘㄙ', 'b p m f d t n l g k h j q x zh ch sh r z c s'.split()))
F = {'': '', 'ㄚ': 'a', 'ㄛ': 'o', 'ㄜ': 'e', 'ㄝ': 'e', 'ㄞ': 'ai', 'ㄟ': 'ei', 'ㄠ': 'ao', 'ㄡ': 'ou', 'ㄢ': 'an', 'ㄣ': 'en', 'ㄤ': 'ang', 'ㄥ': 'eng', 'ㄦ': 'er',
     'ㄧ': 'i', 'ㄧㄚ': 'ia', 'ㄧㄛ': 'io', 'ㄧㄝ': 'ie', 'ㄧㄞ': 'iai', 'ㄧㄠ': 'iao', 'ㄧㄡ': 'iu', 'ㄧㄢ': 'ian', 'ㄧㄣ': 'in', 'ㄧㄤ': 'iang', 'ㄧㄥ': 'ing',
     'ㄨ': 'u', 'ㄨㄚ': 'ua', 'ㄨㄛ': 'uo', 'ㄨㄞ': 'uai', 'ㄨㄟ': 'ui', 'ㄨㄢ': 'uan', 'ㄨㄣ': 'un', 'ㄨㄤ': 'uang', 'ㄨㄥ': 'ong', 'ㄩ': 'v', 'ㄩㄝ': 've', 'ㄩㄢ': 'van', 'ㄩㄣ': 'vn', 'ㄩㄥ': 'iong'}
Z = {'i': 'yi', 'ia': 'ya', 'io': 'yo', 'ie': 'ye', 'iai': 'yai', 'iao': 'yao', 'iu': 'you', 'ian': 'yan', 'in': 'yin', 'iang': 'yang', 'ing': 'ying', 'u': 'wu', 'ua': 'wa', 'uo': 'wo', 'uai': 'wai', 'ui': 'wei',
     'uan': 'wan', 'un': 'wen', 'uang': 'wang', 'ong': 'weng', 'v': 'yu', 've': 'yue', 'van': 'yuan', 'vn': 'yun', 'iong': 'yong'}
py = {}
for s in ime['syl']:
    i, f = (I[s[0]], s[1:]) if s[0] in I else ('', s)
    if f not in F:
        print('略過', s); continue
    f = F[f]
    if i in ('zh', 'ch', 'sh', 'r', 'z', 'c', 's') and f == '': p = i + 'i'
    elif i == '': p = Z.get(f, f)
    elif i in 'jqx': p = i + f.replace('v', 'u')
    else: p = i + f
    py[p] = s
json.dump(ime, open('assets/data/ime.json', 'w', encoding='utf8'), ensure_ascii=False, separators=(',', ':'))
json.dump(out, open('assets/data/cangjie.json', 'w', encoding='utf8'), ensure_ascii=False, separators=(',', ':'))
json.dump(py, open('assets/data/pinyin.json', 'w', encoding='utf8'), ensure_ascii=False, separators=(',', ':'))
print(len(out), '碼', len(ph), '詞', len(py), '拼音', out.get('onf'), py.get('dian'), py.get('lv'), py.get('zhi'))
