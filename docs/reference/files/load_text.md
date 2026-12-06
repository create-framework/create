# load_text

```mojo
def load_text(path: String) raises -> String
```

Load a text file whole, such as a word list or a level written as text.

```mojo
var words = load_text("words.txt").split("\n")
```

A relative `path` is resolved against the directory of the calling source
file, as `Image.load`'s is. A file that is missing or can't be read
raises, naming the file.
