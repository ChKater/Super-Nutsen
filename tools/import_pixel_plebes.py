#!/usr/bin/env python3
"""Imports the purchased Pixel Plebes card set (Update003 FIX, 4x) into the project.

The artist ships this version only as a full sheet (plus a single file for the 7 of
diamonds). The cards are cut out of the sheet on the original 360x504 grid; no pixel is
changed. The licence (CC BY-ND 4.0) forbids distributing modified versions, so never
recolour, retouch or crop the cards any other way.

Usage: python3 tools/import_pixel_plebes.py <Plebes_SuperSECRET_FIX folder>
"""

import shutil
import sys
from pathlib import Path

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parent.parent
DEST = ROOT / "assets" / "third_party" / "pixel_plebes"

SHEET = "Plebes_Update003-FIX_4x_V1.png"
SEVEN_OF_DIAMONDS = "7_of_DIAMONDS/Plebes_SEVEN_FIX_4x.png"
TILE_W, TILE_H = 360, 504

# Rows in the sheet: Hearts, Diamonds, Spades, Clubs.
# Columns: A, K, Q, J, 2 .. 10, then back/joker/info.
SET_SUIT_ROW = {"Karo": 1, "Herz": 0, "Pik": 2, "Kreuz": 3}
GAME_SUITS = ["Karo", "Herz", "Pik", "Kreuz"]  # Card.Suit order
SET_COLUMN = {0: 9, 1: 10, 2: 11, 3: 12, 4: 3, 5: 2, 6: 1, 7: 0}  # Card.Rank (7 .. Ass) -> column
BACK_TILE = (0, 13)


def tile(sheet, row, column):
    left, top = column * TILE_W, row * TILE_H
    return sheet.crop((left, top, left + TILE_W, top + TILE_H))


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    base = Path(sys.argv[1])
    sheet = Image.open(base / SHEET).convert("RGBA")
    assert sheet.size == (14 * TILE_W, 4 * TILE_H), sheet.size
    DEST.mkdir(parents=True, exist_ok=True)
    for rank, column in SET_COLUMN.items():
        for suit_id, suit in enumerate(GAME_SUITS):
            tile(sheet, SET_SUIT_ROW[suit], column).save(DEST / f"card_{rank * 4 + suit_id:02d}.png")
    tile(sheet, *BACK_TILE).save(DEST / "card_back.png")

    # The artist's separate file for the 7 of diamonds must match the cut-out tile pixel for pixel.
    seven = base / SEVEN_OF_DIAMONDS
    cut = Image.open(DEST / "card_00.png").convert("RGBA")
    assert not ImageChops.difference(cut, Image.open(seven).convert("RGBA")).getbbox()
    shutil.copyfile(seven, DEST / "card_00.png")
    shutil.copyfile(base / "The Missing Pip.txt", DEST / "Update_Notes.txt")
    print("imported 32 cards and the card back to", DEST)


if __name__ == "__main__":
    main()
