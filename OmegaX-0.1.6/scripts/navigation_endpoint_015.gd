extends RefCounted
## Resumable, exact connector validation. No wall/terrain query is approximated.
var origin := Vector3.ZERO
var links: Array[int] = []
var ready := false
var exhausted := false
var candidates: Array[int] = []
var cursor := 0
var sample := 0
var samples := 0
var destination := Vector3.ZERO
var previous := Vector3.ZERO
var _points: Array[Vector3] = []
var _height: Callable
var _safe: Callable
var _walking: Callable

func configure(at: Vector3, points: Array[Vector3], cached: Array, height: Callable, safe: Callable, walking: Callable) -> void:
 origin = at
 _points = points
 _height = height
 _safe = safe
 _walking = walking
 for link in cached: links.append(int(link))
 ready = not links.is_empty()
 # Keep only the nearest sixteen, without allocating a Dictionary per point.
 var distances: Array[float] = []
 for index in points.size():
  var distance := at.distance_squared_to(points[index])
  if distance >= 130.0 * 130.0: continue
  var insert := distances.bsearch(distance)
  if insert >= 16: continue
  distances.insert(insert, distance)
  candidates.insert(insert, index)
  if candidates.size() > 16:
   candidates.resize(16)
   distances.resize(16)
 exhausted = candidates.is_empty()
 ready = ready or exhausted

func search_more() -> void:
 ready = exhausted

func advance() -> void:
 if ready: return
 if sample == 0:
  if cursor >= candidates.size():
   exhausted = true
   ready = true
   return
  var point := candidates[cursor]
  cursor += 1
  if links.has(point): return
  destination = _points[point]
  if not bool(_walking.call(origin, destination)): return
  samples = maxi(1, ceili(Vector2(destination.x-origin.x, destination.z-origin.z).length() / 0.35))
  previous = origin
  sample = 1
  return
 var point := origin.lerp(destination, float(sample) / samples)
 if not bool(_safe.call(point.x, point.z)):
  sample = 0
  return
 point.y = float(_height.call(point.x, point.z)) + 0.05
 var horizontal := Vector2(point.x-previous.x, point.z-previous.z).length()
 if absf(point.y-previous.y) > maxf(0.45, horizontal*0.9) or not bool(_walking.call(previous, point)):
  sample = 0
  return
 previous = point
 sample += 1
 if sample > samples:
  links.append(candidates[cursor-1])
  sample = 0
  ready = true
