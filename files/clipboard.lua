-- Plain-text clipboard for share codes, through the Windows API (Noita is a
-- 32-bit Windows game; under Proton, Wine passes this on to the desktop's
-- clipboard). Every call is wrapped so a failure only returns nil and a reason.

local M = {}

local ffi_ok, ffi = pcall(require, "ffi")
local user32, kernel32

local CF_TEXT = 1
local GMEM_MOVEABLE = 0x0002

local function init()
  if user32 then return true end
  if not ffi_ok or ffi.os ~= "Windows" then return false, "clipboard needs Windows or Proton" end
  pcall(ffi.cdef, [[
    int __stdcall OpenClipboard(void *owner);
    int __stdcall CloseClipboard(void);
    int __stdcall EmptyClipboard(void);
    void * __stdcall GetClipboardData(unsigned int format);
    void * __stdcall SetClipboardData(unsigned int format, void *mem);
    void * __stdcall GlobalAlloc(unsigned int flags, size_t bytes);
    void * __stdcall GlobalLock(void *mem);
    int __stdcall GlobalUnlock(void *mem);
    void * __stdcall GlobalFree(void *mem);
    void * __stdcall GetActiveWindow(void);
    void * __stdcall GetForegroundWindow(void);
    void __stdcall Sleep(unsigned int ms);
  ]])
  local ok, err = pcall(function()
    user32 = ffi.load("user32")
    kernel32 = ffi.load("kernel32")
  end)
  if not ok then user32 = nil return false, tostring(err) end
  return true
end

local function null(p) return p == nil or p == ffi.cast("void *", 0) end

-- The clipboard needs an owner window: opened with no window, Windows
-- empties it to "no owner" and then refuses SetClipboardData. Use the game's
-- window, and try a few times in case another program has it open.
local function open_clipboard()
  local owner = user32.GetActiveWindow()
  if null(owner) then owner = user32.GetForegroundWindow() end
  for _ = 1, 5 do
    if user32.OpenClipboard(owner) ~= 0 then return true end
    kernel32.Sleep(10)
  end
  return false
end

-- Put text on the clipboard. true, or nil and a reason.
function M.set(text)
  local ok, err = init()
  if not ok then return nil, err end
  local done, why = pcall(function()
    if not open_clipboard() then error("clipboard is busy") end
    local stored = false
    local mem = kernel32.GlobalAlloc(GMEM_MOVEABLE, #text + 1)
    if not null(mem) then
      local p = kernel32.GlobalLock(mem)
      if not null(p) then
        ffi.copy(p, text, #text + 1)
        kernel32.GlobalUnlock(mem)
        user32.EmptyClipboard()
        stored = not null(user32.SetClipboardData(CF_TEXT, mem))
      end
      -- Once stored, the clipboard owns the memory.
      if not stored then kernel32.GlobalFree(mem) end
    end
    user32.CloseClipboard()
    if not stored then error("could not store the text") end
  end)
  if not done then return nil, tostring(why) end
  return true
end

-- Text from the clipboard, or nil and a reason.
function M.get()
  local ok, err = init()
  if not ok then return nil, err end
  local text
  local done, why = pcall(function()
    if not open_clipboard() then error("clipboard is busy") end
    local mem = user32.GetClipboardData(CF_TEXT)
    if not null(mem) then
      local p = kernel32.GlobalLock(mem)
      if not null(p) then
        text = ffi.string(ffi.cast("const char *", p))
        kernel32.GlobalUnlock(mem)
      end
    end
    user32.CloseClipboard()
  end)
  if not done then return nil, tostring(why) end
  if not text then return nil, "the clipboard has no text" end
  -- Share codes are short; don't hold on to a huge paste.
  return text:sub(1, 200)
end

return M
