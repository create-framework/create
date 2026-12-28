# create.files

Files: a program's own files. Loading and saving text (`load_text`, `save_text`), folders (`list_folder`, `make_folder`, `path_exists`), a folder of the player's own for saves and settings (`save_path`), a new number for each file saved (`numbered_path`), and `source_path`, which resolves a path against the calling source file as Create's loaders do.

## Functions

| Function | Description |
|---|---|
| [`source_path`](source_path.md) | `relative`, resolved against the directory of the calling source file; an absolute path is returned as it is. |
| [`load_text`](load_text.md) | Load a text file whole, such as a word list or a level written as text. |
| [`save_text`](save_text.md) | Save `text` to a file, replacing anything there. |
| [`path_exists`](path_exists.md) | Whether there is a file or a folder at `path`. |
| [`list_folder`](list_folder.md) | The full paths of everything in a folder, in natural order. |
| [`make_folder`](make_folder.md) | Create a folder, and any folders on the way to it. |
| [`save_path`](save_path.md) | Where to keep a save file or settings: `file`, in a folder of the player's own that is named after `game`. |
| [`numbered_path`](numbered_path.md) | `path` with the next number added before its extension, so that a save to it doesn't replace an earlier one. |
