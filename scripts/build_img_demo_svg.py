"""
Generate a 100% native vector animated SVG demonstrating the `sli img` CLI:
1) `sli img ./cyber-city.png 20% fill` (fades in wallpaper at safe 20% opacity)
2) `sli img 35%` (transitions wallpaper opacity to 35%)
3) `sli img off` (fades wallpaper back out cleanly)
Zero <foreignObject> tags for 100% GitHub Camo compatibility.
"""

import os
import xml.etree.ElementTree as ET

SVG_PATH = os.path.join(os.path.dirname(__file__), "..", "docs", "images", "sli-img-demo.svg")


def build_prompt_group(y_offset):
    # S-li Sunset Prompt: [SxiMao] > [S-li] > [-> (main)] > [heart 21:10] >
    return f"""  <g transform="translate(36, {y_offset})">
    <rect x="0" y="0" width="66" height="26" fill="#7b2cbf" />
    <text x="33" y="17" font-family="'JetBrains Mono', 'Cascadia Code', Consolas, monospace" font-size="12" font-weight="700" fill="#ffffff" text-anchor="middle">SxiMao</text>
    <rect x="66" y="0" width="12" height="26" fill="#d94676" />
    <polygon points="66,0 78,13 66,26" fill="#7b2cbf" />

    <rect x="78" y="0" width="48" height="26" fill="#d94676" />
    <text x="102" y="17" font-family="'JetBrains Mono', 'Cascadia Code', Consolas, monospace" font-size="12" font-weight="600" fill="#ffffff" text-anchor="middle">S-li</text>
    <rect x="126" y="0" width="12" height="26" fill="#f08a5d" />
    <polygon points="126,0 138,13 126,26" fill="#d94676" />

    <rect x="138" y="0" width="84" height="26" fill="#f08a5d" />
    <text x="180" y="17" font-family="'JetBrains Mono', 'Cascadia Code', Consolas, monospace" font-size="12" font-weight="600" fill="#ffffff" text-anchor="middle">→ (main)</text>
    <rect x="222" y="0" width="12" height="26" fill="#4385be" />
    <polygon points="222,0 234,13 222,26" fill="#f08a5d" />

    <rect x="234" y="0" width="76" height="26" fill="#4385be" />
    <text x="272" y="17" font-family="'JetBrains Mono', 'Cascadia Code', Consolas, monospace" font-size="12" font-weight="600" fill="#ffffff" text-anchor="middle">♡ 21:10</text>
    <polygon points="310,0 322,13 310,26" fill="#4385be" />
  </g>"""


