# -*- coding: utf-8 -*-
"""把 pandoc 生成的 SVG 包图封面页改成普通 <img>。
部分阅读器（Apple Books 旧版、多看、部分 Android 阅读器）不渲染 cover.xhtml 里的
<svg><image/></svg>，表现为"封面不显示"。改用 <img> 兼容性最好。"""
import io
import os
import re
import sys
import zipfile


def fix(path: str) -> str:
    with zipfile.ZipFile(path) as z:
        items = [(i, z.read(i.filename)) for i in z.infolist()]

    changed = "no-cover"
    out_items = []
    for info, data in items:
        if info.filename.lower().endswith("cover.xhtml"):
            t = data.decode("utf-8")
            m = re.search(r'xlink:href="([^"]+)"', t)
            if m:
                src = m.group(1)
                new = re.sub(
                    r'<div id="cover-image">.*?</div>',
                    '<div id="cover-image"><img src="%s" alt="封面" '
                    'style="max-width:100%%;max-height:100%%;" /></div>' % src,
                    t,
                    flags=re.S,
                )
                data = new.encode("utf-8")
                changed = src
        out_items.append((info, data))

    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as out:
        for info, data in out_items:
            if info.filename == "mimetype":
                zi = zipfile.ZipInfo("mimetype")
                zi.compress_type = zipfile.ZIP_STORED
                out.writestr(zi, data)
            else:
                zi = zipfile.ZipInfo(info.filename, date_time=info.date_time)
                zi.compress_type = zipfile.ZIP_DEFLATED
                zi.external_attr = info.external_attr
                out.writestr(zi, data)
    with open(path, "wb") as f:
        f.write(buf.getvalue())
    return changed


if __name__ == "__main__":
    targets = sys.argv[1:]
    if not targets:
        base = os.path.join(os.path.dirname(os.path.abspath(__file__)), "output")
        targets = sorted(os.path.join(base, f) for f in os.listdir(base) if f.endswith(".epub"))
    for p in targets:
        print("%-22s %s" % (os.path.basename(p), fix(p)))
