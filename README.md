# exclude.yazi

A [yazi](https://github.com/sxyazi/yazi) plugin that excludes files from the UI by rules.
It doesn't touch anything on disk:
excluded files only disappear from yazi until you turn exclusion off.
Unlike `filter`, the rules are set once in `init.lua` and apply in every directory.

## What it does

- Excludes files by exact path or by a Lua pattern matched against the name or the full path.
- Excluded files disappear from the parent, current and preview panes,
  from the selection/yank marks and from the file info in the status bar.
- The cursor skips excluded files and lands on the nearest visible one in the direction you move.
  The mouse wheel in the current pane skips them too.
- Exclusion can be toggled at any time.
  When it is off, all files show up as usual.

## Requirements

yazi 26.9.1 or newer.

## Installation

```sh
ya pkg add nerjs/exclude
```

## Setup

In `init.lua`:

```lua
require("exclude"):setup({
  -- Lua patterns matched against the file name
  patterns = { "^%.DS_Store$", "^node_modules$" },
  -- Lua patterns matched against the full path
  path_patterns = { "^/home/me/projects/.-/target$" },
  -- exact absolute paths: no "~", no trailing slash
  paths = { "/home/me/projects/app/.cache" },
  -- false to start with exclusion off
  enabled = true,
})
```

All keys are optional.
Patterns are plain [Lua patterns](https://www.lua.org/manual/5.4/manual.html#6.4.1), not globs or regex;
an invalid pattern never matches.

The plugin registers its own previewer for directories, so `yazi.toml` needs no changes.
It replaces any other `folder/*` previewer you have, even with exclusion off.

## Keymap

In `keymap.toml`:

```toml
[[mgr.prepend_keymap]]
on   = "<C-h>"
run  = "plugin exclude toggle"
desc = "Toggle excluded files"
```

Actions:

| Action   | Effect                                                 |
|----------|--------------------------------------------------------|
| `toggle` | Switch exclusion on/off (default when no action given) |
| `hide`   | Turn exclusion on                                      |
| `show`   | Turn exclusion off                                     |

## Known limitations

### Not fixable from a plugin

- If excluded files sit at the edge of the list,
  moving towards that edge wraps around to the other end.
  This applies to `j`/`k`, `gg`/`G` and `find`.
- With many excluded files, panes show empty rows at the bottom.
- If every file in a directory is excluded, the list looks empty,
  but one excluded file is still under the cursor:
  commands like delete or rename act on it.
  A regular file still shows its preview, a directory shows an empty one.
  Previewed from the parent, such a directory shows nothing instead of "No items".
- Selections include excluded files:
  visual mode (`v`), select all (`<C-a>`), invert selection (`<C-r>`).
  Anything done with the selection (yank, cut, delete) affects them too.

### Not done yet

- The position counter in the status bar (like `57/120`) still counts excluded files.

## License

[MIT](LICENSE)
