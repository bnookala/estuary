// Run with node research/FlightHorizon/Coverage.mjs. No Metal or host checkout required.
// Window Seat 26e07e8, CruiseRender captures at t=0, seed 93180043, B789 aft right.
// Repeat each pose at three heights. Sample pixel centres inside the outer glass,
// ignoring the wing, clouds, terrain relief and antialiasing at the edge of the trim.
// The denominator for coverage and mean clarity is all pane rays hitting the sea.
// Clarity is Cabin's clear-air ground weight, including zeros past the fade.
// It excludes any additional haze baked into the incoming Estuary image.

const width = 1920, height = 1080
const earth = 6_371_000, extinction = 0.000012
const { abs, cos, exp, hypot, max, min, PI, sin, sqrt, tan } = Math
const degree = PI / 180

// WindowPose yaw and pitch include the neutral seat offsets (-7.1°, -6.4°).
// At magnification 3.6 the eye is at full lean and optical zoom is 1.8.
// tilt (radians), mapping.xy and eye lift (m) are from CruiseScenery.Projection
// after AirframeMotion. The Day and Night cameras coincide.
const views = [
  { name: 'Opening', yaw: -7.1, pitch: -24.4, lean: 0.53, zoom: 1,
    tilt: 0.42448628, mapping: [1.5212306, 0.051565908], lift: 5.049 },
  { name: 'Day/Night', yaw: -43.1, pitch: -37.4, lean: 1, zoom: 1.8,
    tilt: 0.6334469, mapping: [2.7554994, 0.08309601], lift: 5.0335 }
]

function smoothstep(t) {
  const x = max(0, min(1, t))
  return x * x * (3 - 2 * x)
}

function paneRays(view) {
  const yaw = view.yaw * degree, pitch = view.pitch * degree
  const tanY = 0.62 / view.zoom
  const reach = smoothstep(view.lean / 0.62)
  const z = 0.05 + 0.33 * (1 - view.lean) ** 2
  const eyeX = 0.025 * view.yaw / 46 * reach - z * tan(yaw)
  const eyeY = 0.036 * view.pitch / 46 * reach - z * tan(pitch) / cos(yaw)
  const [c, s] = view.mapping
  const up = cos(view.tilt) / hypot(c, s)
  const rays = new Float64Array(width * height)
  let count = 0
  for (let row = 0; row < height; row++) {
    const v = (1 - 2 * (row + 0.5) / height) * tanY
    const along = cos(pitch) - v * sin(pitch)
    const y = sin(pitch) + v * cos(pitch)
    for (let column = 0; column < width; column++) {
      const u = (2 * (column + 0.5) - width) * tanY / height
      const x = sin(yaw) * along + u * cos(yaw)
      const forward = cos(yaw) * along - u * sin(yaw)
      if (forward <= 0.05) continue
      // Cabin.outerPane projects onto a 230 × 330 mm opening with 80 mm corners.
      const dx = abs(eyeX + (z + 0.05) * x / forward) - (0.115 - 0.080)
      const dy = abs(eyeY + (z + 0.05) * y / forward) - (0.165 - 0.080)
      if (max(0, dx) ** 2 + max(0, dy) ** 2 > 0.080 ** 2) continue
      // Rotate the lens back to the level camera. Only the world's vertical
      // component matters for a radially symmetric surface and range test.
      rays[count++] = (-sin(view.tilt) + up * (c * v - s * u)) / sqrt(1 + u * u + v * v)
    }
  }
  return rays.subarray(0, count)
}

function measure(view, feet, rays) {
  const h = feet * 0.3048 + view.lift // sea level makes eye height equal to AGL
  const bands = [
    ['current', 6900, 13800],
    ['6–10×', 6 * h, 10 * h],
    ['8–14×', 8 * h, 14 * h],
    ['10–18×', 10 * h, 18 * h],
    ['8–14× cap 150', 8 * h, min(14 * h, 150000)],
    ['8–14× cap 85/150', min(8 * h, 85000), min(14 * h, 150000)]
  ].map(([name, start, end]) => ({ name, start, end, hits: 0, clarity: 0 }))
  const horizonSquared = 2 * h / earth
  let ground = 0
  for (const y of rays) {
    // Use the same parabolic sea approximation as Cabin.cruiseRange.
    // Extinction follows slant distance, the final fade follows horizontal range.
    if (y >= -sqrt(horizonSquared)) continue
    ground++
    const slant = 2 * h / (-y + sqrt(y * y - horizonSquared))
    const range = slant * sqrt(1 - y * y)
    const air = exp(-slant * extinction)
    for (const band of bands) {
      if (range >= band.end) continue
      band.hits++
      band.clarity += air * (1 - smoothstep((range - band.start) / (band.end - band.start)))
    }
  }
  const percent = n => (100 * n / ground).toFixed(2)
  for (const band of bands) {
    console.log([view.name, feet, rays.length, ground, band.name, Math.round(band.start),
      Math.round(band.end), percent(band.hits), percent(band.clarity)].join('\t'))
  }
}

console.log('pose\tfeet\tpane rays\tsea rays\tfade\tstart m\tend m\tcoverage %\tmean clarity %')
for (const view of views) {
  const rays = paneRays(view)
  for (const feet of [21000, 35000, 40000]) measure(view, feet, rays)
}
