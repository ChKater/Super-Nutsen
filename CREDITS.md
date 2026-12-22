# Credits

The start menu offers two card sets: Pixel Plebes (default) and, with the "Classic cards" switch,
the Kenney playing cards.

## Card art: Pixel Plebes Digital Card Deck

- **Creator:** Greebles (Devlyn JD, 2018)
- **Source:** https://greebles.itch.io/pixel-plebes
- **License:** Creative Commons Attribution-NoDerivatives 4.0 International (CC BY-ND 4.0),
  https://creativecommons.org/licenses/by-nd/4.0/
- **Files:** [assets/third_party/pixel_plebes/](assets/third_party/pixel_plebes/) (version "Update003 FIX", 4x)
- **Changes:** none to the artwork. The artist only ships this version as a full sheet, so the cards
  are cut out of that sheet on its original grid (`tools/import_pixel_plebes.py`); the pixels are
  identical. The 7 of diamonds is the artist's own corrected single file. The images are not
  recoloured, retouched or otherwise edited, and are only scaled when displayed.

This card art is **not** covered by any license of this project. Its license terms stay as above,
and the artist asks for credit in any commercial release. The game shows this credit on the table screen
while these cards are in use.

## Card art: Kenney playing cards (classic)

- **Creator:** [Kenney](https://kenney.nl/assets/boardgame-pack)
- **License:** Creative Commons Zero (CC0 1.0), no attribution required but gladly given,
  https://creativecommons.org/publicdomain/zero/1.0/
- **Obtained from:** the example assets of [card-framework](https://github.com/chun92/card-framework)
  (`example1/assets/images/cards/`), whose README names Kenney as the source under CC0.
- **Files:** [assets/third_party/kenney_cards/](assets/third_party/kenney_cards/), the 32 Skat cards
  renamed to `card_<id>.png` (the game's card id, see `shared/cards/card.gd`). The images are unchanged.

## Fonts

- **Jersey 15**, SIL Open Font License 1.1: [assets/fonts/jersey15/](assets/fonts/jersey15/)
- **Press Start 2P**, SIL Open Font License 1.1: [assets/fonts/pressstart/](assets/fonts/pressstart/)

## Engine

Made with the [Godot Engine](https://godotengine.org) (MIT License).
