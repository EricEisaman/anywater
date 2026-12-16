// ============================================================
// UNDERWATER PRO - 560 lines
// Volumetric shafts + caustics + surface + seabed + dapple
// Based on: MengTo Blue Hour (shaft march), Tidewater caustics,
// Dave Hoskins Tileable Caustic, Seascape / GPU Gems
// Drop-in for Three.js ShaderMaterial / WebGL2
// ============================================================
//
// TUNING:
//  shafts faint -> uShaftGain 3.6 -> 5.0
//  caustics thin -> causticTide smoothstep 0.05-0.22 -> 0.08-0.30
//  bottom dark -> uFogDensity 0.057 -> 0.04
//  surface dark -> surfaceUnderside blue boost *2.5
//  orca teal -> remove CAUSTIC_COL fringe in applyDapple
//  flicker -> do NOT remove fwidth fade in causticTide
//  mobile -> volumetricShafts 26 steps -> 18 steps
//
// ENTRY POINTS:
//  seabedColor() - sand / rock
//  surfaceUnderside() - look up from underwater
//  volumetricShafts() - fullscreen additive shafts
//  applyDapple() - orca / fish
//  waterFragment() - one call fullscreen
// ============================================================

precision highp float;

// ---------------- UNIFORMS ----------------
uniform float uTime;
uniform vec3 uSunDir;
uniform vec3 uCamPos;
uniform vec2 uRes;
uniform float uSurfaceY;
uniform float uSeabedY;
uniform float uFogDensity;
uniform float uCausticStrength;
uniform float uShaftGain;
varying vec3 vWorldPos;
varying vec3 vNormal;
varying vec2 vUv;

// ---------------- CONSTANTS ----------------
const vec3 FOG_COL = vec3(0.08, 0.32, 0.39);
const vec3 SHALLOW_COL = vec3(0.45, 0.65, 0.72);
const vec3 DEEP_COL = vec3(0.02, 0.10, 0.18);
const vec3 CAUSTIC_COL = vec3(0.34, 0.83, 0.72);
const vec3 SHAFT_COL = vec3(0.16, 0.40, 0.47);
const vec3 SAND_A = vec3(0.68, 0.62, 0.45);
const vec3 SAND_B = vec3(0.95, 0.92, 0.76);
const vec3 SUN_WARM = vec3(1.0, 0.8, 0.54);
const vec3 SUN_GLOW = vec3(0.76, 0.335, 0.135);
const float PI = 3.14159265359;
const float TAU = 6.28318530718;

// ---------------- HASH ----------------
float hash11(float p){
  p = fract(p * 0.1031);
  p *= p + 33.33;
  p *= p + p;
  return fract(p);
}
float hash21(vec2 p){
  vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}
