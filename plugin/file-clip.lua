if vim.g.loaded_file_clip_nvim then
	return
end
vim.g.loaded_file_clip_nvim = true

require("file-clip.commands").setup()
