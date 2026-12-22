#!/usr/bin/env python3
"""Build the staff folder: one self-contained index.html plus the launcher."""
import base64
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parent
SRC = ROOT / "src"
DIST = ROOT / "dist" / "M.Shaban"

FONTS = [("Cairo-Regular.ttf", 400), ("Cairo-SemiBold.ttf", 700)]


def font_css():
    out = []
    for name, weight in FONTS:
        raw = (ROOT / "fonts" / name).read_bytes()
        b64 = base64.b64encode(raw).decode("ascii")
        out.append(
            "@font-face{font-family:'CairoX';font-style:normal;font-weight:%d;"
            "font-display:swap;src:url(data:font/ttf;base64,%s) format('truetype')}" % (weight, b64)
        )
    return "\n".join(out)


def main():
    parts = {
        "__FONTS__": font_css(),
        "__CSS__": (SRC / "app.css").read_text(encoding="utf-8"),
        "__I18N__": (SRC / "i18n.js").read_text(encoding="utf-8"),
        "__CORE__": (SRC / "core.js").read_text(encoding="utf-8"),
        "__ACTIONS__": (SRC / "actions.js").read_text(encoding="utf-8"),
        "__UI__": (SRC / "ui.js").read_text(encoding="utf-8"),
    }
    html = (SRC / "index.html").read_text(encoding="utf-8")
    for token, text in parts.items():
        if token not in html:
            raise SystemExit("template is missing " + token)
        html = html.replace(token, text)

    DIST.mkdir(parents=True, exist_ok=True)
    (DIST / "index.html").write_text(html, encoding="utf-8")
    for extra in ("M.Shaban.cmd", "README.txt"):
        src = ROOT / "packaging" / extra
        if src.exists():
            shutil.copy2(src, DIST / extra)
    print("built %s (%d KB)" % (DIST / "index.html", (DIST / "index.html").stat().st_size // 1024))


if __name__ == "__main__":
    main()
