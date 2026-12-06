"""Files: a program's own files. Loading and saving text (`load_text`,
`save_text`), folders (`list_folder`, `make_folder`, `path_exists`), and
`source_path`, which resolves a path against the calling source file as
Create's loaders do.
"""
from .path import source_path
from .text import load_text, save_text
from .folders import path_exists, list_folder, make_folder
