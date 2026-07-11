local file_clip = require("file-clip")
local clipboard = require("file-clip.clipboard")
local markup = require("file-clip.markup")

local original_cwd = vim.fn.getcwd()
local tests = {}
local last_notification

vim.notify = function(message)
	last_notification = message
end

local function assert_equal(expected, actual, message)
	if not vim.deep_equal(expected, actual) then
		error(
			string.format(
				"%s\nexpected: %s\nactual:   %s",
				message or "values differ",
				vim.inspect(expected),
				vim.inspect(actual)
			)
		)
	end
end

local function assert_true(value, message)
	if not value then
		error(message or "expected a truthy value")
	end
end

local function write(path, contents)
	vim.fn.mkdir(vim.fs.dirname(path), "p")
	vim.fn.writefile(vim.split(contents, "\n", { plain = true }), path, "b")
end

local function read(path)
	return table.concat(vim.fn.readfile(path, "b"), "\n")
end

local function new_project(buffer_relative)
	last_notification = nil
	local root = vim.fn.tempname()
	vim.fn.mkdir(root, "p")
	vim.api.nvim_set_current_dir(root)

	local buffer_path = vim.fs.joinpath(root, buffer_relative or "note.md")
	write(buffer_path, "")
	vim.cmd("edit " .. vim.fn.fnameescape(buffer_path))
	vim.bo.filetype = "markdown"
	vim.api.nvim_buf_set_lines(0, 0, -1, false, { "" })
	file_clip.setup({})
	return root
end

local function buffer_text()
	return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

local function attach_opts(overrides)
	return vim.tbl_extend("force", {
		insert_mode_after_paste = false,
		insert_template_after_cursor = true,
	}, overrides or {})
end

function tests.copies_file_and_creates_nested_directory()
	local root = new_project()
	local source = vim.fs.joinpath(root, "incoming", "report.pdf")
	write(source, "pdf contents")

	local ok, destination = file_clip.attach_file(attach_opts({ dir_path = "build/deep/assets" }), source)

	assert_true(ok, "attach_file should succeed")
	assert_equal(vim.fs.joinpath(root, "build/deep/assets/report.pdf"), destination)
	assert_equal("pdf contents", read(destination))
	assert_true(
		buffer_text():find("%[%]%(%s*build/deep/assets/report%.pdf%)") ~= nil,
		"generic Markdown link was not inserted"
	)
end

function tests.executes_attach_file_command_with_explicit_path()
	local root = new_project()
	local source = vim.fs.joinpath(root, "incoming", "command.pdf")
	write(source, "command")

	vim.cmd("AttachFile " .. vim.fn.fnameescape(source))

	assert_equal("command", read(vim.fs.joinpath(root, "assets", "command.pdf")))
	assert_true(buffer_text():find("assets/command%.pdf") ~= nil, "AttachFile did not insert the link")
end

function tests.executes_attach_file_command_with_prompted_path()
	local root = new_project()
	local source = vim.fs.joinpath(root, "incoming", "prompted.pdf")
	write(source, "prompted")

	vim.api.nvim_feedkeys(source .. "\r", "nt", false)
	vim.cmd("AttachFile")

	assert_equal("prompted", read(vim.fs.joinpath(root, "assets", "prompted.pdf")))
	assert_true(buffer_text():find("assets/prompted%.pdf") ~= nil, "prompted AttachFile did not insert the link")
end

function tests.restores_target_buffer_after_source_prompt()
	local root = new_project()
	local target_window = vim.api.nvim_get_current_win()
	local target_buffer = vim.api.nvim_get_current_buf()
	local source = vim.fs.joinpath(root, "incoming", "restored.pdf")
	write(source, "restored")

	vim.cmd("new")
	local other_window = vim.api.nvim_get_current_win()
	vim.api.nvim_set_current_win(target_window)
	vim.api.nvim_create_autocmd("CmdlineLeave", {
		once = true,
		callback = function()
			vim.api.nvim_set_current_win(other_window)
		end,
	})

	vim.api.nvim_feedkeys(source .. "\r", "nt", false)
	vim.cmd("AttachFile")

	assert_equal(target_window, vim.api.nvim_get_current_win(), "AttachFile did not restore the target window")
	assert_equal(target_buffer, vim.api.nvim_get_current_buf(), "AttachFile did not restore the target buffer")
	assert_true(buffer_text():find("assets/restored%.pdf") ~= nil, "link was not inserted into the target buffer")
	vim.api.nvim_win_close(other_window, true)
end

function tests.uses_visual_template_for_images_and_generic_template_for_pdf()
	local root = new_project()
	local image = vim.fs.joinpath(root, "incoming", "animation.gif")
	write(image, "gif")

	local ok = file_clip.attach_file(attach_opts(), image)

	assert_true(ok, last_notification)
	assert_true(buffer_text():find("!%[%]%(%s*assets/animation%.gif%)") ~= nil, "image template was not selected")

	local pdf = vim.fs.joinpath(root, "incoming", "notes.pdf")
	write(pdf, "pdf")
	vim.api.nvim_buf_set_lines(0, 0, -1, false, { "" })
	vim.api.nvim_win_set_cursor(0, { 1, 0 })
	ok = file_clip.attach_file(attach_opts(), pdf)

	assert_true(ok, last_notification)
	assert_true(buffer_text():find("%[%]%(%s*assets/notes%.pdf%)") ~= nil, "generic template was not selected")
	assert_true(buffer_text():find("!%[%]") == nil, "PDF should not use the image template")
