# make_folder

```mojo
def make_folder(path: String) raises
```

Create a folder, and any folders on the way to it.

```mojo
make_folder("out")  # beside this source file
```

A folder that already exists is left as it is. A relative `path` is
resolved against the directory of the calling source file, as
`Image.load`'s is. A folder that can't be created raises, naming it and
the system's reason.
