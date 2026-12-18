-- Minimal JSON encoder/decoder, enough for the Buttplug protocol.
local json = {}

local escapes = { ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f',
                  ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }

local function encode_string(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    return escapes[c] or string.format("\\u%04x", c:byte())
  end) .. '"'
end

local function is_array(t)
  if t.__array then return true end
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" then return false end
    n = n + 1
  end
  return n == #t and n > 0
end

local encode_value
encode_value = function(v)
  local tv = type(v)
  if tv == "nil" then return "null"
  elseif tv == "boolean" then return tostring(v)
  elseif tv == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
    local s = string.format("%.4f", v):gsub("0+$", ""):gsub("%.$", ".0")
    return s
  elseif tv == "string" then return encode_string(v)
  elseif tv == "table" then
    local parts = {}
    if is_array(v) then
      for i = 1, #v do parts[i] = encode_value(v[i]) end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do
      if k ~= "__array" then keys[#keys + 1] = tostring(k) end
    end
    table.sort(keys)
    for i, k in ipairs(keys) do
      local val = v[k]
      if val == nil then val = v[tonumber(k)] end
      parts[i] = encode_string(k) .. ":" .. encode_value(val)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  error("json: cannot encode " .. tv)
end

function json.encode(v) return encode_value(v) end

-- Decoder ---------------------------------------------------------------

local function decode_error(str, i, msg)
  error(string.format("json: %s at position %d", msg, i), 0)
end

local function skip_ws(str, i)
  return str:find("[^ \t\r\n]", i) or (#str + 1)
end

local decode_value

local function decode_string(str, i)
  -- i points at the opening quote
  local out, j = {}, i + 1
  while true do
    local c = str:sub(j, j)
    if c == "" then decode_error(str, j, "unterminated string") end
    if c == '"' then return table.concat(out), j + 1 end
    if c == "\\" then
      local e = str:sub(j + 1, j + 1)
      local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
      if map[e] then
        out[#out + 1] = map[e]; j = j + 2
      elseif e == "u" then
        local code = tonumber(str:sub(j + 2, j + 5), 16)
        if not code then decode_error(str, j, "bad unicode escape") end
        if code < 0x80 then out[#out + 1] = string.char(code)
        elseif code < 0x800 then
          out[#out + 1] = string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64)
        else
          out[#out + 1] = string.char(0xE0 + math.floor(code / 4096),
            0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
        end
        j = j + 6
      else
        decode_error(str, j, "bad escape")
      end
    else
      local k = str:find('["\\]', j) or (#str + 1)
      out[#out + 1] = str:sub(j, k - 1)
      j = k
    end
  end
end

decode_value = function(str, i)
  i = skip_ws(str, i)
  local c = str:sub(i, i)
  if c == "{" then
    local obj = {}
    i = skip_ws(str, i + 1)
    if str:sub(i, i) == "}" then return obj, i + 1 end
    while true do
      if str:sub(i, i) ~= '"' then decode_error(str, i, "expected key") end
      local key
      key, i = decode_string(str, i)
      i = skip_ws(str, i)
      if str:sub(i, i) ~= ":" then decode_error(str, i, "expected ':'") end
      obj[key], i = decode_value(str, i + 1)
      i = skip_ws(str, i)
      local d = str:sub(i, i)
      if d == "}" then return obj, i + 1 end
      if d ~= "," then decode_error(str, i, "expected ',' or '}'") end
      i = skip_ws(str, i + 1)
    end
  elseif c == "[" then
    local arr, n = {}, 0
    i = skip_ws(str, i + 1)
    if str:sub(i, i) == "]" then return arr, i + 1 end
    while true do
      n = n + 1
      arr[n], i = decode_value(str, i)
      i = skip_ws(str, i)
      local d = str:sub(i, i)
      if d == "]" then return arr, i + 1 end
      if d ~= "," then decode_error(str, i, "expected ',' or ']'") end
      i = i + 1
    end
  elseif c == '"' then
    return decode_string(str, i)
  elseif str:sub(i, i + 3) == "true" then return true, i + 4
  elseif str:sub(i, i + 4) == "false" then return false, i + 5
  elseif str:sub(i, i + 3) == "null" then return nil, i + 4
  else
    local num = str:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
    if not num or num == "" then decode_error(str, i, "unexpected character") end
    return tonumber(num), i + #num
  end
end

function json.decode(str)
  local ok, value, i = pcall(decode_value, str, 1)
  if not ok then return nil, value end
  i = skip_ws(str, i)
  if i <= #str then return nil, "json: trailing data at position " .. i end
  return value
end

return json
