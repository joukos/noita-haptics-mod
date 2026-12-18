-- Output smoothing per channel.
--   rise: seconds to glide from 0 to full (linear); 0 = instant
--   fall: seconds to fade most of the way down (exponential); 0 = instant
local M = {}

function M.new()
  return { value = 0 }
end

function M.step(state, target, dt, rise, fall)
  local v = state.value
  if target > v then
    if rise and rise > 0 then
      v = math.min(target, v + dt / rise)
    else
      v = target
    end
  elseif target < v then
    if fall and fall > 0 then
      v = target + (v - target) * math.exp(-dt * 3 / fall)
      if v - target < 0.005 then v = target end
    else
      v = target
    end
  end
  state.value = v
  return v
end

return M
