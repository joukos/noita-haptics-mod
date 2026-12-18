-- Thin LuaJIT FFI wrapper around pollnet (https://github.com/probable-basilisk/pollnet).
-- Only the WebSocket client calls are bound. Returns a factory that makes
-- socket objects with :open(url), :send(text), :poll(), :status(), :close().
--
-- Noita re-creates its Lua state on every new game while the DLL stays loaded,
-- so we use pollnet's static context and close any sockets left behind by an
-- earlier Lua state.

local ffi = require("ffi")

ffi.cdef[[
typedef struct pollnet_ctx pollnet_ctx;
typedef uint64_t sockethandle_t;
typedef uint32_t socketstatus_t;
const char* pollnet_version();
pollnet_ctx* pollnet_get_or_init_static();
void pollnet_close_all(pollnet_ctx* ctx);
sockethandle_t pollnet_open_ws(pollnet_ctx* ctx, const char* url);
void pollnet_close(pollnet_ctx* ctx, sockethandle_t handle);
void pollnet_send(pollnet_ctx* ctx, sockethandle_t handle, const char* msg);
socketstatus_t pollnet_update(pollnet_ctx* ctx, sockethandle_t handle);
uint32_t pollnet_get_data_size(pollnet_ctx* ctx, sockethandle_t handle);
const uint8_t* pollnet_unsafe_get_data_ptr(pollnet_ctx* ctx, sockethandle_t handle);
]]

local STATUS = { [0] = "invalid_handle", [1] = "error", [2] = "closed", [3] = "opening",
                 [4] = "nodata", [5] = "hasdata", [6] = "newclient" }

local M = {}

-- When Noita closes a Lua state (for example on New Game), LuaJIT frees the
-- libraries that state loaded. pollnet keeps background network threads
-- running in its static context, so unloading the DLL under them crashes the
-- game. Pin the DLL so it stays loaded until Noita exits.
local function pin_library(file_name)
  if jit.os ~= "Windows" then return true end
  -- pcall: cdef errors if this Lua state already declared it, which is fine
  pcall(ffi.cdef, [[
    int __stdcall GetModuleHandleExA(uint32_t dwFlags, const char* lpModuleName, void** phModule);
  ]])
  local handle = ffi.new("void*[1]")
  local GET_MODULE_HANDLE_EX_FLAG_PIN = 0x1
  local pinned = ffi.C.GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_PIN, file_name, handle)
  return pinned ~= 0
end

function M.load(lib_path)
  local lib = ffi.load(lib_path)
  local pinned = pin_library(lib_path:match("[^/\\]+$"))
  if not pinned then
    print("Haptics: warning, could not pin pollnet.dll; starting a new game may crash")
  end
  local version = ffi.string(lib.pollnet_version())
  if not version:match("^1%.") then
    error("pollnet " .. version .. " found, this mod needs a 1.x build")
  end
  local ctx = lib.pollnet_get_or_init_static()
  assert(ctx ~= nil, "pollnet: could not create context")
  lib.pollnet_close_all(ctx)

  local Socket = {}
  Socket.__index = Socket

  local function read_message(handle)
    local size = lib.pollnet_get_data_size(ctx, handle)
    if size == 0 then return "" end
    local ptr = lib.pollnet_unsafe_get_data_ptr(ctx, handle)
    if ptr == nil then return "" end
    return ffi.string(ptr, size)
  end

  function Socket:open(url)
    self:close()
    self.handle = lib.pollnet_open_ws(ctx, url)
    self._status = "opening"
  end

  function Socket:send(text)
    if self.handle then lib.pollnet_send(ctx, self.handle, text) end
  end

  -- Returns ok, message. ok=false means the socket is dead.
  function Socket:poll()
    if not self.handle then self._status = "closed"; return false, "not open" end
    local res = STATUS[tonumber(lib.pollnet_update(ctx, self.handle))] or "error"
    if res == "hasdata" then
      self._status = "open"
      return true, read_message(self.handle)
    elseif res == "nodata" then
      self._status = "open"
      return true, nil
    elseif res == "opening" then
      self._status = "opening"
      return true, nil
    end
    local err = (res == "error") and read_message(self.handle) or res
    self._status = res
    self:close()
    return false, err
  end

  function Socket:status() return self._status or "closed" end

  function Socket:close()
    if self.handle then lib.pollnet_close(ctx, self.handle) end
    self.handle = nil
  end

  return {
    version = version,
    pinned = pinned,
    new_socket = function() return setmetatable({}, Socket) end,
  }
end

return M
