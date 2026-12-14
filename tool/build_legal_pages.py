"""Builds hosting/{privacy,terms,child-safety}.html from lib/data/legal_text.dart.

Run after editing the legal text:  python3 tool/build_legal_pages.py
"""
import html
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = (ROOT / "lib/data/legal_text.dart").read_text()
INFO = (ROOT / "lib/data/app_info.dart").read_text()
EMAIL = re.search(r'supportEmail = "([^"]+)"', INFO).group(1)
UPDATED = re.search(r"updated = '([^']+)'", SRC).group(1)
LIT = re.compile(r"'((?:[^'\\]|\\.)*)'|\"((?:[^\"\\]|\\.)*)\"")


def unescape(s):
    s = s.replace("${AppInfo.supportEmail}", EMAIL)
    return s.replace("\\n", "\n").replace("\\'", "'").replace('\\"', '"')


def sections(name):
    block = re.search(r"List<LegalSection> %s = \[(.*?)\n  \];" % name, SRC, re.S).group(1)
    out = []
    for sec in re.findall(r"LegalSection\((.*?)\),\n", block + "\n", re.S):
        parts = [unescape(a or b) for a, b in LIT.findall(sec)]
        out.append((parts[0], "".join(parts[1:])))
    return out


def body_html(text):
    esc = html.escape(text).replace(html.escape(EMAIL), f'<a href="mailto:{EMAIL}">{EMAIL}</a>')
    return "<p>" + esc.replace("\n", "<br>") + "</p>"


PAGE = """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{title} · SparkMate</title>
  <link rel="icon" href="/icon.png">
  <link rel="stylesheet" href="/legal.css">
</head>
<body>
  <main>
    <a class="home" href="/"><img src="/icon.png" alt="">SparkMate</a>
    <h1>{title}</h1>
    <p class="updated">{updated}</p>
{content}
    <footer><a href="/privacy">Privacy</a> · <a href="/terms">Terms</a> · <a href="/child-safety">Child safety</a> · <a href="/delete-account">Delete account</a></footer>
  </main>
</body>
</html>
"""

for name, title, out in [
    ("privacy", "Privacy Policy", "privacy.html"),
    ("terms", "Terms & Conditions", "terms.html"),
    ("childSafety", "Child Safety Standards", "child-safety.html"),
]:
    content = "\n".join(f"    <h2>{html.escape(t)}</h2>\n    {body_html(b)}" for t, b in sections(name))
    (ROOT / "hosting" / out).write_text(PAGE.format(title=html.escape(title), updated=UPDATED, content=content))
    print("wrote hosting/" + out)
