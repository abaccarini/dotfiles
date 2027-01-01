# Loads claude-logo.ttf into kitty, so it doesn't have to be installed, and has kitty use it for
# the characters it contains. kitty runs this whenever it reads kitty.conf.
import os

from kitty.fast_data_types import add_font_file

add_font_file(os.path.join(os.path.dirname(os.path.abspath(__file__)), "claude-logo.ttf"))
print("symbol_map U+FC000-U+FC050 Claude Logo")
