--!nonstrict
-- Vela logo geometry, loaded from vela/assets/vela-logo.svg (the same file the icon generator
-- uses), so the window logo and the .ico can never drift apart.
--
-- Supports absolute M/L/H/V/C/Q/Z path commands and per-path fill="#RRGGBB" colors.
-- Uses ear-clipping triangulation into GPU Meshes so concave sails render cleanly at any size.

local logo = {}

local SVG_PATH = 'vela/assets/vela-logo.svg'
local CURVE_SEGMENTS = 28

type Point = { number } -- { x, y }

local function parseHexColor(hex: string?): { number }
  if not hex then
    return { 1, 1, 1, 1 }
  end
  local r, g, b = string.match(hex, '^#(%x%x)(%x%x)(%x%x)$')
  if not r then
    return { 1, 1, 1, 1 }
  end
  return {
    tonumber(r, 16) / 255,
    tonumber(g, 16) / 255,
    tonumber(b, 16) / 255,
    1,
  }
end

local function tessellate(d: string): { Point }
  local tokens = {}
  local i = 1
  while i <= #d do
    local c = string.sub(d, i, i)
    if string.find(c, '[MLHVCQZ]') then
      table.insert(tokens, c)
      i += 1
    else
      local s, e = string.find(d, '^-?%d*%.?%d+', i)
      if s and (e > s or string.sub(d, s, e) ~= '.') then
        table.insert(tokens, tonumber(string.sub(d, s, e)))
        i = e + 1
      else
        i += 1
      end
    end
  end

  local points: { Point } = {}
  local cx, cy = 0, 0
  local function add(x: number, y: number)
    local prev = points[#points]
    if prev and math.abs(prev[1] - x) < 1e-4 and math.abs(prev[2] - y) < 1e-4 then
      return
    end
    table.insert(points, { x, y })
  end

  local t = 1
  local cmd = ''
  while t <= #tokens do
    if type(tokens[t]) == 'string' then
      cmd = tokens[t]
      t += 1
      if cmd == 'Z' then
        if #points >= 2 then
          local first, last = points[1], points[#points]
          if math.abs(first[1] - last[1]) < 1e-4 and math.abs(first[2] - last[2]) < 1e-4 then
            table.remove(points)
          end
        end
        continue
      end
    end

    if cmd == 'M' or cmd == 'L' then
      cx, cy = tokens[t], tokens[t + 1]
      t += 2
      add(cx, cy)
      if cmd == 'M' then cmd = 'L' end
    elseif cmd == 'H' then
      cx = tokens[t]
      t += 1
      add(cx, cy)
    elseif cmd == 'V' then
      cy = tokens[t]
      t += 1
      add(cx, cy)
    elseif cmd == 'Q' then
      local qx, qy, x, y = tokens[t], tokens[t + 1], tokens[t + 2], tokens[t + 3]
      t += 4
      for step = 1, CURVE_SEGMENTS do
        local u = step / CURVE_SEGMENTS
        local inv = 1 - u
        add(
          inv * inv * cx + 2 * inv * u * qx + u * u * x,
          inv * inv * cy + 2 * inv * u * qy + u * u * y
        )
      end
      cx, cy = x, y
    elseif cmd == 'C' then
      local x1, y1, x2, y2, x, y = tokens[t], tokens[t + 1], tokens[t + 2], tokens[t + 3], tokens[t + 4], tokens[t + 5]
      t += 6
      for step = 1, CURVE_SEGMENTS do
        local u = step / CURVE_SEGMENTS
        local inv = 1 - u
        local b0 = inv * inv * inv
        local b1 = 3 * inv * inv * u
        local b2 = 3 * inv * u * u
        local b3 = u * u * u
        add(
          b0 * cx + b1 * x1 + b2 * x2 + b3 * x,
          b0 * cy + b1 * y1 + b2 * y2 + b3 * y
        )
      end
      cx, cy = x, y
    else
      error('vela.logo: unsupported path command ' .. tostring(cmd))
    end
  end

  return points
end

local function signedArea(pts: { Point }): number
  local area = 0
  local n = #pts
  for i = 1, n do
    local a = pts[i]
    local b = pts[(i % n) + 1]
    area += a[1] * b[2] - b[1] * a[2]
  end
  return area * 0.5
end

local function cross(a: Point, b: Point, c: Point): number
  return (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1])
end

local function pointInTriangle(p: Point, a: Point, b: Point, c: Point): boolean
  local c1 = cross(a, b, p)
  local c2 = cross(b, c, p)
  local c3 = cross(c, a, p)
  return c1 >= -1e-6 and c2 >= -1e-6 and c3 >= -1e-6
end

-- Ear-clipping triangulation (handles concave polygons cleanly).
-- Returns flat vertex list of { x, y, 0 } triangles.
local function triangulate(points: { Point }): { { number } }
  local pts = {}
  for i = 1, #points do
    pts[i] = points[i]
  end
  -- Normalize to positive signed area (CCW in y-down screen coordinates)
  if signedArea(pts) < 0 then
    for i = 1, math.floor(#pts / 2) do
      pts[i], pts[#pts - i + 1] = pts[#pts - i + 1], pts[i]
    end
  end

  local idx = {}
  for i = 1, #pts do
    idx[i] = i
  end

  local vertices = {}
  local guard = #idx * #idx + 16
  while #idx > 3 and guard > 0 do
    guard -= 1
    local clipped = false
    local n = #idx
    for i = 1, n do
      local prev = pts[idx[((i - 2) % n) + 1]]
      local curr = pts[idx[i]]
      local next = pts[idx[(i % n) + 1]]
      if cross(prev, curr, next) > 1e-6 then
        local hasInside = false
        for j = 1, n do
          local pj = pts[idx[j]]
          if pj ~= prev and pj ~= curr and pj ~= next and pointInTriangle(pj, prev, curr, next) then
            hasInside = true
            break
          end
        end
        if not hasInside then
          table.insert(vertices, { prev[1], prev[2], 0 })
          table.insert(vertices, { curr[1], curr[2], 0 })
          table.insert(vertices, { next[1], next[2], 0 })
          table.remove(idx, i)
          clipped = true
          break
        end
      end
    end
    if not clipped then
      break
    end
  end

  if #idx == 3 then
    local a, b, c = pts[idx[1]], pts[idx[2]], pts[idx[3]]
    table.insert(vertices, { a[1], a[2], 0 })
    table.insert(vertices, { b[1], b[2], 0 })
    table.insert(vertices, { c[1], c[2], 0 })
  end

  return vertices
end

-- Returns { shapes = { { mesh, color } }, minX, minY, width, height } or nil, err
function logo.load()
  local svg = lovr.filesystem.read(SVG_PATH)
  if not svg then
    return nil, 'missing ' .. SVG_PATH
  end

  local minX, minY, width, height = string.match(svg, 'viewBox="([%d%.%-]+)%s+([%d%.%-]+)%s+([%d%.]+)%s+([%d%.]+)"')
  local result = {
    shapes = {},
    minX = tonumber(minX) or 0,
    minY = tonumber(minY) or 0,
    width = tonumber(width) or 200,
    height = tonumber(height) or 200,
  }

  for tag in string.gmatch(svg, '<path[^>]+>') do
    local d = string.match(tag, '%sd="([^"]+)"')
    local fill = string.match(tag, '%sfill="([^"]+)"')
    if d then
      local points = tessellate(d)
      local verts = triangulate(points)
      if #verts >= 3 then
        local mesh = lovr.graphics.newMesh({ { 'VertexPosition', 'vec3' } }, verts)
        table.insert(result.shapes, {
          mesh = mesh,
          color = parseHexColor(fill),
        })
      end
    end
  end

  if #result.shapes == 0 then
    return nil, 'no paths found in ' .. SVG_PATH
  end

  return result
end

-- Draws the logo centered at (x, y) in LÖVR's y-down orthographic pixel space, `size` pixels tall/wide.
function logo.draw(pass, data, x: number, y: number, size: number)
  local scale = size / math.max(data.width, data.height)
  pass:push()
  pass:translate(x, y, 0)
  pass:scale(scale, scale, 1)
  pass:translate(-(data.minX + data.width / 2), -(data.minY + data.height / 2), 0)
  for _, shape in ipairs(data.shapes) do
    pass:setColor(shape.color)
    pass:draw(shape.mesh)
  end
  pass:pop()
end

return logo
