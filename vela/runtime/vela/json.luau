--!nonstrict
-- Minimal JSON encoder (Luau has no built-in JSON). Object keys are sorted for stable output.

local json = {}

local escapes = {
  ['"'] = '\\"',
  ['\\'] = '\\\\',
  ['\b'] = '\\b',
  ['\f'] = '\\f',
  ['\n'] = '\\n',
  ['\r'] = '\\r',
  ['\t'] = '\\t',
}

local function encodeString(s: string): string
  return '"' .. string.gsub(s, '[%c"\\]', function(c)
    return escapes[c] or string.format('\\u%04x', string.byte(c))
  end) .. '"'
end

local function isArray(t: { [any]: any }): boolean
  local count = 0
  for k in pairs(t) do
    if type(k) ~= 'number' or k < 1 or k % 1 ~= 0 then
      return false
    end
    count += 1
  end
  return count == #t
end

local function encode(value: any, indent: string?, depth: number): string
  local kind = type(value)
  if value == nil then
    return 'null'
  elseif kind == 'boolean' then
    return tostring(value)
  elseif kind == 'number' then
    if value ~= value or value == math.huge or value == -math.huge then
      return 'null'
    elseif value % 1 == 0 and math.abs(value) < 2 ^ 53 then
      return string.format('%d', value)
    end
    return string.format('%.14g', value)
  elseif kind == 'string' then
    return encodeString(value)
  elseif kind == 'table' then
    local newline = indent and '\n' or ''
    local pad = indent and string.rep(indent, depth + 1) or ''
    local closePad = indent and string.rep(indent, depth) or ''
    local separator = indent and ': ' or ':'
    local parts = {}
    if isArray(value) then
      if #value == 0 then
        return '[]'
      end
      for _, item in ipairs(value) do
        table.insert(parts, pad .. encode(item, indent, depth + 1))
      end
      return '[' .. newline .. table.concat(parts, ',' .. newline) .. newline .. closePad .. ']'
    end
    local keys = {}
    for k in pairs(value) do
      table.insert(keys, tostring(k))
    end
    if #keys == 0 then
      return '{}'
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
      table.insert(parts, pad .. encodeString(k) .. separator .. encode(value[k], indent, depth + 1))
    end
    return '{' .. newline .. table.concat(parts, ',' .. newline) .. newline .. closePad .. '}'
  end
  error('json: cannot encode value of type ' .. kind)
end

-- Encodes a value as JSON. Pass an indent string (e.g. '  ') for pretty output.
function json.encode(value: any, indent: string?): string
  return encode(value, indent, 0)
end

return json
