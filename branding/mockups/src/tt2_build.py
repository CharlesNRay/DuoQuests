import re, json, base64, io, os, sys
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__))  # branding/mockups/src: template + class data; run: py -3 tt2_build.py
t = open(os.path.join(here, 'tt2_template.html'), encoding='utf-8').read().replace('/*CLASSES*/', open(os.path.join(here, 'tt2_classes.js'), encoding='utf-8').read())
root = r'C:\Users\Nelson\Documents\GitHub\DuoQuests\branding\icons'
ids = sorted(set(re.findall(r'ic: "(\w+)"', t)) | {w for w in re.findall(r'"([A-Z]\w+)"', t) if any(os.path.exists(os.path.join(root, d, w + '.png')) for d in ('skills', 'passives', 'statuses'))})
icons, missing = {}, []
for i in ids:
    for sub in ('skills', 'passives', 'statuses'):
        f = os.path.join(root, sub, i + '.png')
        if os.path.exists(f):
            im = Image.open(f).convert('RGBA').resize((72, 72), Image.LANCZOS)
            b = io.BytesIO(); im.save(b, 'PNG', optimize=True)
            icons[i] = 'data:image/png;base64,' + base64.b64encode(b.getvalue()).decode()
            break
    else:
        missing.append(i)
out = t.replace('/*ICONS*/', json.dumps(icons))
open(r'C:\Users\Nelson\Documents\GitHub\DuoQuests\branding\mockups\talent_tree_v2.html', 'w', encoding='utf-8').write(out)
print(len(icons), 'icons, missing:', missing, 'bytes', len(out))
