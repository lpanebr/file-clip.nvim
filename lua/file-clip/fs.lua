local uv = vim.uv or vim.loop

local M = {}

local function is_absolute(path)
	return path:match("^/") ~= nil or path:match("^%a:[/\\]") ~= nil
end

local function split(path)
	local parts = {}
	for part in path:gmatch("[^/\\]+") do
		table.insert(parts, part)
	end
	return parts
end

function M.normalize(path, base)
	path = vim.fn.expand(path)
	if not is_absolute(path) then
		path = vim.fs.joinpath(base or vim.fn.getcwd(), path)
	end
	return vim.fs.normalize(path)
end

function M.relative(target, start)
	target = M.normalize(target)
	start = M.normalize(start)

	local target_parts = split(target)
	local start_parts = split(start)
	local common = 0
	for index = 1, math.min(#target_parts, #start_parts) do
		local left = target_parts[index]
		local right = start_parts[index]
		if package.config:sub(1, 1) == "\\" then
			left, right = left:lower(), right:lower()
		end
		if left ~= right then
			break
		end
		common = index
	end

	local result = {}
	for _ = common + 1, #start_parts do
		table.insert(result, "..")
	end
	for index = common + 1, #target_parts do
		table.insert(result, target_parts[index])
	end
	return #result == 0 and "." or table.concat(result, "/")
end

function M.stat(path)
	return uv.fs_stat(path)
end

function M.mkdirp(path)
	if vim.fn.mkdir(path, "p") == 0 and vim.fn.isdirectory(path) == 0 then
		return nil, "could not create directory"
	end
	return true
end

function M.copy(source, destination)
	local ok, err = uv.fs_copyfile(source, destination)
	if not ok then
		return nil, err
	end
	return true
end

function M.path_equal(left, right)
	left = M.normalize(left)
	right = M.normalize(right)
	if package.config:sub(1, 1) == "\\" then
		return left:lower() == right:lower()
	end
	return left == right
end

function M.to_url_path(path)
	return path:gsub("\\", "/")
end

return M
