// A slab of black ice with something frozen inside.
//
// Flat on purpose: no ray marching, one pass, so it stays cheap on integrated
// graphics. Depth comes from parallax: every layer slides by how deep it is
// as the light moves.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec2 uLight;   // 0..1 across the slab, eased towards the pointer
uniform float uTime;   // seconds, only used for the slow drift of the snow
uniform float uFreeze; // 0 clear water .. 1 frozen
uniform sampler2D uGlyph; // white on black, square

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

vec2 hash2(vec2 p) { return vec2(hash(p), hash(p + 17.17)); }

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cloud(vec2 p) {
  return noise(p) * 0.55 + noise(p * 2.1 + 3.7) * 0.3 + noise(p * 4.3 + 9.1) * 0.15;
}

// Distance to the nearest crack of a broken sheet, and which plate this is.
vec2 plates(vec2 p) {
  vec2 cell = floor(p);
  vec2 inside = fract(p);
  vec2 nearest = vec2(0.0);
  vec2 owner = vec2(0.0);
  float best = 8.0;
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      vec2 g = vec2(float(x), float(y));
      vec2 r = g + hash2(cell + g) - inside;
      float d = dot(r, r);
      if (d < best) {
        best = d;
        nearest = r;
        owner = cell + g;
      }
    }
  }
  float edge = 8.0;
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      vec2 g = vec2(float(x), float(y));
      vec2 r = g + hash2(cell + g) - inside;
      vec2 to = r - nearest;
      if (dot(to, to) > 0.0001) {
        edge = min(edge, dot(0.5 * (nearest + r), normalize(to)));
      }
    }
  }
  return vec2(edge, hash(owner));
}

float glyph(vec2 uv) {
  if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return 0.0;
  return texture(uGlyph, uv).r;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / uSize;
  float aspect = uSize.x / uSize.y;
  vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5);
  vec2 light = vec2((uLight.x - 0.5) * aspect, uLight.y - 0.5);
  vec2 lean = light * 0.10;

  // The surface: long gentle swells and a few fine scratches.
  float e = 0.012;
  float h = cloud(p * 2.2);
  vec2 slope = vec2(cloud(p * 2.2 + vec2(e, 0.0)) - h,
                    cloud(p * 2.2 + vec2(0.0, e)) - h) / e;
  vec2 bend = slope * 0.010;

  float toLight = length(p - light);
  float pool = exp(-toLight * toLight * 5.0);

  // Deep to shallow.
  vec3 color = vec3(0.012 + 0.05 * exp(-toLight * 2.2));

  // Milky veins far down.
  float vein = cloud((p + bend - lean * 1.5) * 3.0 + 11.0);
  color += smoothstep(0.52, 0.86, vein) * (0.035 + 0.12 * pool);

  // Two broken sheets inside the slab. Each plate catches the light at its own
  // angle, so some flash as it passes.
  for (int i = 0; i < 2; i++) {
    float depth = i == 0 ? 1.15 : 0.55;
    float scale = i == 0 ? 2.1 : 3.4;
    vec2 q = (p + bend * depth - lean * depth) * scale + float(i) * 7.3;
    q += (vec2(noise(q * 2.3), noise(q * 2.3 + 5.1)) - 0.5) * 0.22;
    vec2 plate = plates(q);
    float angle = plate.y * 6.2831;
    float flash = max(0.0, dot(normalize(light - p + 0.001), vec2(cos(angle), sin(angle))));
    color += pow(flash, 9.0) * pool * (i == 0 ? 0.10 : 0.16);
    float line = 1.0 - smoothstep(0.0, i == 0 ? 0.030 : 0.018, plate.x);
    float seam = smoothstep(0.35, 0.75, noise(q * 0.9 + 21.0));
    color += line * seam * uFreeze * (0.05 + 0.75 * pool) * (i == 0 ? 0.5 : 0.8);
  }

  // The mark, caught between them: soft shadow, body, and a lit edge.
  float box = 0.92;
  vec2 g = (p + bend * 0.9 - lean * 0.8) / box + 0.5;
  float body = glyph(g);
  float shade = glyph(g - vec2(0.016, 0.022) - lean * 0.16);
  color *= 1.0 - 0.7 * shade * (1.0 - body);
  vec2 rim = normalize(light - p + 0.001) * 0.006;
  float edge = clamp(body - glyph(g + rim), 0.0, 1.0);
  float grain = 0.82 + 0.18 * cloud(p * 9.0);
  color = mix(color, vec3((0.30 + 0.62 * pool) * grain), body * (0.72 + 0.28 * uFreeze));
  color += edge * (0.35 + 0.9 * pool);

  // Bubbles that never made it out.
  vec2 b = (p - lean * 0.35) * vec2(26.0, 15.0);
  vec2 bc = floor(b);
  float bubble = hash(bc + 3.0);
  if (bubble > 0.93) {
    vec2 at = fract(b) - 0.25 - 0.5 * hash2(bc);
    at.x *= 15.0 / 26.0;
    float r = 0.03 + 0.07 * hash(bc + 8.0);
    float ring = smoothstep(r, r * 0.72, length(at)) - smoothstep(r * 0.72, r * 0.4, length(at));
    color += ring * (0.10 + 0.5 * pool);
  }

  // Snow drifting under the ice, slower the harder it is frozen.
  vec2 s = (p - lean * 0.2) * 20.0 + vec2(uTime * 0.05, -uTime * 0.22);
  vec2 sc = floor(s);
  if (hash(sc + 40.0) > 0.90) {
    float flake = length(fract(s) - 0.2 - 0.6 * hash2(sc + 1.0));
    color += (1.0 - smoothstep(0.02, 0.07, flake)) * 0.35 * (0.4 + pool);
  }

  // The polished top: a broad sheen and a tight glare, broken up by the
  // swells and by scratches that ring the light the way they do on real glass.
  float sheen = exp(-pow(toLight + dot(slope, vec2(0.05)), 2.0) * 3.0);
  color += sheen * 0.055;
  float glare = exp(-pow(length(p - light + slope * 0.035), 2.0) * 90.0);
  color += glare * 0.42;
  vec2 radial = normalize(p - light + 0.0001);
  float scratch = noise(vec2(atan(radial.y, radial.x) * 60.0, toLight * 3.0));
  color += pow(scratch, 7.0) * exp(-toLight * 6.0) * 0.28;

  // Melts into the page below, and keeps banding away.
  float fade = smoothstep(1.0, 0.72, uv.y);
  color *= fade;
  color += (hash(frag) - 0.5) / 255.0;
  fragColor = vec4(clamp(color, 0.0, 1.0) * 1.0, 1.0);
}