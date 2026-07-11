local M = {}

local placeholders = {
	{ "FILE_NAME_NO_EXT", "file_name_no_ext" },
	{ "FILE_NAME", "file_name" },
	{ "FILE_PATH", "file_path" },
	{ "EXTENSION", "extension" },
	{ "LABEL", "label" },
}

function M.url_encode(path)
	path = path:gsub("\\", "/")
	return path:gsub("[^%w%-%._~/:]", function(character)
		return string.format("%%%02X", string.byte(character))
	end)
end

function M.render(template, context, use_cursor)
	for _, placeholder in ipairs(placeholders) do
		template = template:gsub("%$" .. placeholder[1], function()
			return context[placeholder[2]] or ""
		end)
	end
	if not use_cursor then
		template = template:gsub("%$CURSOR", "")
	end
	return template
end

local function split_lines(value)
	local lines = vim.split(value, "\n", { plain = true })
	if lines[1] and lines[1]:match("^%s*$") then
		table.remove(lines, 1)
	end
	if lines[#lines] and lines[#lines]:match("^%s*$") then
		table.remove(lines)
	end
	return lines
end

function M.insert(rendered, opts)
	if rendered == "" then
		return true
	end

	local lines = split_lines(rendered)
	local cursor_line = #lines
	local cursor_column
	for index, line in ipairs(lines) do
		local start = line:find("$CURSOR", 1, true)
		if start then
			cursor_line = index
			cursor_column = start - 1
			lines[index] = line:gsub("%$CURSOR", "")
			break
		end
	end
	for index, line in ipairs(lines) do
		lines[index] = line:gsub("%$CURSOR", "")
	end
	cursor_column = cursor_column or #lines[cursor_line]

	local current_row = vim.api.nvim_win_get_cursor(0)[1]
	local after = opts.insert_template_after_cursor
	vim.api.nvim_put(lines, "l", after, true)
	local row = current_row + cursor_line + (after and 0 or -1)
	vim.api.nvim_win_set_cursor(0, { row, cursor_column })

	if opts.insert_mode_after_paste and vim.api.nvim_get_mode().mode ~= "i" then
		vim.cmd("startinsert")
	end
	return true
end

return M