vec2 hash22(vec2 p){
  vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.xx + q.yz) * q.zy);
}
vec3 hash33(vec3 p){
  p = fract(p * vec3(0.1031, 0.1030, 0.0973));
  p += dot(p, p.yxz + 33.33);
  return fract((p.xxy + p.yxx) * p.zyx);
}
float hash31(vec3 p){
  p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
  p *= 17.0;
  return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// ---------------- NOISE ----------------
float noise2(vec2 p){
  vec2 a = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float n00 = hash21(a);
  float n10 = hash21(a + vec2(1., 0.));
  float n01 = hash21(a + vec2(0., 1.));
  float n11 = hash21(a + vec2(1., 1.));
  return mix(mix(n00, n10, f.x), mix(n01, n11, f.x), f.y);
}
float noise3(vec3 p){
  vec3 a = floor(p);
  vec3 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float n000 = hash21(a.xy + vec2(hash11(a.z), 0.));
  float n100 = hash21(a.xy + vec2(1., 0.) + vec2(hash11(a.z), 0.));
  float n010 = hash21(a.xy + vec2(0., 1.) + vec2(hash11(a.z), 0.));
  float n110 = hash21(a.xy + vec2(1., 1.) + vec2(hash11(a.z), 0.));
  float n001 = hash21(a.xy + vec2(hash11(a.z + 1.), 0.));
  float n101 = hash21(a.xy + vec2(1., 0.) + vec2(hash11(a.z + 1.), 0.));
  float n011 = hash21(a.xy + vec2(0., 1.) + vec2(hash11(a.z + 1.), 0.));
  float n111 = hash21(a.xy + vec2(1., 1.) + vec2(hash11(a.z + 1.), 0.));
  return mix(
    mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
    mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
    f.z);
}
float fbm2(vec2 p){
  float n = 0.;
  float a = 0.5;
  for(int i = 0; i < 5; i++){
    n += a * noise2(p);
    p = mat2(1.6, -1.2, 1.2, 1.6) * p + 12.27;
    a *= 0.5;
  }
  return n;
}
float fbm3(vec3 p){
  float n = 0.;
  float a = 0.5;
  for(int i = 0; i < 4; i++){
    n += a * noise3(p);
    p = p * 2.03 + vec3(11.3, 7.7, 5.1);
    a *= 0.5;
  }
  return n;
}
float cloud(vec2 p){
  float n = 0.;
  float a = 0.51;
  for(int i = 0; i < 5; i++){
    n += a * noise2(p);
    p = mat2(1.6, -1.2, 1.2, 1.6) * p + 12.27;
    a *= 0.5;
  }
  return n;
}
float ridged2(vec2 p){
  float n = 0.;
  float a = 0.5;
  for(int i = 0; i < 4; i++){
    n += a * (1.0 - abs(noise2(p) * 2.0 - 1.0));
    p = p * 2.1 + 4.7;
    a *= 0.5;
  }
  return n;
}

// ---------------- VORONOI (legacy) ----------------
float voronoiEdge(vec2 x, float t){
  vec2 n = floor(x);
  vec2 f = fract(x);
  float md1 = 8.;
  float md2 = 8.;
  for(int j = -1; j <= 1; j++){
    for(int i = -1; i <= 1; i++){
      vec2 g = vec2(float(i), float(j));
      vec2 o = hash22(n + g);
      o = 0.5 + 0.44 * sin(t + TAU * o);
      vec2 r = g + o - f;
      float d = dot(r, r);
      if(d < md1){ md2 = md1; md1 = d; }
      else if(d < md2){ md2 = d; }
    }
  }
  return smoothstep(0.26, 0.0, sqrt(md2) - sqrt(md1));
}

// ============================================================
// MENGTO SWELL - 4 sines, sparse peaks, not ridges
// ============================================================
float swellField(vec3 p, float t, vec3 sunDir){
  vec3 t1 = normalize(cross(sunDir, vec3(0., 0., 1.)));
  vec3 t2 = cross(sunDir, t1);
  vec2 uv = vec2(dot(p, t1), dot(p, t2)) * 1.3;
  uv += 0.62 * vec2(sin(uv.y * 1.3 + t * 0.29), cos(uv.x * 1.1 - t * 0.24));
  float s = 0.;
  s += sin(dot(uv, vec2(0.86, 0.51)) + t * 0.29);
  s += sin(dot(uv, vec2(-0.42, 0.91)) * 1.23 - t * 0.24);
  s += sin(dot(uv, vec2(0.13, -0.99)) * 0.87 + t * 0.19);
  s += sin(dot(uv, vec2(-0.97, -0.24)) * 1.41 - t * 0.15);
  return s * 0.25;
}
float swellField2(vec3 p, float t, vec3 sunDir){
  float a = swellField(p, t, sunDir);
  float b = swellField(p * 1.7 + vec3(5.2), t * 1.31, sunDir);
  return a * 0.65 + b * 0.35;
}
float shaftFocus(vec3 p, float t, vec3 sunDir){
  float sw = swellField(p, t, sunDir);
  return pow(smoothstep(-0.05, 1.0, sw), 2.0);
}
float shaftFocusWeb(vec3 p, float t, vec3 sunDir){
  float sw = swellField(p, t * 1.35, sunDir);
  float web = pow(1.0 - abs(sw * 1.2), 5.0);
  return web;
}
float shaftFocusSoft(vec3 p, float t, vec3 sunDir){
  float sw = swellField2(p, t, sunDir);
  return smoothstep(-0.2, 0.8, sw);
}

// ============================================================
// TIDEWATER CAUSTICS - warped sines, world pos, fwidth fade
// ============================================================
float causticTide(vec2 p, float t){
  float a = sin(p.x + 0.7 * sin(p.y + t * 0.8));
  float b = sin(p.y * 1.27 - 0.7 * sin(p.x - t * 0.6));
  float fold = abs(a + b * 0.78);
  float px = fwidth(fold);
  float line = 1.0 - smoothstep(0.05, 0.22 + px, fold);
  float fade = 1.0 - smoothstep(0.12, 0.42, px);
  return line * fade;
}
float causticTide2(vec2 p, float t){
  float a = sin(p.x * 0.83 + 0.9 * sin(p.y * 1.1 - t * 0.7));
  float b = sin(p.y * 1.05 + 0.6 * sin(p.x * 0.9 + t * 0.5));
  float fold = abs(a + b * 0.72);
  float px = fwidth(fold);
  float line = 1.0 - smoothstep(0.06, 0.26 + px, fold);
  float fade = 1.0 - smoothstep(0.10, 0.40, px);
  return line * fade;
}
float causticWeb(vec2 uv, float t){
  vec2 q = uv * 1.45;
  float c = causticTide(q, t);
  float c2 = causticTide(q * 1.18 + vec2(3.7, 1.3), t * 1.15);
  float c3 = causticTide2(q * 0.82 - vec2(1.7, 2.9), t * 0.9);
  return clamp(c * 0.55 + c2 * 0.45 + c3 * 0.28, 0., 1.);
}
float causticHoskins(vec2 uv, float t){
  vec2 p = mod(uv * 2.0, 2.0) - 1.0;
  vec2 i = vec2(p);
  float c = 1.0;
  float inten = 0.005;
  for(int n = 0; n < 5; n++){
    float tt = t * (1.0 - (3.5 / float(n + 1)));
    i = p + vec2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
    c += 1.0 / length(vec2(p.x / (sin(i.x + tt) / inten), p.y / (cos(i.y + tt) / inten)));
  }
  c /= 5.0;
  c = 1.17 - pow(c, 1.4);
  return pow(abs(c), 8.0);
}
float causticCombined(vec2 uv, float t){
  float web = causticWeb(uv, t);
  float hosk = causticHoskins(uv * 0.55, t);
  return clamp(web * 0.85 + hosk * 0.55, 0., 1.);
}
vec3 causticRGB(vec2 uv, float t){
  float disp = 0.02;
  float r = causticWeb(uv + vec2(disp, disp * 0.5), t);
  float g = causticWeb(uv, t);
  float b = causticWeb(uv - vec2(disp, disp * 0.5), t);
  return vec3(r, g, b);
}

// ============================================================
// VOLUMETRIC SHAFTS - MengTo 26-step march
// ============================================================
vec3 volumetricShafts(vec3 ro, vec3 rd, float t, vec3 sunDir){
  float mu = max(0., dot(rd, sunDir));
  float total = 0.;
  float wsum = 0.;
  for(int i = 0; i < 26; i++){
    float f = float(i) / 25.;
    float tt = 4.0 + 50.0 * f * f;
    vec3 sp = ro + rd * tt;
    float focus = shaftFocus(sp, t, sunDir);
    float w = exp(-0.06 * tt) * (0.08 + f);
    float surfFade = exp(-0.012 * max(0., uSurfaceY - sp.y));
    float depthFade = exp(-0.02 * max(0., uSurfaceY - sp.y));
    total += focus * w * surfFade * depthFade;
    wsum += w;
  }
  total /= max(0.001, wsum);
  total = mix(total, 0.16, pow(mu, 28.));
  float web = shaftFocusWeb(ro + rd * 8., t, sunDir);
  total *= 0.45 + 0.9 * web;
  return SHAFT_COL * total * uShaftGain;
}
vec3 volumetricShaftsCheap(vec3 ro, vec3 rd, float t, vec3 sunDir){
  float mu = max(0., dot(rd, sunDir));
  float total = 0.;
  float wsum = 0.;
  for(int i = 0; i < 18; i++){
    float f = float(i) / 17.;
    float tt = 4.0 + 50.0 * f * f;
    vec3 sp = ro + rd * tt;
    float focus = shaftFocusSoft(sp, t, sunDir);
    float w = exp(-0.06 * tt) * (0.08 + f);
    total += focus * w;
    wsum += w;
  }
  total /= max(0.001, wsum);
  total = mix(total, 0.16, pow(mu, 28.));
  return SHAFT_COL * total * uShaftGain;
}
float dappleLight(vec3 wp, float t, vec3 sunDir){
  float focus = shaftFocus(wp, t, sunDir);
  float ca = causticWeb(wp.xz * 1.45, t);
  return 0.62 + 1.5 * focus + 0.9 * ca;
}
float dappleLightFull(vec3 wp, float t, vec3 sunDir){
  float focus = shaftFocus(wp, t, sunDir);
  float ca = causticCombined(wp.xz * 1.45, t);
  float soft = shaftFocusSoft(wp, t, sunDir);
  return 0.55 + 1.4 * focus + 0.85 * ca + 0.35 * soft;
}

// ============================================================
// SURFACE - underside + above
// ============================================================
vec3 skyAbove(vec3 d, float t){
  vec3 sunDir = normalize(uSunDir);
  float theta = length(d - sunDir);
  float alt = max(0., d.y);
  float fog = exp(-alt * 4.3);
  float c = cloud(d.xz * vec2(2.4, 2.5) / (alt + 0.14) + t * 0.009);
  vec3 blue = mix(FOG_COL, SHALLOW_COL, fog);
  vec3 glow = SUN_GLOW * exp(-theta * 4.3);
  return (blue + glow) * (.88 + smoothstep(.025, .31, alt) * .79 * (c - .52))
    + SUN_WARM * (.56 * exp(-theta * 22.) + 4. * (1. - smoothstep(.012, .016, theta)));
}
vec3 surfaceUnderside(vec3 ro, vec3 d, float t){
  vec3 sunDir = normalize(uSunDir);
  float depth = uSurfaceY - ro.y;
  float cosCrit = 0.659;
  vec3 shafts = volumetricShafts(ro, d, t, sunDir);
  if(d.y > cosCrit){
    vec3 refr = refract(d, vec3(0., -1., 0.), 1.33);
    if(dot(refr, refr) < 0.01) refr = d;
    float theta = length(refr - sunDir);
    float alt = max(0., refr.y);
    float fog = exp(-alt * 4.3);
    float c = cloud(refr.xz * vec2(2.4, 2.5) / (alt + 0.14) + t * 0.009);
    vec3 blue = mix(FOG_COL, SHALLOW_COL, fog);
    vec3 glow = SUN_GLOW * exp(-theta * 4.3);
    vec3 above = (blue + glow) * (.88 + smoothstep(.025, .31, alt) * .79 * (c - .52))
      + SUN_WARM * (.56 * exp(-theta * 22.) + 4. * (1. - smoothstep(.012, .016, theta)));
    float distToSurf = depth / max(0.15, d.y);
    vec3 trans = exp(-vec3(0.05, 0.02, 0.01) * distToSurf);
    vec3 col = above * trans + FOG_COL * (1. - trans * 0.6);
    col += vec3(1.2, 0.9, 0.6) * pow(max(0., dot(d, sunDir)), 180.) * 2.0 * trans;
    col += shafts * 0.6;
    float ca = causticWeb(d.xz / (0.35 + depth * 0.1) + vec2(t * 0.1), t);
    col += CAUSTIC_COL * ca * 0.43 * trans;
    col += vec3(0.12, 0.72, 0.92) * pow(max(0., dot(d, sunDir)), 2.) * 1.8;
    return col;
  } else {
    vec3 col = FOG_COL * (0.55 + 0.45 * max(0., -d.y)) + FOG_COL * (0.12 + 0.22 * max(0., -d.y));
    col += shafts * 0.8;
    float edge = smoothstep(cosCrit - 0.15, cosCrit, d.y);
    col += vec3(0.10, 0.25, 0.30) * edge * 0.5;
    col += vec3(0.12, 0.72, 0.92) * 0.15;
    return col;
  }
}
float surfaceHeight(vec2 p, float t){
  float h = 0.0;
  h += sin(dot(p, vec2(0.86, 0.51)) * 1.0 + t * 0.9) * 0.22;
  h += sin(dot(p, vec2(-0.42, 0.91)) * 1.23 - t * 0.7) * 0.18;
  h += sin(dot(p, vec2(0.13, -0.99)) * 0.87 + t * 0.55) * 0.14;
  h += sin(dot(p, vec2(-0.97, -0.24)) * 1.41 - t * 0.4) * 0.10;
  h += noise2(p * 2.5 + vec2(t * 0.15, -t * 0.1)) * 0.12;
  h += noise2(p * 5.0 - vec2(t * 0.08)) * 0.05;
  return h;
}
vec3 surfaceNormal(vec2 p, float t){
  float e = 0.12;
  float hC = surfaceHeight(p, t);
  float hX = surfaceHeight(p + vec2(e, 0.0), t);
  float hZ = surfaceHeight(p + vec2(0.0, e), t);
  return normalize(vec3(hC - hX, e * 2.0, hC - hZ));
}
vec3 surfaceRippleNormal(vec2 p, float t){
  vec3 n = surfaceNormal(p, t);
  float detail = noise2(p * 8.0 + t * 0.3);
  n.xz += (detail - 0.5) * 0.18;
  return normalize(n);
}
float fresnelUnderside(vec3 viewDir, vec3 normal, float ior){
  float cosI = clamp(dot(-viewDir, normal), 0., 1.);
  float r0 = pow((1.0 - ior) / (1.0 + ior), 2.0);
  return r0 + (1.0 - r0) * pow(1.0 - cosI, 5.0);
}
vec3 refractSun(vec3 viewDir, vec3 normal, float ior){
  vec3 refr = refract(viewDir, normal, 1.0 / ior);
  if(dot(refr, refr) < 0.01) refr = viewDir;
  return refr;
}

// ============================================================
// SEABED
// ============================================================
vec3 seabedColor(vec3 wp, float t, vec3 sunDir){
  float rip = noise2(wp.xz * 0.8 + vec2(t * 0.05)) * 0.5 + noise2(wp.xz * 2.2 - vec2(t * 0.03)) * 0.5;
  vec3 sand = mix(SAND_A, SAND_B, rip);
  float sandPatch = noise2(wp.xz * 0.15);
  sand = mix(sand, sand * 0.75, smoothstep(0.55, 0.8, sandPatch) * 0.5);
  float focus = shaftFocus(wp, t, sunDir);
  float ca = causticWeb(wp.xz * 1.45, t);
  float ca2 = causticHoskins(wp.xz * 0.8, t);
  vec3 col = sand * (0.6 + 0.8 * max(0., sunDir.y));
  col += CAUSTIC_COL * ca * uCausticStrength * (0.45 + 0.9 * focus);
  col += vec3(1., 1., 0.95) * pow(ca2, 2.) * 0.6;
  col += vec3(0.5, 0.9, 1.) * focus * 0.35;
  float dst = distance(uCamPos, wp);
  float fogF = 1. - exp(-uFogDensity * dst);
  col = mix(col, FOG_COL, fogF * 0.7);
  float h = fbm2(wp.xz * 0.6 + t * 0.02);
  col *= 0.85 + 0.3 * h;
  return col;
}
vec3 seabedColorDetailed(vec3 wp, float t, vec3 sunDir){
  vec3 base = seabedColor(wp, t, sunDir);
  float grain = noise2(wp.xz * 14.0);
  base *= 0.92 + 0.16 * grain;
  float shell = step(0.97, hash21(floor(wp.xz * 3.0)));
  base += vec3(0.9, 0.85, 0.75) * shell * 0.35;
  return base;
}
vec3 rockColor(vec3 wp, float t, vec3 sunDir, vec3 baseCol){
  float n = fbm3(wp * 0.7);
  vec3 col = baseCol * (0.7 + 0.6 * n);
  float ca = causticWeb(wp.xz * 1.45, t);
  col += CAUSTIC_COL * ca * uCausticStrength * 0.7;
  col += vec3(0.5, 0.9, 1.) * shaftFocus(wp, t, sunDir) * 0.25;
  float dst = distance(uCamPos, wp);
  col = mix(col, FOG_COL, (1. - exp(-uFogDensity * dst)) * 0.7);
  return col;
}

// ============================================================
// ORCA / FISH DAPPLE - keep blacks black
// ============================================================
vec3 applyDapple(vec3 albedo, vec3 wp, vec3 normal, float t, vec3 sunDir){
  float dapple = dappleLight(wp, t, sunDir);
  float ndl = max(0., dot(normal, sunDir));
  vec3 key = vec3(1.1, 1.05, 0.95) * (0.35 + 0.65 * ndl);
  vec3 col = albedo * key * dapple;
  float disp = 0.02;
  float rC = causticWeb(wp.xz * 1.45 + vec2(disp, disp * 0.5), t);
  float gC = causticWeb(wp.xz * 1.45, t);
  float bC = causticWeb(wp.xz * 1.45 - vec2(disp, disp * 0.5), t);
  col += vec3(rC, gC, bC) * 0.35 * max(0., ndl);
  float dst = distance(uCamPos, wp);
  col = mix(col, FOG_COL, (1. - exp(-uFogDensity * dst)) * 0.55);
  return col;
}
vec3 applyDappleFull(vec3 albedo, vec3 wp, vec3 normal, float t, vec3 sunDir){
  float dapple = dappleLightFull(wp, t, sunDir);
  float ndl = max(0., dot(normal, sunDir));
  float wrap = pow(max(0., dot(normal, sunDir) * 0.5 + 0.5), 1.5);
  vec3 col = albedo * (0.30 + 0.70 * wrap) * dapple;
  vec3 caRGB = causticRGB(wp.xz * 1.45, t);
  col += caRGB * 0.30 * max(0., ndl);
  float dst = distance(uCamPos, wp);
  col = mix(col, FOG_COL, (1. - exp(-uFogDensity * dst)) * 0.55);
  return col;
}

// ============================================================
// FOG + TONEMAP
// ============================================================
vec3 applyFog(vec3 col, float dst){
  float f = 1. - exp(-uFogDensity * dst);
  return mix(col, FOG_COL, f);
}
vec3 applyFogExp(vec3 col, float dst, vec3 fogCol, float density){
  float f = 1. - exp(-density * dst);
  return mix(col, fogCol, f);
}
vec3 aces(vec3 x){
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0., 1.);
}
vec3 tonemap(vec3 x){
  return pow(aces(x), vec3(0.9));
}
vec3 beerLambert(float dist, vec3 absorb){
  return exp(-absorb * dist);
}
vec3 underwaterAttenuation(float dist){
  vec3 absorb = vec3(0.12, 0.04, 0.025);
  return beerLambert(dist, absorb);
}
vec3 applyBeerLambert(vec3 col, float dist){
  vec3 trans = underwaterAttenuation(dist);
  vec3 scatter = vec3(0.04, 0.22, 0.30);
  return col * trans + scatter * (1.0 - trans) * 0.6;
}
float causticShadow(vec3 wp, float t, vec3 sunDir, float occ){
  float ca = causticWeb(wp.xz * 1.45, t);
  return mix(1.0, ca, occ);
}

