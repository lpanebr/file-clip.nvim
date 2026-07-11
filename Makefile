.PHONY: test

test:
	NVIM_LOG_FILE=/tmp/file-clip-nvim.log nvim --headless -u tests/minimal_init.lua -l tests/run.lua
