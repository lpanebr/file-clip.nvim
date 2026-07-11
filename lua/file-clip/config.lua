local M = {}

local image_extensions = { "png", "jpg", "jpeg", "gif", "webp", "svg", "avif" }

local function image_templates(template)
	local templates = {}
	for _, extension in ipairs(image_extensions) do
		templates[extension] = template
	end
	return templates
end

local defaults = {
	default = {
		dir_path = "assets",
		url_path = nil,
		use_absolute_path = false,
		relative_to_current_file = false,
		relative_template_path = true,
		prompt_for_file_name = false,
		show_dir_path_in_prompt = false,
		overwrite = false,
		confirm_on_overwrite = true,
		normalize_spaces = false,
		template = "$FILE_PATH",
		templates_by_extension = {},
		url_encode_path = false,
		use_cursor_in_template = true,
		insert_mode_after_paste = true,
		insert_template_after_cursor = true,
		verbose = false,
	},
	filetypes = {
		markdown = {
			template = "[$CURSOR]($FILE_PATH)",
			templates_by_extension = image_templates("![$CURSOR]($FILE_PATH)"),
			url_encode_path = true,
		},
		html = {
			template = '<a href="$FILE_PATH">$CURSOR</a>',
			templates_by_extension = image_templates('<img src="$FILE_PATH" alt="$CURSOR">'),
			url_encode_path = true,
		},
	},
	files = {},
	dirs = {},
	custom = {},
}

defaults.filetypes.md = defaults.filetypes.markdown
defaults.filetypes.rmd = defaults.filetypes.markdown
defaults.filetypes.quarto = defaults.filetypes.markdown

local global_opts = vim.deepcopy(defaults)

local function evaluate(value, context)
	if type(value) == "function" then
		return value(context or {})
	end
	return value
end

local function scoped_value(opts, key, context)
	if not opts then
		return nil
	end

	if type(opts.custom) == "table" then
		for _, custom in ipairs(opts.custom) do
			if evaluate(custom.trigger, context) then
				local value = scoped_value(custom, key, context)
				if value ~= nil then
					return value
				end
			end
		end
	end

	local file = vim.api.nvim_buf_get_name(0)
	local dir = file ~= "" and vim.fs.dirname(file) or vim.fn.getcwd()

	local function matching_value(entries, subject, directory_match)
		local matches = {}
		for pattern in pairs(entries or {}) do
			local expanded = vim.fn.fnamemodify(vim.fn.expand(pattern), ":p")
			local matches_pattern
			if directory_match then
				matches_pattern = subject:find(pattern, 1, true) or subject:find(expanded, 1, true)
			else
				matches_pattern = subject:sub(-#pattern):lower() == pattern:lower()
					or subject:sub(-#expanded):lower() == expanded:lower()
			end
			if matches_pattern then
				table.insert(matches, pattern)
			end
		end
		table.sort(matches, function(a, b)
			return #a > #b
		end)
		if matches[1] then
			return scoped_value(entries[matches[1]], key, context)
		end
	end

	local value = matching_value(opts.files, file, false)
	if value == nil then
		value = matching_value(opts.dirs, dir, true)
	end
	if value == nil and opts.filetypes and opts.filetypes[vim.bo.filetype] then
		value = opts.filetypes[vim.bo.filetype][key]
	end
	if value == nil and opts.default then
		value = opts.default[key]
	end
	if value == nil then
		value = opts[key]
	end

	return evaluate(value, context)
end

local function current_dir()
	local file = vim.api.nvim_buf_get_name(0)
	return file ~= "" and vim.fs.dirname(file) or vim.fn.getcwd()
end

local function load_local_config()
	local matches = vim.fs.find(".file-clip.lua", {
		path = current_dir(),
		upward = true,
		type = "file",
		limit = 1,
	})
	if not matches[1] then
		return global_opts
	end

	local ok, local_opts = pcall(dofile, matches[1])
	if not ok then
		error(string.format("Failed to load %s: %s", matches[1], local_opts))
	end
	if type(local_opts) ~= "table" then
		error(string.format("%s must return a table", matches[1]))
	end

	return vim.tbl_deep_extend("force", {}, defaults, local_opts)
end

function M.setup(opts)
	if opts ~= nil and type(opts) ~= "table" then
		error("setup options must be a table")
	end
	global_opts = vim.tbl_deep_extend("force", {}, defaults, opts or {})
end

function M.get(key, context, api_opts)
	local value = scoped_value(api_opts, key, context)
	if value ~= nil then
		return value
	end
	return scoped_value(load_local_config(), key, context)
end

function M.for_operation(api_opts, context)
	local opts = load_local_config()
	return function(key)
		local value = scoped_value(api_opts, key, context)
		if value ~= nil then
			return value
		end
		return scoped_value(opts, key, context)
	end
end

function M.defaults()
	return vim.deepcopy(defaults)
end

return M
