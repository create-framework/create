"""Files: a program's own files. Loading and saving text (`load_text`,
`save_text`), folders (`list_folder`, `make_folder`, `path_exists`), a
folder of the player's own for saves and settings (`save_path`), a new
number for each file saved (`numbered_path`), and `source_path`, which resolves a path against the calling source file as
Create's loaders do.
"""
from .path import source_path
from .text import load_text, save_text
from .folders import path_exists, list_folder, make_folder
from .save_path import save_path
from .numbered_path import numbered_path
