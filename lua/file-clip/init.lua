local clipboard = require("file-clip.clipboard")
local config = require("file-clip.config")
local fs = require("file-clip.fs")
local markup = require("file-clip.markup")

local M = {}

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, { title = "file-clip.nvim" })
end

local function current_file_dir()
	local current_file = vim.api.nvim_buf_get_name(0)
	return current_file ~= "" and vim.fs.dirname(current_file) or vim.fn.getcwd()
end

local function file_parts(path)
	local name = vim.fs.basename(path)
	local extension = name:match("%.([^./]+)$") or ""
	local stem = extension == "" and name or name:sub(1, -(#extension + 2))
	return name, stem, extension, extension:lower()
end

local function prompt_source()
	local source = vim.fn.input("Source file: ", "", "file")
	return source ~= "" and source or nil
end

local function prompt_file_name(stem, destination_dir, show_dir)
	local prompt = show_dir and string.format("File name (%s): ", destination_dir) or "File name: "
	local value = vim.fn.input(prompt, stem)
	if value == "" then
		return nil
	end
	if value == "." or value == ".." or value:find("[/\\]") then
		error("file name must not contain path separators")
	end
	return value
end

local function join_url(directory, file_name)
	directory = fs.to_url_path(directory)
	local rooted = directory:sub(1, 1) == "/"
	directory = directory:gsub("/+$", "")
	if directory == "" then
		return rooted and "/" .. file_name or file_name
	end
	return directory .. "/" .. file_name
end

local function validate_options(get)
	local dir_path = get("dir_path")
	if type(dir_path) ~= "string" or dir_path == "" then
		error("dir_path must be a non-empty string")
	end
	local url_path = get("url_path")
	if url_path ~= nil and type(url_path) ~= "string" then
		error("url_path must be a string or nil")
	end
	return dir_path, url_path
end

local function activate_target(window, buffer)
	if not vim.api.nvim_win_is_valid(window) or not vim.api.nvim_buf_is_valid(buffer) then
		error("target buffer is no longer available")
	end
	if vim.api.nvim_win_get_buf(window) ~= buffer then
		error("target buffer is no longer displayed in its original window")
	end
	vim.api.nvim_set_current_win(window)
end

local function attach(api_opts, input)
	if api_opts ~= nil and type(api_opts) ~= "table" then
		error("attach_file options must be a table")
	end
	local target_window = vim.api.nvim_get_current_win()
	local target_buffer = vim.api.nvim_get_current_buf()

	input = input or prompt_source()
	if not input then
		return false
	end
	activate_target(target_window, target_buffer)
	if not vim.bo[target_buffer].modifiable then
		error("target buffer is not modifiable")
	end

	local normalized, normalize_error = clipboard.normalize(input)
	if not normalized then
		error(normalize_error)
	end
	local source = fs.normalize(normalized)
	local source_stat = fs.stat(source)
	if not source_stat or source_stat.type ~= "file" then
		error("source file does not exist or is not a regular file: " .. source)
	end

	local original_name, original_stem, original_extension, extension = file_parts(source)
	local context = {
		source_path = source,
		current_file = vim.api.nvim_buf_get_name(0),
		file_name = original_name,
		file_name_no_ext = original_stem,
		extension = original_extension,
		label = original_stem:gsub("%s+", "-"):lower(),
		cursor = "$CURSOR",
	}
	local get = config.for_operation(api_opts, context)
	local dir_path, url_path = validate_options(get)
	local base_dir = get("relative_to_current_file") and current_file_dir() or vim.fn.getcwd()
	local destination_dir = fs.normalize(dir_path, base_dir)

	local stem = original_stem
	if get("prompt_for_file_name") then
		stem = prompt_file_name(stem, destination_dir, get("show_dir_path_in_prompt"))
		if not stem then
			return false
		end
		activate_target(target_window, target_buffer)
	end
	if get("normalize_spaces") then
		stem = stem:gsub("%s+", "-")
	end

	local file_name = stem .. (original_extension ~= "" and "." .. original_extension or "")
	local destination = vim.fs.joinpath(destination_dir, file_name)
	context.file_name = file_name
	context.file_name_no_ext = stem
	context.label = stem:gsub("%s+", "-"):lower()
	context.destination_path = destination

	local destination_stat = fs.stat(destination)
	if destination_stat and not fs.path_equal(source, destination) then
		if not get("overwrite") then
			error("destination already exists: " .. destination)
		end
		if get("confirm_on_overwrite") then
			local choice = vim.fn.confirm("Overwrite " .. destination .. "?", "&Yes\n&No", 2)
			if choice ~= 1 then
				return false
			end
		end
	elseif destination_stat then
		error("source and destination are the same file")
	end

	local mkdir_ok, mkdir_error = fs.mkdirp(destination_dir)
	if not mkdir_ok then
		error(string.format("failed to create %s: %s", destination_dir, mkdir_error))
	end
	local copy_ok, copy_error = fs.copy(source, destination)
	if not copy_ok then
		error(string.format("failed to copy file: %s", copy_error))
	end

	local file_path
	if url_path ~= nil then
		file_path = join_url(url_path, file_name)
	elseif get("use_absolute_path") then
		file_path = destination
	elseif get("relative_template_path") and current_file_dir() ~= vim.fn.getcwd() then
		file_path = fs.relative(destination, current_file_dir())
	else
		file_path = fs.relative(destination, vim.fn.getcwd())
	end
	file_path = fs.to_url_path(file_path)
	if get("url_encode_path") then
		file_path = markup.url_encode(file_path)
	end
	context.file_path = file_path

	local templates = get("templates_by_extension") or {}
	if type(templates) ~= "table" then
		error("templates_by_extension must be a table")
	end
	local template = templates[extension] or get("template")
	if type(template) ~= "string" then
		error("template must resolve to a string")
	end

	local rendered = markup.render(template, context, get("use_cursor_in_template"))
	activate_target(target_window, target_buffer)
	markup.insert(rendered, {
		insert_mode_after_paste = get("insert_mode_after_paste"),
		insert_template_after_cursor = get("insert_template_after_cursor"),
	})

	if get("verbose") then
		notify("Attached " .. destination)
	end
	return true, destination
end

function M.setup(opts)
	config.setup(opts)
end

function M.attach_file(opts, source)
	local ok, success, destination = pcall(attach, opts, source)
	if not ok then
		notify(success, vim.log.levels.ERROR)
		return false
	end
	return success, destination
end

function M.paste_file(opts)
	local source, err = clipboard.get()
	if not source then
		notify(err, vim.log.levels.ERROR)
		return false
	end
	return M.attach_file(opts, source)
end

return M
