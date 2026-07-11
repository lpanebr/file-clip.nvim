local M = {}

function M.setup()
	vim.api.nvim_create_user_command("AttachFile", function(command)
		local source = command.args ~= "" and command.args or nil
		require("file-clip").attach_file(nil, source)
	end, {
		nargs = "*",
		complete = "file",
		desc = "Copy a file into the asset directory and insert its link",
	})

	vim.api.nvim_create_user_command("PasteFile", function()
		require("file-clip").paste_file()
	end, {
		desc = "Attach a file path from the system clipboard",
	})
end

return M
