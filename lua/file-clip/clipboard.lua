local M = {}

local function trim(value)
	return value:match("^%s*(.-)%s*$")
end

function M.normalize(value)
	if type(value) ~= "string" then
		return nil, "clipboard does not contain text"
	end

	local input
	for line in value:gmatch("[^\r\n]+") do
		line = trim(line)
		if line ~= "" and not line:match("^#") then
			input = line
			break
		end
	end
	input = input or trim(value)
	input = input:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
	if input == "" then
		return nil, "clipboard is empty"
	end

	if input:match("^file://") then
		input = input:sub(8)
		if input:match("^localhost/") then
			input = input:sub(10)
		elseif not input:match("^/") and not input:match("^%a:[/\\]") then
			return nil, "remote file URIs are not supported"
		end
		input = input:gsub("%%(%x%x)", function(hex)
			return string.char(tonumber(hex, 16))
		end)
	end

	return input
end

function M.get()
	local ok, content = pcall(vim.fn.getreg, "+")
	if not ok or content == "" then
		return nil, "clipboard is empty or unavailable"
	end
	return M.normalize(content)
end

return M
