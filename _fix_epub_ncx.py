# -*- coding: utf-8 -*-
"""修 EPUB 的 toc.ncx 里 dtb:depth（pandoc 固定写 1，与实际目录层级不符，
部分阅读器会因此把目录压平、定位错乱）。只改这一个数字，其余字节原样保留。"""
import io
import os
import re
import sys
import zipfile


def nav_depth(ncx: str) -> int:
    d = mx = 0
    for tok in re.finditer(r"<navPoint\b|</navPoint>", ncx):
        if tok.group(0).startswith("<navPoint"):
            d += 1
            mx = max(mx, d)
        else:
            d -= 1
    return mx or 1


def fix(path: str) -> tuple[int, int]:
    with zipfile.ZipFile(path) as z:
        items = [(i, z.read(i.filename)) for i in z.infolist()]
    total = maxd = 0
    out_items = []
    for info, data in items:
        if info.filename.lower().endswith(".ncx"):
            t = data.decode("utf-8")
            total = len(re.findall(r"<navPoint\b", t))
            maxd = nav_depth(t)
            new = re.sub(r'(name="dtb:depth" content=")\d+(")', r"\g<1>%d\g<2>" % maxd, t, count=1)
            data = new.encode("utf-8")
        out_items.append((info, data))
    items = out_items

    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as out:
        for info, data in items:
            # mimetype 必须第一项且不压缩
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
    return total, maxd


if __name__ == "__main__":
    targets = sys.argv[1:]
    if not targets:
        base = os.path.join(os.path.dirname(os.path.abspath(__file__)), "output")
        targets = sorted(os.path.join(base, f) for f in os.listdir(base) if f.endswith(".epub"))
    for p in targets:
        n, d = fix(p)
        print("%-22s navPoint=%-5d dtb:depth=%d" % (os.path.basename(p), n, d))
