# art/

Every file here is named by its role in the game. To replace an asset with a hand-drawn
one, save the drawing under the same name and size ratio; no code changes are needed.
Sources and licenses of the current files: `../../CREDITS.md`.

Drawings are tinted in the engine, so draw them **white on a transparent background**
unless the note below says otherwise.

| File | What it is | Shown at | Notes |
|---|---|---|---|
| `table/summoning_circle.png` | Circle in the middle of the table | 540 × 540 | White lines, tinted red, slowly rotates |
| `table/table_lit.jpg` | Table surface with the lamp light | 1280 × 720 (made at 1920 × 1080) | Full color. Baked from `table.jpg` and `fx/spot.png` by `tools/bake_table.py`; `table.jpg` itself is not exported |
| `icons/portrait_0.png` | You | 34 × 34 | Tinted yellow |
| `icons/portrait_1.png` | First bot | 34 × 34 | Tinted purple |
| `icons/portrait_2.png` | Second bot | 34 × 34 | Tinted red |
| `icons/sigil.png` | Logo sigil: card back (drawn turned point up), title, win screen | up to 150 × 150 | Tinted red |
| `icons/demon_horns.png` | Horns above the demonic die | 48 × 48 | Tinted red |
| `icons/card_*.png` | Card icons (basic, smash, shield, gamble, reroll, pact) | 56 × 56 | Tinted by card type |
| `dice/demon_blank.png` | Body of the demonic die | 70 × 70 | Drawn twice: red outline, dark body |
| `dice/white_N.png`, `dice/red_N.png` | Player dice, red = locked 6 | 64–72 | Full color |
| `ui/frame_*.png` | 9-slice frames (Kenney) | stretched | Keep the corner size (10 or 20 px) |
| `fx/*.png` | Lights and sparks | various | White, drawn additively |
| `sfx/*.ogg` | Sound effects | — | `_1`, `_2`, … are variants picked at random; volumes in `scripts/sfx.gd` |

Fonts are MSDF and their glyphs are pre-rendered at import (the `preload` list in each
`fonts/*.import`), so the browser never builds a glyph while you play. A new character in
a text needs to be added to that list, or it is built on first use and the frame stutters.

Portraits are square icons for now. A bigger portrait needs a layout change in
`scripts/main.gd` (`_build_panel`).