end

function tests.renders_path_relative_to_current_file()
	local root = new_project("content/posts/note.md")
	local source = vim.fs.joinpath(root, "incoming", "manual.pdf")
	write(source, "manual")

	local ok = file_clip.attach_file(attach_opts({ dir_path = "assets" }), source)

	assert_true(ok)
	assert_true(buffer_text():find("../../assets/manual%.pdf", 1) ~= nil, "path should be relative to the current file")
end

function tests.loads_nearest_local_config_and_separates_url_path()
	local root = new_project("src/content/sinapses/my-post.md")
	write(
		vim.fs.joinpath(root, ".file-clip.lua"),
		[[
return { default = { dir_path = "wrong", url_path = "/wrong" } }
]]
	)
	write(
		vim.fs.joinpath(root, "src/content/.file-clip.lua"),
		[[
local slug = vim.fn.expand("%:t:r")
return {
  default = {
    dir_path = "public/sinapses/" .. slug,
    url_path = "/sinapses/" .. slug,
    insert_mode_after_paste = false,
  },
}
]]
	)
	local source = vim.fs.joinpath(root, "incoming", "diagram.pdf")
	write(source, "diagram")

	local ok, destination = file_clip.attach_file(nil, source)

	assert_true(ok, last_notification)
	assert_equal(vim.fs.joinpath(root, "public/sinapses/my-post/diagram.pdf"), destination)
	assert_equal("diagram", read(destination))
	assert_true(buffer_text():find("%(/sinapses/my%-post/diagram%.pdf%)") ~= nil, "url_path was not used")
end

function tests.normalizes_file_uri_and_url_encodes_spaces()
	local root = new_project()
	local source = vim.fs.joinpath(root, "incoming", "my report.pdf")
	write(source, "spaced")
	local uri = "file://" .. source:gsub(" ", "%%20")

	assert_equal(source, assert(clipboard.normalize(uri)))
	local ok, destination = file_clip.attach_file(attach_opts(), uri)

	assert_true(ok)
	assert_equal("my report.pdf", vim.fs.basename(destination))
	assert_true(buffer_text():find("assets/my%%20report%.pdf", 1) ~= nil, "space should be URL encoded in Markdown")
end

function tests.preserves_name_extension_and_renders_all_placeholders()
	local root = new_project()
	local source = vim.fs.joinpath(root, "incoming", "My Diagram.SVG")
	write(source, "svg")

	local ok, destination = file_clip.attach_file(
		attach_opts({
			template = "$FILE_NAME|$FILE_NAME_NO_EXT|$EXTENSION|$LABEL|$FILE_PATH",
			templates_by_extension = {},
		}),
		source
	)

	assert_true(ok, last_notification)
	assert_equal("My Diagram.SVG", vim.fs.basename(destination))
	assert_true(
		buffer_text():find("My Diagram%.SVG|My Diagram|SVG|my%-diagram|assets/My%%20Diagram%.SVG") ~= nil,
		"template placeholders were not rendered correctly"
	)
end

function tests.keeps_root_url_path_leading_slash()
	local root = new_project()
	local source = vim.fs.joinpath(root, "incoming", "root.pdf")
	write(source, "root")

	local ok = file_clip.attach_file(attach_opts({ url_path = "/" }), source)

	assert_true(ok, last_notification)
	assert_true(buffer_text():find("%(/root%.pdf%)") ~= nil, "root url_path lost its leading slash")
end

function tests.url_encoder_preserves_url_path_separators()
	assert_equal("/docs/my%20file%23one.pdf", markup.url_encode("/docs/my file#one.pdf"))
end

function tests.refuses_overwrite_by_default()
	local root = new_project()
	local first = vim.fs.joinpath(root, "one", "same.pdf")
	local second = vim.fs.joinpath(root, "two", "same.pdf")
	write(first, "first")
	write(second, "second")

	assert_true(file_clip.attach_file(attach_opts(), first))
	local ok = file_clip.attach_file(attach_opts(), second)

	assert_equal(false, ok)
	assert_equal("first", read(vim.fs.joinpath(root, "assets", "same.pdf")))
end

function tests.registers_commands()
	vim.cmd("runtime plugin/file-clip.lua")
	assert_equal(2, vim.fn.exists(":AttachFile"))
	assert_equal(2, vim.fn.exists(":PasteFile"))
end

local failures = 0
local names = vim.tbl_keys(tests)
table.sort(names)

for _, name in ipairs(names) do
	local ok, err = pcall(tests[name])
	if ok then
		print("PASS " .. name)
	else
		failures = failures + 1
		print("FAIL " .. name .. "\n" .. err)
	end
end

vim.api.nvim_set_current_dir(original_cwd)

if failures > 0 then
	print(string.format("%d test(s) failed", failures))
	vim.cmd("cquit 1")
else
	print(string.format("%d tests passed", #names))
	vim.cmd("qa!")
end
