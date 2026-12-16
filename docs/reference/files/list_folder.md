# list_folder

```mojo
def list_folder(path: String) raises -> List[String]
```

The full paths of everything in a folder, in natural order.

```mojo
# In `__init__`, building the `levels` field:
var levels = List[Table]()
for path in list_folder("levels"):
    if path.endswith(".csv"):
        levels.append(Table.load(path))
```

Each path is the folder's path joined to the name, so it goes straight
into a loader. Numbers in the names are compared by value, not character
by character, so `level_2` comes before `level_10`. Every entry is
listed, folders and hidden files included, so pick out the files to
load by their extension: a system can leave files of its own in a
folder, such as macOS's `.DS_Store`.

A relative `path` is resolved against the directory of the calling source
file, as `Image.load`'s is. A folder that is missing, or a path that is a
file, raises.
