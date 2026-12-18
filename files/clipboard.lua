-- Plain-text clipboard for share codes, through the Windows API (Noita is a
-- 32-bit Windows game; under Proton, Wine passes this on to the desktop's
-- clipboard). Every call is wrapped so a failure only returns nil and a reason.
--
-- M.set reads the text back after storing it, and falls back to Windows'
-- own clip.exe if the API route fails. M.last_report says what happened,
-- step by step, for the log.

local M = {}

local ffi_ok, ffi = pcall(require, "ffi")
local user32, kernel32

local CF_TEXT = 1
local CF_UNICODETEXT = 13
local GMEM_MOVEABLE = 0x0002

M.last_report = ""

local function init()
  if user32 then return true end
  if not ffi_ok or ffi.os ~= "Windows" then return false, "clipboard needs Windows or Proton" end
  -- One declaration per cdef call, so a name that another mod already
  -- declared in this Lua state doesn't stop the rest from being declared.
  for _, decl in ipairs({
    "int __stdcall OpenClipboard(void *owner);",
    "int __stdcall CloseClipboard(void);",
    "int __stdcall EmptyClipboard(void);",
    "void * __stdcall GetClipboardData(unsigned int format);",
    "void * __stdcall SetClipboardData(unsigned int format, void *mem);",
    "void * __stdcall GetClipboardOwner(void);",
    "unsigned int __stdcall GetClipboardSequenceNumber(void);",
    "void * __stdcall GlobalAlloc(unsigned int flags, size_t bytes);",
    "void * __stdcall GlobalLock(void *mem);",
    "int __stdcall GlobalUnlock(void *mem);",
    "void * __stdcall GlobalFree(void *mem);",
    "void * __stdcall GetActiveWindow(void);",
    "void * __stdcall GetForegroundWindow(void);",
    "unsigned int __stdcall GetLastError(void);",
    "void __stdcall Sleep(unsigned int ms);",
  }) do
    pcall(ffi.cdef, decl)
  end
  local ok, err = pcall(function()
    user32 = ffi.load("user32")
    kernel32 = ffi.load("kernel32")
  end)
  if not ok then user32 = nil return false, "could not load user32: " .. tostring(err) end
  return true
end

local function null(p) return p == nil or p == ffi.cast("void *", 0) end

local function last_error()
  local ok, code = pcall(function() return kernel32.GetLastError() end)
  return ok and tonumber(code) or -1
end

-- The clipboard needs an owner window: opened with no window, Windows
-- empties it to "no owner" and then refuses SetClipboardData. Use the game's
-- window, and try a few times in case another program has it open.
local function open_clipboard(log)
  local owner = user32.GetActiveWindow()
  local which = "active"
  if null(owner) then owner, which = user32.GetForegroundWindow(), "foreground" end
  if null(owner) then which = "none" end
  for attempt = 1, 10 do
    if user32.OpenClipboard(owner) ~= 0 then
      log("open ok (" .. which .. " window, try " .. attempt .. ")")
      return true
    end
    log("open failed, error " .. last_error())
    kernel32.Sleep(15)
  end
  return false
end

-- Copy bytes into a new movable memory block, or nil.
local function global_copy(src, bytes)
  local mem = kernel32.GlobalAlloc(GMEM_MOVEABLE, bytes)
  if null(mem) then return nil end
  local p = kernel32.GlobalLock(mem)
  if null(p) then kernel32.GlobalFree(mem) return nil end
  ffi.copy(p, src, bytes)
  kernel32.GlobalUnlock(mem)
  return mem
end

local function store(format, src, bytes, log)
  local mem = global_copy(src, bytes)
  if not mem then log("alloc failed for format " .. format) return false end
  if null(user32.SetClipboardData(format, mem)) then
    log("set format " .. format .. " failed, error " .. last_error())
    kernel32.GlobalFree(mem)
    return false
  end
  -- Once stored, the clipboard owns the memory.
  return true
end

-- Read CF_TEXT while the clipboard is open, or nil.
local function read_text()
  local mem = user32.GetClipboardData(CF_TEXT)
  if null(mem) then return nil end
  local p = kernel32.GlobalLock(mem)
  if null(p) then return nil end
  local text = ffi.string(ffi.cast("const char *", p))
  kernel32.GlobalUnlock(mem)
  return text
end

local function read_back()
  if user32.OpenClipboard(nil) == 0 then return nil end
  local text = read_text()
  user32.CloseClipboard()
  return text
end

local function set_with_api(text, log)
  local ok, err = init()
  if not ok then log(err) return false end
  local done, why = pcall(function()
    if not open_clipboard(log) then error("clipboard is busy") end
    local stored = false
    if user32.EmptyClipboard() == 0 then log("empty failed, error " .. last_error()) end
    -- Share codes are plain ASCII, so the UTF-16 copy is each byte plus a zero.
    local wide = ffi.new("uint16_t[?]", #text + 1)
    for i = 1, #text do wide[i - 1] = text:byte(i) end
    stored = store(CF_UNICODETEXT, wide, 2 * (#text + 1), log)
    stored = store(CF_TEXT, text, #text + 1, log) or stored
    if user32.CloseClipboard() == 0 then log("close failed, error " .. last_error()) end
    if not stored then error("could not store the text") end
  end)
  if not done then log(tostring(why)) return false end
  local back = read_back()
  if back ~= text then
    log("read back " .. (back and ("'" .. back:sub(1, 30) .. "'") or "nothing"))
    return false
  end
  log("read back ok, sequence " .. tostring(tonumber(user32.GetClipboardSequenceNumber())))
  return true
end

-- Windows' own clip.exe. It may flash a console window for a moment.
local function set_with_clip_exe(text, log)
  if not (io and io.popen) then log("no io.popen") return false end
  local ok, err = pcall(function()
    local p = io.popen("clip", "w")
    if not p then error("could not start clip.exe") end
    p:write(text)
    p:close()
  end)
  if not ok then log("clip.exe: " .. tostring(err)) return false end
  if user32 then
    local back = read_back()
    if back and back:gsub("%s+$", "") ~= text then
      log("clip.exe read back " .. ("'" .. back:sub(1, 30) .. "'"))
      return false
    end
  end
  log("clip.exe ok")
  return true
end

-- Put text on the clipboard. true, or nil and a reason.
function M.set(text)
  local steps = {}
  local function log(s) steps[#steps + 1] = s end
  local ok = set_with_api(text, log)
  if not ok and ffi_ok and ffi.os == "Windows" then
    log("trying clip.exe")
    ok = set_with_clip_exe(text, log)
  end
  M.last_report = table.concat(steps, "; ")
  if ok then return true end
  return nil, steps[#steps] or "unknown error"
end

-- Text from the clipboard, or nil and a reason.
function M.get()
  local ok, err = init()
  if not ok then return nil, err end
  local text
  local steps = {}
  local done, why = pcall(function()
    if not open_clipboard(function(s) steps[#steps + 1] = s end) then error("clipboard is busy") end
    text = read_text()
    user32.CloseClipboard()
  end)
  M.last_report = table.concat(steps, "; ")
  if not done then return nil, tostring(why) end
  if not text then return nil, "the clipboard has no text" end
  -- Share codes are short; don't hold on to a huge paste.
  return text:sub(1, 200)
end

return M
