# SeiSeiSeis!

Turn-based sabotage game with cards and three dice, for three seats: 1 player against two bots,
or 2–3 people sharing one screen (hot seat), with bots in the empty seats.
Made with Godot 4.7, played in the browser.

**Play it on itch.io:** https://mikitahancharou.itch.io/seiseiseis

## Goal

Be the first to have all three dice on 6.

## How it plays

- Everyone starts with three dice on 3 and three cards. Three cards lie face up: the market.
- Each turn you have 2 actions, or 3 while you have a locked 6. An action is taking a market card or playing a card from your hand.
- A die on 6 is locked. Only effect cards can change it.
- Cards raise your dice, lower a rival's dice, or roll the demonic die (−3 to +3).

Full rules: RULES button in the game.

## Controls

Drag a card onto a glowing target, or click the card and then the target. Click a market card to take it. Right-click or Esc cancels.

With 2–3 players, choose the number on the title screen. Between turns the table hides every hand until the next player presses SHOW MY HAND.

## Run from source

Open `666-godot/` in Godot 4.7.2 and press F5.

- Tests: `godot --headless --path 666-godot res://tests/run_tests.tscn`
- Web build: export preset `Web` (single-threaded, so it runs on itch.io without extra headers) into `666-godot/build/web/`.
- Upload to itch.io with [butler](https://itch.io/docs/butler/): `butler push 666-godot/build/web mikitahancharou/seiseiseis:web`

## Art and sound

Everything you see and hear comes from free third-party assets: Kenney, Poly Haven, game-icons.net and Google Fonts. No art or sound in the game was generated with AI.

- `CREDITS.md`: source and license of every asset, sound and font.
- `666-godot/art/README.md`: which file is which, for replacing assets with our own drawings.

## Other files

- `builds/SeiSeiSeis.apk`: Android build of the first prototype, before the art and sound pass.
- `666-reglas.html`, `666-cartas.html`: rules and print-and-play cards of the tabletop version.
- `design/`: rules drafts, analysis and a simulator.
- `index.html`, `img/`, `actividad_componentes_arte.md`: earlier art and component work, in Spanish.