// ============================================================
// BUBBLES + SNOW + GOD RAYS
// ============================================================
float bubbleField(vec3 p, float t){
  vec3 q = p * vec3(0.8, 0.35, 0.8);
  q.y += t * 0.35;
  q.x += sin(t * 0.5 + p.y * 0.8) * 0.15;
  float n = noise3(q * 2.0);
  float n2 = noise3(q * 5.0 + vec3(3.1));
  return smoothstep(0.62, 0.78, n * 0.6 + n2 * 0.4);
}
vec3 bubbleColor(vec3 p, float t, vec3 viewDir){
  float b = bubbleField(p, t);
  float rim = pow(1.0 - abs(dot(viewDir, vec3(0., 1., 0.))), 2.0);
  return vec3(0.85, 0.96, 1.0) * b * (0.3 + 0.7 * rim);
}
float snowField(vec3 p, float t, vec3 sunDir){
  vec3 q = p * 0.45;
  q.y += t * 0.12;
  float n = hash21(floor(q.xz * 8.0) + floor(q.y * 8.0));
  float sparkle = step(0.92, n) * (0.5 + 0.5 * sin(t * 2.0 + n * 40.0));
  float shaft = shaftFocus(p, t, sunDir);
  return sparkle * (0.35 + 0.65 * shaft);
}
vec3 snowColor(vec3 p, float t, vec3 sunDir){
  float s = snowField(p, t, sunDir);
  return vec3(0.9, 0.98, 1.0) * s * 0.8;
}
vec3 sunDisk(vec3 rd, vec3 sunDir, float t){
  float mu = max(0., dot(rd, sunDir));
  vec3 col = vec3(0.0);
  col += vec3(1.2, 0.9, 0.6) * pow(mu, 180.0) * 2.0;
  col += SUN_WARM * (0.56 * exp(-(1.0 - mu) * 22.0) + 4.0 * (1.0 - smoothstep(0.012, 0.016, 1.0 - mu)));
  col += vec3(0.25, 0.70, 0.90) * pow(mu, 6.0) * 0.8;
  col += SUN_GLOW * exp(-(1.0 - mu) * 4.3);
  return col;
}
vec3 godRayBloom(vec3 rd, vec3 sunDir){
  float mu = max(0., dot(rd, sunDir));
  return vec3(0.35, 0.85, 1.0) * pow(mu, 28.0) * 0.16;
}
vec3 swayOffset(vec3 pos, float t, float height){
  float sway = sin(t * 0.8 + pos.x * 0.5 + pos.z * 0.3) * 0.15 * height;
  float sway2 = cos(t * 0.6 + pos.z * 0.7) * 0.10 * height;
  return vec3(sway, 0.0, sway2);
}

