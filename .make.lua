-- libfuzz build recipes for oslo make.

local make = oslo.make

local NAME = "libfuzz"
local VERSION = (function()
  local tag = oslo.run{ "git", "describe", "--tags", "--abbrev=0", capture = true }
  if tag.ok then
    local v = (tag.out or ""):match("^%s*v?([^%s]+)")
    if v then return v end
  end
  local f = io.open("build.fol", "r")
  if f then
    local text = f:read("*a")
    f:close()
    local v = text:match('version%s*=%s*"([^"]+)"')
    if v then return v end
  end
  return "0.1.1"
end)()
local PREFIX = os.getenv("PREFIX") or (os.getenv("HOME") .. "/.local")
local PROFILE = os.getenv("PROFILE") or "release"

------------------------------------------------------------------ reporting

local function dim(text)
  return oslo.ui.style(text, { dim = true })
end

local function line(label, value)
  print(dim(oslo.ui.pad(label, 8)) .. value)
end

local function grouped(n)
  local text = tostring(math.floor(n))
  local out = text:sub(-3)
  local at = #text - 3
  while at > 0 do
    out = text:sub(math.max(1, at - 2), at) .. "," .. out
    at = at - 3
  end
  return out
end

local function report(path)
  local stat = oslo.fs.stat(path)
  if not stat then return end
  local megabytes = ("%.2f MB"):format(stat.size / 1048576)

  print("")
  print(oslo.ui.title(("%s %s   %s"):format(NAME, VERSION, megabytes)))
  line("archive", path)
  line("size", megabytes .. dim("   " .. grouped(stat.size) .. " bytes"))
  line("linking", oslo.ui.style("✓ static library", { fg = "green" }) ..
                  dim("   no runtime dependencies"))
  print("")
end

local function need(tool, why)
  assert(oslo.run{ "sh", "-c", "command -v " .. tool, capture = true }.ok, why)
end

local function fol_sources()
  local cmd = { "find", "build.fol" }
  for _, dir in ipairs({ "src", "examples", "test" }) do
    if oslo.fs.stat(dir .. "/") then
      cmd[#cmd + 1] = dir
    end
  end
  cmd[#cmd + 1] = "-type"
  cmd[#cmd + 1] = "f"
  cmd[#cmd + 1] = "-name"
  cmd[#cmd + 1] = "*.fol"
  cmd.capture = true
  local found = oslo.run(cmd)
  local files = {}
  for path in (found.out or ""):gmatch("[^\n]+") do
    files[#files + 1] = path
  end
  table.sort(files)
  return files
end

------------------------------------------------------------------ metadata

make.recipe{
  name = "version",
  desc = "what this checkout calls itself",
  run = function() print(("%s v%s"):format(NAME, VERSION)) end,
}

make.recipe{
  name = "release",
  desc = "cut a version: --type patch | minor | major | M.m.p",
  params = { { "--type", desc = "patch | minor | major | M.m.p" } },
  run = function(a)
    need("git-rel", "git-rel is not installed; install it first")
    assert(type(a.type) == "string",
           "which release? make release --type patch|minor|major|M.m.p")
    sh.git("rel", a.type)
  end,
}

make.recipe{
  name = "changelog",
  desc = "regenerate CHANGELOG.md",
  run = function()
    need("git-cliff", "git-cliff is not installed; install it first")
    sh.git("cliff", "-o", "CHANGELOG.md")
  end,
}

---------------------------------------------------------------------------- fol

make.recipe{
  name = "build",
  desc = "the static library",
  run = function()
    sh.fol("code", "--profile", PROFILE, "build")
    report(".fol/install/lib/lib" .. NAME .. ".a")
  end,
}
make.alias("b", "build")

make.recipe{
  name = "test",
  desc = "the suite",
  run = function() sh.fol("code", "test") end,
}
make.alias("t", "test")

make.recipe{
  name = "check",
  desc = "typecheck and verify proofs without building",
  run = function() sh.fol("code", "check") end,
}
make.alias("vet", "check")

make.recipe{
  name = "fmt",
  desc = "format the sources",
  run = function()
    for _, path in ipairs(fol_sources()) do
      sh.fol("tool", "format", path)
    end
  end,
}

make.recipe{
  name = "fmt-check",
  desc = "fail if anything is unformatted",
  run = function()
    local tmp = oslo.run{ "mktemp", "-d", capture = true }
    assert(tmp.ok, "mktemp failed")
    local dir = (tmp.out or ""):match("^%s*(.-)%s*$")
    local dirty = {}
    for i, path in ipairs(fol_sources()) do
      local copy = dir .. "/" .. tostring(i) .. ".fol"
      sh.cp(path, copy)
      local res = oslo.run{ "fol", "tool", "format", copy, capture = true }
      if not res.ok or (res.out or ""):find("changed=true", 1, true) then
        dirty[#dirty + 1] = path
      end
    end
    sh.rm("-rf", dir)
    assert(#dirty == 0, "unformatted files: " .. table.concat(dirty, ", "))
  end,
}

make.recipe{
  name = "clean",
  desc = "remove every build output",
  run = function()
    oslo.run{ "fol", "tool", "clean" }
    sh.rm("-rf", ".fol", NAME)
  end,
}

make.recipe{ name = "compile", desc = "clean, then build", deps = { "clean", "build" } }
make.alias("c", "compile")

make.recipe{
  name = "install",
  desc = "put the static library in $PREFIX/lib",
  deps = { "build" },
  run = function()
    local lib = "lib" .. NAME .. ".a"
    sh.install("-d", PREFIX .. "/lib")
    sh.install("-m", "0644", ".fol/install/lib/" .. lib, PREFIX .. "/lib/" .. lib)
    print("installed -> " .. PREFIX .. "/lib/" .. lib)
  end,
}

make.recipe{
  name = "uninstall",
  desc = "take it back out of $PREFIX/lib",
  run = function() sh.rm("-f", PREFIX .. "/lib/lib" .. NAME .. ".a") end,
}

make.recipe{ name = "verify", desc = "the whole local gate", deps = { "fmt-check", "check", "test" } }
make.alias("v", "verify")