def build_svg():
    w, h = 900, 460
    svg = f"""<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">
  <defs>
    <linearGradient id="winBg" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#131620" />
      <stop offset="100%" stop-color="#0d0f16" />
    </linearGradient>
    <linearGradient id="cyberSky" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#3a0ca3" />
      <stop offset="50%" stop-color="#f72585" />
      <stop offset="100%" stop-color="#4cc9f0" />
    </linearGradient>
    <linearGradient id="cyberSun" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#fee440" />
      <stop offset="100%" stop-color="#f72585" />
    </linearGradient>
    <clipPath id="termBodyClip">
      <rect x="12" y="48" width="{w - 24}" height="{h - 60}" rx="0" />
    </clipPath>
    <filter id="winShadow" x="-5%" y="-5%" width="110%" height="110%">
      <feDropShadow dx="0" dy="14" stdDeviation="20" flood-color="#000000" flood-opacity="0.55" />
    </filter>
    <style>
      .mono {{ font-family: 'JetBrains Mono', 'Cascadia Code', Consolas, monospace; }}
      .ui {{ font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Ubuntu, sans-serif; }}

      @keyframes bgOpacityAnim {{
        0%, 19%   {{ opacity: 0; }}
        24%, 49%  {{ opacity: 0.22; }}
        54%, 77%  {{ opacity: 0.38; }}
        83%, 100% {{ opacity: 0; }}
      }}
      @keyframes cmd1Anim {{
        0%, 4%    {{ opacity: 0; }}
        6%, 94%   {{ opacity: 1; }}
        97%, 100% {{ opacity: 0; }}
      }}
      @keyframes out1Anim {{
        0%, 18%   {{ opacity: 0; }}
        21%, 94%  {{ opacity: 1; }}
        97%, 100% {{ opacity: 0; }}
      }}
      @keyframes row2Anim {{
        0%, 44%   {{ opacity: 0; }}
        47%, 94%  {{ opacity: 1; }}
        97%, 100% {{ opacity: 0; }}
      }}
      @keyframes out2Anim {{
        0%, 50%   {{ opacity: 0; }}
        53%, 94%  {{ opacity: 1; }}
        97%, 100% {{ opacity: 0; }}
      }}
      @keyframes row3Anim {{
        0%, 72%   {{ opacity: 0; }}
        75%, 94%  {{ opacity: 1; }}
        97%, 100% {{ opacity: 0; }}
      }}
      @keyframes out3Anim {{
        0%, 79%   {{ opacity: 0; }}
        82%, 94%  {{ opacity: 1; }}
        97%, 100% {{ opacity: 0; }}
      }}
      @keyframes badgeOffAnim {{
        0%, 20%, 82%, 100% {{ opacity: 1; }}
        22%, 80%           {{ opacity: 0; }}
      }}
      @keyframes badge20Anim {{
        0%, 20%, 52%, 100% {{ opacity: 0; }}
        22%, 50%           {{ opacity: 1; }}
      }}
      @keyframes badge35Anim {{
        0%, 50%, 82%, 100% {{ opacity: 0; }}
        52%, 80%           {{ opacity: 1; }}
      }}
      @keyframes cursorBlink {{
        0%, 49%  {{ opacity: 0.9; }}
        50%, 100% {{ opacity: 0.1; }}
      }}

      .anim-bg      {{ animation: bgOpacityAnim 12s infinite ease-in-out; }}
      .anim-cmd1    {{ animation: cmd1Anim 12s infinite; }}
      .anim-out1    {{ animation: out1Anim 12s infinite; }}
      .anim-row2    {{ animation: row2Anim 12s infinite; }}
      .anim-out2    {{ animation: out2Anim 12s infinite; }}
      .anim-row3    {{ animation: row3Anim 12s infinite; }}
      .anim-out3    {{ animation: out3Anim 12s infinite; }}
      .badge-off    {{ animation: badgeOffAnim 12s infinite; }}
      .badge-20     {{ animation: badge20Anim 12s infinite; }}
      .badge-35     {{ animation: badge35Anim 12s infinite; }}
      .cursor       {{ animation: cursorBlink 1s infinite; }}
    </style>
  </defs>

  <!-- Terminal Window -->
  <rect x="12" y="12" width="{w - 24}" height="{h - 24}" rx="14" fill="url(#winBg)" stroke="#262b3d" stroke-width="1.5" filter="url(#winShadow)" />

  <!-- Animated Vector Wallpaper Layer (Fill Stretch Mode) -->
  <g clip-path="url(#termBodyClip)" class="anim-bg">
    <rect x="12" y="48" width="{w - 24}" height="{h - 60}" fill="url(#cyberSky)" />
    <circle cx="670" cy="210" r="95" fill="url(#cyberSun)" />
    <!-- Retro Horizon Grid & Mountains -->
    <polygon points="12,370 160,250 310,330 480,220 650,315 790,235 888,330 888,448 12,448" fill="#10002b" />
    <polygon points="12,400 220,310 420,375 610,295 888,385 888,448 12,448" fill="#240046" />
    <!-- Subtle Skyline Silhouettes -->
    <rect x="85" y="290" width="38" height="158" fill="#190836" />
    <rect x="132" y="255" width="46" height="193" fill="#14052b" />
    <rect x="740" y="265" width="44" height="183" fill="#14052b" />
    <rect x="794" y="295" width="36" height="153" fill="#190836" />
  </g>

  <!-- Header Bar -->
  <rect x="12" y="12" width="{w - 24}" height="36" rx="14" fill="#191c28" />
  <rect x="12" y="34" width="{w - 24}" height="14" fill="#191c28" />
  <line x1="12" y1="48" x2="{w - 12}" y2="48" stroke="#262b3d" stroke-width="1" />
  <circle cx="36" cy="30" r="5.5" fill="#ff5f56" />
  <circle cx="54" cy="30" r="5.5" fill="#ffbd2e" />
  <circle cx="72" cy="30" r="5.5" fill="#27c93f" />
  <text x="{w / 2}" y="34" class="ui" font-size="12" font-weight="600" fill="#7d87a1" text-anchor="middle">Windows Terminal — sli img Demo (Live Hot-Reload)</text>

  <!-- Live Status Badges -->
  <g class="badge-off">
    <rect x="752" y="20" width="118" height="20" rx="6" fill="#232838" stroke="#363d54" stroke-width="1" />
    <text x="811" y="34" class="mono" font-size="10.5" font-weight="700" fill="#8b949e" text-anchor="middle">BG: OFF</text>
  </g>
  <g class="badge-20">
    <rect x="752" y="20" width="118" height="20" rx="6" fill="#1e3a2f" stroke="#50fa7b" stroke-width="1" />
    <text x="811" y="34" class="mono" font-size="10.5" font-weight="700" fill="#50fa7b" text-anchor="middle">BG: 20% • FILL</text>
  </g>
  <g class="badge-35">
    <rect x="752" y="20" width="118" height="20" rx="6" fill="#1e324a" stroke="#8be9fd" stroke-width="1" />
    <text x="811" y="34" class="mono" font-size="10.5" font-weight="700" fill="#8be9fd" text-anchor="middle">BG: 35% • FILL</text>
  </g>

  <!-- Row 1: sli img ./cyber-city.png 20% fill -->
{build_prompt_group(78)}
  <text x="370" y="95" class="mono anim-cmd1" font-size="13.5" font-weight="600" fill="#f8f8f2">sli img ./cyber-city.png 20% fill</text>
  <text x="36" y="130" class="mono anim-out1" font-size="12.5" fill="#50fa7b">✓ Applied: cyber-city.png (opacity: 20%, fit: fill)</text>

  <!-- Row 2: sli img 35% -->
  <g class="anim-row2">
{build_prompt_group(168)}
    <text x="370" y="185" class="mono" font-size="13.5" font-weight="600" fill="#8be9fd">sli img 35%</text>
  </g>
  <text x="36" y="220" class="mono anim-out2" font-size="12.5" fill="#50fa7b">✓ Opacity updated: 35%</text>

  <!-- Row 3: sli img off -->
  <g class="anim-row3">
{build_prompt_group(258)}
    <text x="370" y="275" class="mono" font-size="13.5" font-weight="600" fill="#ffb86c">sli img off</text>
  </g>
  <text x="36" y="310" class="mono anim-out3" font-size="12.5" fill="#50fa7b">✓ Background image removed</text>

  <!-- Row 4: Ready Prompt with Blinking Cursor -->
{build_prompt_group(352)}
  <rect x="370" y="356" width="8" height="18" rx="1" fill="#ffffff" class="cursor" />
</svg>
"""
    with open(SVG_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write(svg)

    tree = ET.parse(SVG_PATH)
    root = tree.getroot()
    has_foreign = len(root.findall(".//{http://www.w3.org/2000/svg}foreignObject")) > 0
    print(f"SVG generated: {SVG_PATH} ({os.path.getsize(SVG_PATH)} bytes), foreignObject={has_foreign}")


if __name__ == "__main__":
    build_svg()