// ============================================================
// FULL WATER FRAGMENT - one call fullscreen quad
// ============================================================
vec3 waterVolume(vec3 ro, vec3 rd, float t, vec3 sunDir, float maxDist){
  vec3 shafts = volumetricShafts(ro, rd, t, sunDir);
  return applyFog(shafts, maxDist);
}
vec3 waterFragment(vec2 uv, vec3 ro, vec3 rd, float t, vec3 sunDir){
  vec3 col = vec3(0.0);
  col += surfaceUnderside(ro, rd, t);
  col += volumetricShafts(ro, rd, t, sunDir);
  col += sunDisk(rd, sunDir, t);
  col += godRayBloom(rd, sunDir);
  vec3 mid = ro + rd * 6.0;
  col += bubbleColor(mid, t, rd) * 0.25;
  col += snowColor(mid, t, sunDir) * 0.30;
  float dist = length(mid - ro);
  col = applyFog(col, dist);
  return col;
}

// ============================================================

// --- COMPAT: old Swim API -> new pro API ---
float noise(vec2 p){ return noise2(p); }
float noise(vec3 p){ return noise3(p); }
float fbm(vec2 p){ return fbm2(p); }
float shaftSwell(vec3 p, float tt, vec3 sd){ return swellField(p, tt, sd); }
vec3 sky(vec3 d){
  if(cameraPosition.y < 0.0) return surfaceUnderside(cameraPosition, d, t);
  else return skyAbove(d, t);
}
vec3 sea(vec2 p, float tt, inout vec3 n, inout float foam){
  float h = surfaceHeight(p, tt) * 0.55;
  vec3 nn = surfaceNormal(p, tt);
  n = normalize(mix(n, nn, 0.85));
  foam = clamp(0.5 + h, 0., 1.);
  return vec3(p.x, h, p.y);
}
