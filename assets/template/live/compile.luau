-- lune run live/compile.luau <file> [more files]: compiles each file as the executor will, exit code 1 when one of them is broken.
-- Finds what a type check lets through: more than 200 locals in one function (every top-level local of every part counts)
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local process = require("@lune/process")
local bad = 0
if #process.args == 0 then
	print("usage: lune run live/compile.luau <file>")
	bad = 1
end
for _, file in process.args do
	local read, text = pcall(fs.readFile, file)
	local ok, err = read, text
	if read then
		ok, err = pcall(luau.compile, text)
		if ok and not text:find("%S") then -- an empty file compiles too
			ok, err = false, "the file is empty"
		end
	end
	if ok then
		print(file .. " compiles, " .. #text .. " bytes")
	else
		bad += 1
		print(file .. " BROKEN: " .. (tostring(err):match("^[^\r\n]+") or "?"))
	end
end
process.exit(bad > 0 and 1 or 0)
