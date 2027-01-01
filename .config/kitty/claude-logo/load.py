# Loads the font with the Claude logo into kitty, so it doesn't have to be installed, and has
# kitty use it for the logo's characters. kitty runs this whenever it reads kitty.conf.
from pathlib import Path

from kitty.fast_data_types import add_font_file

for font in Path(__file__).resolve().parent.glob("*.ttf"):
    add_font_file(str(font))
    print(f"symbol_map U+FC000-U+FC0FF {font.stem}")
