"""Writes Cana's logo SVGs. Render them with scripts/render-icons.sh."""
import pathlib

OUT = pathlib.Path(__file__).parent

HEART = ("M 0,0.9 C -0.15,0.75 -1,0.2 -1,-0.3 C -1,-0.75 -0.55,-1.0 -0.25,-0.85 "
         "C -0.12,-0.78 -0.04,-0.68 0,-0.58 C 0.04,-0.68 0.12,-0.78 0.25,-0.85 "
         "C 0.55,-1.0 1,-0.75 1,-0.3 C 1,0.2 0.15,0.75 0,0.9 Z")
STEM = "M 0.9,0.86 C 0.98,0.62 1.05,0.45 1.14,0.3"
LEAF_R = "M 1.14,0.3 C 1.18,-0.08 1.42,-0.36 1.78,-0.44 C 1.8,-0.06 1.56,0.22 1.14,0.3 Z"
LEAF_L = "M 1.0,0.56 C 1.3,0.44 1.62,0.52 1.84,0.74 C 1.58,0.9 1.24,0.84 1.0,0.56 Z"


def mark(teal_a, teal_b, heart_a, heart_b, leaf, crescent_cut_fill, uid):
    """The crescent, heart and sprout, drawn on a 1024 canvas."""
    return f"""
  <defs>
    <linearGradient id="teal{uid}" x1="0" y1="1" x2="1" y2="0">
      <stop offset="0" stop-color="{teal_a}"/><stop offset="1" stop-color="{teal_b}"/>
    </linearGradient>
    <linearGradient id="heart{uid}" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="{heart_a}"/><stop offset="1" stop-color="{heart_b}"/>
    </linearGradient>
    <mask id="crescent{uid}">
      <rect width="1024" height="1024" fill="black"/>
      <circle cx="488" cy="528" r="336" fill="white"/>
      <circle cx="580" cy="462" r="286" fill="black"/>
    </mask>
  </defs>
  <rect width="1024" height="1024" fill="url(#teal{uid})" mask="url(#crescent{uid})"/>
  <g transform="translate(528 604) scale(126)">
    <g transform="translate(0.9 1.18) scale(1.3) translate(-0.9 -0.86)">
      <path d="{STEM}" fill="none" stroke="{leaf}" stroke-width="0.08" stroke-linecap="round"/>
      <path d="{LEAF_R}" fill="{leaf}"/>
      <path d="{LEAF_L}" fill="{leaf}" opacity="0.85"/>
    </g>
    <path d="{HEART}" fill="url(#heart{uid})"/>
  </g>"""


def background(a, b, uid):
    return f"""
  <defs>
    <linearGradient id="bg{uid}" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/>
    </linearGradient>
  </defs>
  <rect width="1024" height="1024" fill="url(#bg{uid})"/>"""


def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{body}\n</svg>\n'


TEAL = ("#1F8F8C", "#4FD1C5")
HEART_C = ("#FF8A7A", "#E5545E")
LEAF = "#9BE7DC"

# iOS / watchOS light: full-bleed square (the system applies the mask).
(OUT / "cana-icon.svg").write_text(svg(background("#173564", "#0B1A36", "a") + mark(*TEAL, *HEART_C, LEAF, None, "a")))
# iOS dark appearance.
(OUT / "cana-icon-dark.svg").write_text(svg(background("#0C1426", "#05080F", "b") + mark(*TEAL, *HEART_C, LEAF, None, "b")))
# iOS tinted appearance: grayscale on black, the system adds the tint.
(OUT / "cana-icon-tinted.svg").write_text(svg('<rect width="1024" height="1024" fill="#000"/>' + mark("#8A8A8A", "#FFFFFF", "#FFFFFF", "#D0D0D0", "#BDBDBD", None, "c")))
# Mark alone on transparent background (for docs and the README).
(OUT / "cana-mark.svg").write_text(svg(mark(*TEAL, *HEART_C, LEAF, None, "d")))
# macOS: rounded square on the standard 1024 grid (824pt body, drop shadow).
mac = f"""
  <defs>
    <linearGradient id="bgm" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#173564"/><stop offset="1" stop-color="#0B1A36"/>
    </linearGradient>
    <filter id="shadow" x="-10%" y="-10%" width="120%" height="125%">
      <feDropShadow dx="0" dy="12" stdDeviation="14" flood-color="#000" flood-opacity="0.35"/>
    </filter>
    <clipPath id="clipm"><rect x="100" y="100" width="824" height="824" rx="185"/></clipPath>
  </defs>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="url(#bgm)" filter="url(#shadow)"/>
  <g clip-path="url(#clipm)">
    <g transform="translate(100 100) scale(0.8047)">{mark(*TEAL, *HEART_C, LEAF, None, "m")}
    </g>
  </g>"""
(OUT / "cana-icon-mac.svg").write_text(svg(mac))
# iMessage app: 4:3, full bleed (Messages rounds the corners). The mark fills the height
# and is centered.
imessage = (
    '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="768" viewBox="0 0 1024 768">'
    '<defs><linearGradient id="bgi" x1="0" y1="0" x2="1" y2="1">'
    '<stop offset="0" stop-color="#173564"/><stop offset="1" stop-color="#0B1A36"/>'
    '</linearGradient></defs><rect width="1024" height="768" fill="url(#bgi)"/>'
    f'<g transform="translate(128 0) scale(0.75)">{mark(*TEAL, *HEART_C, LEAF, None, "i")}</g>\n</svg>\n'
)
(OUT / "cana-imessage.svg").write_text(imessage)
print("ok")
