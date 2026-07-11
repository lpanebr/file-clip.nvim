# file-clip.nvim

Attach arbitrary files to Neovim buffers.

`file-clip.nvim` is inspired by
[`img-clip.nvim`](https://github.com/HakonHarnes/img-clip.nvim), but handles any
file type instead of being limited to images. It will copy a source file into a
project asset directory, create missing directories, and insert the appropriate
Markdown or HTML link.

> [!NOTE]
> The plugin is currently under development. The public API described below is
> planned and is not yet available.

## Planned usage

```vim
:AttachFile /tmp/diagram.pdf
:PasteFile
```

The Lua API will expose the same operation:

```lua
require("file-clip").attach_file(opts, source)
```

## Configuration

The default behavior will copy files to `assets`, preserve their original name
and extension, and insert paths relative to Neovim's working directory.

```lua
require("file-clip").setup({
  default = {
    dir_path = "assets",
    use_absolute_path = false,
    relative_to_current_file = false,
    prompt_for_file_name = false,
  },
})
```

Project-specific settings can be returned from the nearest `.file-clip.lua` in
the current file's directory or one of its ancestors. Filesystem destinations
and public URLs can be configured separately:

```lua
local slug = vim.fn.expand("%:t:r")

return {
  default = {
    dir_path = "public/sinapses/" .. slug,
    url_path = "/sinapses/" .. slug,
  },
}
```

## Status

The initial specification and v1 acceptance criteria are documented in
[`file-clip-spec.md`](file-clip-spec.md).

## License

To be defined before the first release.
