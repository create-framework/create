# path_exists

```mojo
def path_exists(path: String) -> Bool
```

Whether there is a file or a folder at `path`.

```mojo
if path_exists(save_path("my-game", "save.json")):
    var save = JSON.load(save_path("my-game", "save.json"))
```

A relative `path` is resolved against the directory of the calling source
file, as `Image.load`'s is.
