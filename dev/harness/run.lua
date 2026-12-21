local root = arg[1]
dofile((arg[0]:match("^(.*/)") or "./") .. "stub.lua")
local ns = {}
local files = {}
for line in io.lines(root .. "/GuildCrown.toc") do
  if not line:match("^##") and line:match("%S") then files[#files+1] = line:gsub("\\", "/") end
end
for _, f in ipairs(files) do
  local chunk = assert(loadfile(root .. "/" .. f))
  local ok, err = pcall(chunk, "GuildCrown", ns)
  if not ok then print("LOAD FAIL " .. f .. ": " .. tostring(err)) os.exit(1) end
end
-- fire events through all frames that registered OnEvent
local function fireAll(event, ...)
  for k, v in pairs(_G) do end
end
-- find event frames: we can't enumerate; instead call ns handlers path via a registry hack
print("loaded", #files, "files")
return ns
