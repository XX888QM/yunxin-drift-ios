import simd

enum RaceRenderShaders {
    struct Frame {
        var camera = matrix_identity_float4x4
        var cars = (matrix_identity_float4x4, matrix_identity_float4x4, matrix_identity_float4x4, matrix_identity_float4x4)
        var lens = SIMD4<Float>(1, 1, 0.1, 0)
        var sun = SIMD4<Float>(0, 1, 0, 0)
        var sunView = SIMD4<Float>(0.5, 0.5, 0, 0)
        var fogColor = SIMD4<Float>(0, 0, 0, 0)
        var fogSun = SIMD4<Float>(0, 0, 0, 8)
        var fogShape = SIMD4<Float>(0, 0.02, 0, 0)
        var gain = SIMD4<Float>(1, 1, 1, 0)
        var lift = SIMD4<Float>(0, 0, 0, 0)
        var shadows = SIMD4<Float>(1, 1, 1, 0)
        var highlights = SIMD4<Float>(1, 1, 1, 0)
        var tone = SIMD4<Float>(1, 1, 0, 0)
        var bloom = SIMD4<Float>(0.8, 0.5, 0.2, 0)
        var motion = SIMD4<Float>(0, 0, 0, 0)
        var detail = SIMD4<Float>(0, 1, 0, 0)
        var wet = SIMD4<Float>(0, 0, 0, 0)
        var limits = SIMD4<Float>(8, 8, 0, 0)
    }

    static let kernels = ["racePrepare", "raceOcclusion", "raceOcclusionBlur", "raceReflection", "raceReflectionBlur",
                          "raceMotion", "raceBright", "raceShrink", "raceGrow", "raceSunProbe", "raceGlow", "raceComposite"]

    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Frame {
        float4x4 camera;
        float4x4 cars[4];
        float4 lens;
        float4 sun;
        float4 sunView;
        float4 fogColor;
        float4 fogSun;
        float4 fogShape;
        float4 gain;
        float4 lift;
        float4 shadows;
        float4 highlights;
        float4 tone;
        float4 bloom;
        float4 motion;
        float4 detail;
        float4 wet;
        float4 limits;
    };

    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    constant float headroom = 0.72;
    constant float skyline = 1500.0;

    static float peak(float3 c) { return max(c.r, max(c.g, c.b)); }
    static float luma(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }
    static float3 expand(float3 c) {
        c = clamp(c, 0.0, 1.0);
        return c / (1.0 - headroom * peak(c));
    }
    static float3 compress(float3 c) { return c / (1.0 + headroom * peak(c)); }
    static float metres(float raw, constant Frame &f) { return f.lens.z / max((raw > 0.0 && raw <= 1.0 ? raw : 0.0) + f.lens.w, 1e-7); }
    static float3 place(float2 uv, float distance, constant Frame &f) {
        float2 n = uv * 2.0 - 1.0;
        return float3(n.x * f.lens.x, -n.y * f.lens.y, -1.0) * distance;
    }
    static float2 screen(float3 p, constant Frame &f) {
        float d = max(-p.z, 0.05);
        return float2(p.x / (d * f.lens.x), -p.y / (d * f.lens.y)) * 0.5 + 0.5;
    }
    static float dots(uint2 id) { return fract(52.9829189 * fract(dot(float2(id), float2(0.06711056, 0.00583715)))); }
    static float tile(uint2 id) {
        constexpr uchar order[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
        return (float(order[(id.y & 3) * 4 + (id.x & 3)]) + 0.5) / 16.0;
    }
    static bool onCar(float3 p, constant Frame &f) {
        int count = int(f.limits.w);
        for (int i = 0; i < count; i++) {
            float3 q = (f.cars[i] * float4(p, 1.0)).xyz;
            if (abs(q.x) < 1.24 && abs(q.z) < 2.72 && q.y > 0.045 && q.y < 2.02) return true;
        }
        return false;
    }
    static float hash(float2 p) {
        float3 q = fract(float3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }
    static float cloud(float2 p) {
        float2 cell = floor(p), t = fract(p);
        t = t * t * (3.0 - 2.0 * t);
        return mix(mix(hash(cell), hash(cell + float2(1, 0)), t.x),
                   mix(hash(cell + float2(0, 1)), hash(cell + float2(1, 1)), t.x), t.y);
    }

    kernel void racePrepare(texture2d<float, access::sample> source [[texture(0)]],
                            depth2d<float, access::read> depth [[texture(1)]],
                            texture2d<float, access::write> color [[texture(2)]],
                            texture2d<float, access::write> reach [[texture(3)]],
                            constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        uint2 size = uint2(color.get_width(), color.get_height());
        if (id.x >= size.x || id.y >= size.y) return;
        float2 uv = (float2(id) + 0.5) / float2(size);
        uint2 full = uint2(depth.get_width(), depth.get_height());
        uint2 near = min(uint2(uv * float2(full)), full - 1);
        uint2 back = uint2(max(int2(near) - 1, 0));
        float raw = max(max(depth.read(near), depth.read(back)), max(depth.read(uint2(near.x, back.y)), depth.read(uint2(back.x, near.y))));
        float d = metres(raw, f);
        color.write(float4(expand(source.sample(smooth, uv).rgb), 1.0), id);
        reach.write(float4(d < 60.0 && onCar(place(uv, d, f), f) ? -d : d), id);
    }

    struct Patch { float3 p; float3 n; float d; };

    static Patch patch(texture2d<float, access::read> reach, uint2 id, int stride, constant Frame &f) {
        int2 size = int2(reach.get_width(), reach.get_height()), at = int2(id);
        float2 cell = 1.0 / float2(size);
        int2 low = max(at - stride, 0), high = min(at + stride, size - 1);
        float c = abs(reach.read(id).x);
        float l = abs(reach.read(uint2(low.x, at.y)).x), r = abs(reach.read(uint2(high.x, at.y)).x);
        float t = abs(reach.read(uint2(at.x, low.y)).x), b = abs(reach.read(uint2(at.x, high.y)).x);
        Patch out;
        out.d = c;
        out.p = place((float2(at) + 0.5) * cell, c, f);
        float3 across = abs(r - c) < abs(c - l) ? place((float2(high.x, at.y) + 0.5) * cell, r, f) - out.p
                                                : out.p - place((float2(low.x, at.y) + 0.5) * cell, l, f);
        float3 up = abs(t - c) < abs(c - b) ? place((float2(at.x, low.y) + 0.5) * cell, t, f) - out.p
                                            : out.p - place((float2(at.x, high.y) + 0.5) * cell, b, f);
        float3 n = cross(across, up);
        out.n = n / max(length(n), 1e-9);
        return out;
    }

    kernel void raceOcclusion(texture2d<float, access::read> reach [[texture(0)]],
                              texture2d<float, access::write> target [[texture(1)]],
                              constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        int2 size = int2(target.get_width(), target.get_height());
        if (int(id.x) >= size.x || int(id.y) >= size.y) return;
        if (abs(reach.read(id).x) > 90.0) { target.write(float4(1), id); return; }
        Patch at = patch(reach, id, 1, f);
        float radius = f.detail.y * (1.0 + at.d * 0.02);
        float pixels = clamp(radius * float(size.y) * 0.5 / (f.lens.y * at.d), 3.0, float(size.y) * 0.12);
        float taps = f.limits.x, turn = tile(id) * 6.2831853, sum = 0.0;
        float slack = 0.012 + at.d * 0.0016;
        for (float i = 0.5; i < taps; i += 1.0) {
            float share = i / taps, angle = share * 6.2831853 * 3.0 + turn;
            int2 spot = clamp(int2(float2(id) + 0.5 + float2(cos(angle), sin(angle)) * share * pixels), int2(0), size - 1);
            float3 v = place((float2(spot) + 0.5) / float2(size), abs(reach.read(uint2(spot)).x), f) - at.p;
            float span = length(v), falloff = saturate(1.0 - span / radius);
            sum += falloff * saturate((dot(v, at.n) - slack) / (span + 0.03));
        }
        float open = saturate(1.0 - sum * 3.1 / taps);
        target.write(float4(mix(open, 1.0, smoothstep(45.0, 90.0, at.d))), id);
    }

    kernel void raceOcclusionBlur(texture2d<float, access::read> source [[texture(0)]],
                                  texture2d<float, access::read> reach [[texture(1)]],
                                  texture2d<float, access::write> target [[texture(2)]],
                                  uint2 id [[thread_position_in_grid]]) {
        int2 size = int2(target.get_width(), target.get_height());
        if (int(id.x) >= size.x || int(id.y) >= size.y) return;
        float d = abs(reach.read(id).x), sum = 0.0, total = 0.0;
        if (d > 90.0) { target.write(float4(1), id); return; }
        for (int y = -1; y <= 2; y++) {
            for (int x = -1; x <= 2; x++) {
                uint2 spot = uint2(clamp(int2(id) + int2(x, y), int2(0), size - 1));
                float w = 1.0 / (0.04 + abs(abs(reach.read(spot).x) - d) / (0.02 * d + 0.05));
                sum += source.read(spot).x * w;
                total += w;
            }
        }
        target.write(float4(sum / total), id);
    }

    kernel void raceReflection(texture2d<float, access::read> reach [[texture(0)]],
                               texture2d<float, access::sample> color [[texture(1)]],
                               texture2d<float, access::write> target [[texture(2)]],
                               constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        int2 size = int2(target.get_width(), target.get_height());
        if (int(id.x) >= size.x || int(id.y) >= size.y) return;
        float stored = reach.read(id).x;
        Patch at = patch(reach, id, 2, f);
        float3 world = (f.camera * float4(at.p, 1.0)).xyz;
        float3 facing = (f.camera * float4(at.n, 0.0)).xyz;
        float ground = smoothstep(0.90, 0.97, facing.y) * step(world.y, f.camera[3].y - 0.45) * (1.0 - smoothstep(110.0, 190.0, at.d));
        if (stored < 0.0 && (stored < -60.0 || facing.y < 0.985)) ground = 0.0;
        if (ground < 0.01) { target.write(float4(0), id); return; }
        float pools = cloud(world.xz * 0.21) * 0.62 + cloud(world.xz * 0.83 + 17.0) * 0.38;
        float film = mix(1.0, mix(0.34, 1.0, smoothstep(0.44, 0.62, pools)), f.wet.y) * f.wet.x * ground;
        float3 up = normalize((transpose(f.camera) * float4(0, 1, 0, 0)).xyz);
        float3 n = normalize(mix(at.n, up, 0.65));
        float3 look = normalize(at.p), ray = reflect(look, n);
        float t = 0.24 + dots(id) * 0.24, last = 0.0, found = -1.0, before = 0.0;
        float2 uv = screen(at.p, f), end = uv;
        int steps = int(f.wet.z);
        for (int i = 0; i < steps; i++) {
            float3 q = at.p + ray * t;
            if (q.z > -0.2) break;
            float2 spot = screen(q, f);
            if (any(spot < 0.0) || any(spot > 1.0)) break;
            end = spot;
            float gap = -q.z - abs(reach.read(uint2(spot * float2(size))).x);
            if (gap > 0.0 && before <= 0.0 && gap < 0.05 + t * 0.26) { found = t; break; }
            before = gap;
            last = t;
            t *= 1.24;
        }
        if (found > 0.0) {
            float low = last, high = found;
            for (int i = 0; i < 4; i++) {
                float half_ = (low + high) * 0.5;
                float3 q = at.p + ray * half_;
                float2 spot = screen(q, f);
                if (-q.z > abs(reach.read(uint2(clamp(spot, 0.0, 0.9999) * float2(size))).x)) { high = half_; end = spot; } else { low = half_; }
            }
        }
        float edge = smoothstep(0.0, 0.06, end.y) * smoothstep(0.0, 0.05, min(end.x, 1.0 - end.x));
        float cosine = saturate(dot(-look, n));
        float fresnel = 0.035 + 0.965 * pow(1.0 - cosine, 5.0);
        float3 seen = min(color.sample(smooth, end).rgb, 4.0) * mix(0.35, 1.0, edge);
        target.write(float4(seen * fresnel * film * f.wet.w, film), id);
    }

    kernel void raceReflectionBlur(texture2d<float, access::sample> source [[texture(0)]],
                                   texture2d<float, access::read> reach [[texture(1)]],
                                   texture2d<float, access::write> target [[texture(2)]],
                                   constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        uint2 size = uint2(target.get_width(), target.get_height());
        if (id.x >= size.x || id.y >= size.y) return;
        float2 cell = 1.0 / float2(size), uv = (float2(id) + 0.5) * cell;
        float4 centre = source.read(id);
        if (centre.a < 0.004) { target.write(float4(0), id); return; }
        float spread = mix(0.052, 0.020, smoothstep(0.3, 0.85, centre.a / max(f.wet.x, 0.01))) * f.lens.y * 2.3;
        float jitter = dots(id) - 0.5, total = 0.0;
        float3 sum = float3(0);
        for (int i = -7; i <= 7; i++) {
            float share = (float(i) + jitter) / 7.5;
            float2 spot = uv + float2(cell.x * (fract(float(i) * 0.618 + jitter) - 0.5) * 5.0, share * spread);
            float4 c = source.sample(smooth, spot);
            float w = (1.0 - share * share) * step(0.004, c.a);
            sum += c.rgb * w;
            total += w;
        }
        target.write(float4(sum / max(total, 1e-4), centre.a), id);
    }

    kernel void raceMotion(texture2d<float, access::sample> color [[texture(0)]],
                           texture2d<float, access::read> reach [[texture(1)]],
                           texture2d<float, access::write> target [[texture(2)]],
                           constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        uint2 size = uint2(target.get_width(), target.get_height());
        if (id.x >= size.x || id.y >= size.y) return;
        float2 uv = (float2(id) + 0.5) / float2(size);
        float d = abs(reach.read(id).x);
        float2 travel = uv - screen(place(uv, d, f) + f.motion.xyz, f);
        float span = length(travel);
        travel *= min(1.0, f.motion.w / max(span, 1e-6));
        span = min(span, f.motion.w) * float(size.x) * 2.0;
        if (span < 0.6) { target.write(float4(color.read(id).rgb, 0), id); return; }
        int2 low = max(int2(id) - 1, 0), high = min(int2(id) + 1, int2(size) - 1);
        float here = 1.0 / d;
        float left = here - 1.0 / abs(reach.read(uint2(low.x, id.y)).x), right = 1.0 / abs(reach.read(uint2(high.x, id.y)).x) - here;
        float above = here - 1.0 / abs(reach.read(uint2(id.x, low.y)).x), below = 1.0 / abs(reach.read(uint2(id.x, high.y)).x) - here;
        float2 slope = float2(abs(left) < abs(right) ? left : right, abs(above) < abs(below) ? above : below) * float2(size);
        float taps = clamp(ceil(span / 5.0), 5.0, f.limits.y), jitter = dots(id);
        float hidden = mix(1.0, 0.3, smoothstep(14.0, 44.0, span));
        float4 sum = float4(0);
        for (float i = 0.0; i < taps; i += 1.0) {
            float2 step_ = travel * ((i + jitter) / taps - 0.5), spot = uv + step_;
            float seen = reach.read(min(uint2(clamp(spot, 0.0, 1.0) * float2(size)), size - 1)).x;
            float expected = max(here + dot(slope, step_), 0.0);
            float w = step(0.0, seen) * mix(hidden, 1.0, smoothstep(0.62, 0.86, (1.0 / abs(seen) + 0.003) / (expected + 0.003)));
            sum += float4(color.sample(smooth, spot).rgb, 1.0) * w;
        }
        target.write(float4(sum.a > 0.2 ? sum.rgb / sum.a : color.read(id).rgb, span), id);
    }

    kernel void raceBright(texture2d<float, access::sample> source [[texture(0)]],
                           texture2d<float, access::write> target [[texture(1)]],
                           constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        if (id.x >= target.get_width() || id.y >= target.get_height()) return;
        float2 uv = (float2(id) + 0.5) / float2(target.get_width(), target.get_height());
        float2 px = 1.0 / float2(source.get_width(), source.get_height());
        float3 sum = float3(0);
        float total = 0.0;
        for (int i = 0; i < 4; i++) {
            float3 c = source.sample(smooth, uv + px * float2(i & 1 ? 1 : -1, i & 2 ? 1 : -1)).rgb;
            float w = 1.0 / (1.0 + peak(c));
            sum += c * w;
            total += w;
        }
        sum /= total;
        float level = peak(compress(sum)), knee = max(f.bloom.z, 0.01);
        float soft = clamp(level - f.bloom.x + knee, 0.0, 2.0 * knee);
        float keep = max(level - f.bloom.x, soft * soft / (4.0 * knee)) / max(level, 1e-4);
        target.write(float4(sum * saturate(keep * 2.2), 1), id);
    }

    kernel void raceShrink(texture2d<float, access::sample> source [[texture(0)]],
                           texture2d<float, access::write> target [[texture(1)]], uint2 id [[thread_position_in_grid]]) {
        if (id.x >= target.get_width() || id.y >= target.get_height()) return;
        float2 uv = (float2(id) + 0.5) / float2(target.get_width(), target.get_height());
        float2 px = 1.0 / float2(source.get_width(), source.get_height());
        float3 c = source.sample(smooth, uv).rgb * 4.0;
        c += source.sample(smooth, uv + px * float2(-1.5, -1.5)).rgb + source.sample(smooth, uv + px * float2(1.5, -1.5)).rgb;
        c += source.sample(smooth, uv + px * float2(-1.5, 1.5)).rgb + source.sample(smooth, uv + px * float2(1.5, 1.5)).rgb;
        target.write(float4(c / 8.0, 1), id);
    }

    static float3 tent(texture2d<float, access::sample> source, float2 uv) {
        float2 px = 1.0 / float2(source.get_width(), source.get_height());
        float3 c = source.sample(smooth, uv).rgb * 4.0;
        c += (source.sample(smooth, uv + px * float2(1, 0)).rgb + source.sample(smooth, uv - px * float2(1, 0)).rgb) * 2.0;
        c += (source.sample(smooth, uv + px * float2(0, 1)).rgb + source.sample(smooth, uv - px * float2(0, 1)).rgb) * 2.0;
        c += source.sample(smooth, uv + px).rgb + source.sample(smooth, uv - px).rgb;
        c += source.sample(smooth, uv + px * float2(1, -1)).rgb + source.sample(smooth, uv + px * float2(-1, 1)).rgb;
        return c / 16.0;
    }

    kernel void raceGrow(texture2d<float, access::sample> small [[texture(0)]],
                         texture2d<float, access::read> level [[texture(1)]],
                         texture2d<float, access::write> target [[texture(2)]], uint2 id [[thread_position_in_grid]]) {
        if (id.x >= target.get_width() || id.y >= target.get_height()) return;
        float2 uv = (float2(id) + 0.5) / float2(target.get_width(), target.get_height());
        target.write(float4(mix(level.read(id).rgb, tent(small, uv), 0.58), 1), id);
    }

    kernel void raceSunProbe(texture2d<float, access::read> reach [[texture(0)]],
                             device float *seen [[buffer(1)]],
                             constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        if (id.x > 0 || id.y > 0) return;
        float2 size = float2(reach.get_width(), reach.get_height());
        float open = 0.0;
        for (int i = 0; i < 24; i++) {
            float share = (float(i) + 0.5) / 24.0, angle = share * 6.2831853 * 5.0;
            float2 spot = f.sunView.xy + float2(cos(angle) * size.y / size.x, sin(angle)) * sqrt(share) * 0.028;
            if (all(spot > 0.0) && all(spot < 1.0)) open += step(skyline, abs(reach.read(uint2(spot * size)).x));
        }
        float goal = open / 24.0 * f.sunView.z;
        seen[0] = clamp(seen[0], 0.0, 1.0) + (goal - clamp(seen[0], 0.0, 1.0)) * 0.16;
        float solid = 0.0;
        for (int i = 0; i < 64; i++) {
            float2 spot = (float2(i & 7, i >> 3) + 0.5) / 8.0;
            solid += step(abs(reach.read(uint2(spot * size)).x), skyline);
        }
        seen[1] = solid;
    }

    kernel void raceGlow(texture2d<float, access::sample> small [[texture(0)]],
                         texture2d<float, access::read> level [[texture(1)]],
                         texture2d<float, access::read> reach [[texture(2)]],
                         texture2d<float, access::write> target [[texture(3)]],
                         constant float *seen [[buffer(1)]],
                         constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        if (id.x >= target.get_width() || id.y >= target.get_height()) return;
        float2 size = float2(target.get_width(), target.get_height());
        float2 uv = (float2(id) + 0.5) / size;
        float3 c = mix(level.read(id).rgb, tent(small, uv), 0.58) * f.bloom.y;
        if (f.sunView.z > 0.0 && f.sun.w > 0.0) {
            float2 aspect = float2(size.x / size.y, 1.0);
            float away = length((uv - f.sunView.xy) * aspect);
            float3 tint = f.fogSun.rgb / max(peak(f.fogSun.rgb), 0.01);
            float shaft = 0.0;
            if (f.limits.z > 0.0 && away < 1.5) {
                float jitter = dots(id);
                uint2 fine = uint2(reach.get_width(), reach.get_height());
                for (int i = 0; i < 12; i++) {
                    float2 spot = mix(uv, f.sunView.xy, (float(i) + jitter) / 12.0);
                    float gap = length((spot - f.sunView.xy) * aspect);
                    if (all(spot > 0.0) && all(spot < 1.0)) shaft += step(skyline, abs(reach.read(uint2(spot * float2(fine))).x)) * exp(-gap * 5.0);
                }
                shaft *= exp(-away * 2.2) * 0.026 * f.limits.z;
            }
            float open = seen[0];
            float halo = exp(-away * 6.0) * 0.42 + exp(-away * 24.0) * 1.5;
            c += tint * (halo * open + shaft * f.sunView.z) * f.sun.w;
            if (f.sunView.w > 0.0 && open > 0.01) {
                float2 axis = float2(0.5) - f.sunView.xy;
                float3 ghosts = float3(0);
                constexpr float along[4] = {0.62, 1.28, 1.62, 2.15};
                constexpr float wide[4] = {0.035, 0.085, 0.045, 0.16};
                for (int i = 0; i < 4; i++) {
                    float r = length((uv - f.sunView.xy - axis * along[i]) * aspect) / wide[i];
                    float disc = smoothstep(1.0, 0.72, r) * (0.35 + 0.65 * r * r);
                    ghosts += disc * mix(tint, i & 1 ? float3(0.35, 0.75, 1.0) : float3(1.0, 0.62, 0.35), 0.55) * (0.08 / (1.0 + float(i) * 0.35));
                }
                float streak = exp(-abs(uv.y - f.sunView.y) * 95.0) * exp(-abs(uv.x - f.sunView.x) * 3.2) * 0.11;
                c += (ghosts + tint * streak) * open * f.sunView.w;
            }
        }
        target.write(float4(c, 1), id);
    }

    static float4 fogging(float3 way, float d, bool sky, constant Frame &f) {
        float lean = way.y * f.fogShape.y;
        float reach = max(0.0, (sky ? 6000.0 : d) - f.fogShape.x);
        float span = abs(lean * reach) < 1e-3 ? reach : (1.0 - exp(-clamp(lean * reach, -12.0, 40.0))) / lean;
        float lift = exp(-clamp((f.camera[3].y - f.fogShape.w) * f.fogShape.y, -1.0, 6.0));
        float amount = min(1.0 - exp(-f.fogColor.w * lift * span), f.fogShape.z);
        if (sky) amount *= f.shadows.w;
        float facing = saturate(dot(way, f.sun.xyz));
        float glow = pow(facing, f.fogSun.w) * 0.85 + pow(facing, 2.0) * 0.15;
        return float4(mix(f.fogColor.rgb, f.fogSun.rgb, saturate(glow)), amount);
    }

    kernel void raceComposite(texture2d<float, access::sample> source [[texture(0)]],
                              texture2d<float, access::write> target [[texture(1)]],
                              depth2d<float, access::read> depth [[texture(2)]],
                              texture2d<float, access::read> reach [[texture(3)]],
                              texture2d<float, access::read> occlusion [[texture(4)]],
                              texture2d<float, access::sample> reflection [[texture(5)]],
                              texture2d<float, access::read> motion [[texture(6)]],
                              texture2d<float, access::sample> glow [[texture(7)]],
                              constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        uint2 full = uint2(target.get_width(), target.get_height());
        if (id.x >= full.x || id.y >= full.y) return;
        float2 uv = (float2(id) + 0.5) / float2(full), away = uv - 0.5;
        float raw = depth.read(min(id, uint2(depth.get_width(), depth.get_height()) - 1));
        float d = metres(raw, f);
        bool sky = d > skyline;
        float3 p = place(uv, d, f);
        float3 c = source.sample(smooth, uv).rgb;
        float rim = smoothstep(0.30, 0.62, length(away * float2(1.0, 0.8)));
        if (f.detail.z * rim > 0.02) {
            float2 shift = away * f.detail.z * rim * 0.011;
            c.r = source.sample(smooth, uv + shift).r;
            c.b = source.sample(smooth, uv - shift).b;
        }
        c = expand(c);
        bool blurred = f.motion.w > 0.0 && !(d < 60.0 && onCar(p, f)), shaded = f.detail.x > 0.0 && d < 90.0;
        if (blurred || shaded) {
            int2 size = int2(reach.get_width(), reach.get_height());
            float2 at = uv * float2(size) - 0.5;
            int2 base = int2(floor(at));
            float2 t = at - float2(base);
            float sum = 0.0, total = 0.0, weight = 0.0, near = 0.0;
            float4 streak = float4(0);
            for (int i = 0; i < 4; i++) {
                int2 step_ = int2(i & 1, i >> 1);
                uint2 spot = uint2(clamp(base + step_, int2(0), size - 1));
                float share = (step_.x ? t.x : 1.0 - t.x) * (step_.y ? t.y : 1.0 - t.y), seen = reach.read(spot).x, apart = abs(abs(seen) - d);
                if (shaded) {
                    float w = (share + 0.02) / (0.02 + apart / (0.03 * d + 0.05));
                    sum += occlusion.read(spot).x * w;
                    total += w;
                }
                if (blurred) {
                    float w = share * mix(1.0, 0.2, smoothstep(0.08, 0.3, apart / d));
                    streak += motion.read(spot) * w;
                    weight += w;
                    near += step(seen, 0.0) * share;
                }
            }
            streak /= max(weight, 1e-4);
            if (blurred && streak.a > 0.6) c = mix(c, streak.rgb, smoothstep(0.6, 3.0, streak.a) * saturate(1.0 - near * 1.6));
            if (shaded) {
                float shade = mix(1.0, sum / total, f.detail.x);
                c *= mix(shade, 1.0, smoothstep(1.0, 2.6, peak(c)) * 0.7);
            }
        }
        if (f.wet.x > 0.0) {
            float2 soft = 0.8 / float2(reflection.get_width(), reflection.get_height());
            float4 mirror = (reflection.sample(smooth, uv + soft) + reflection.sample(smooth, uv - soft)
                             + reflection.sample(smooth, uv + float2(soft.x, -soft.y)) + reflection.sample(smooth, uv + float2(-soft.x, soft.y))) * 0.25;
            if (mirror.a > 0.0) c = c * (1.0 - 0.42 * mirror.a * f.wet.y) * (1.0 - 0.3 * mirror.a) + mirror.rgb;
        }
        if (f.gain.w > 0.0 && d < 120.0) {
            float beam = 0.0;
            for (int i = 0; i < int(f.limits.w); i++) {
                float3 q = (f.cars[i] * float4(p, 1.0)).xyz;
                float ahead = q.z - 2.1;
                if (ahead <= 0.0) continue;
                float side = q.x / (1.0 + ahead * 0.34);
                beam += exp(-side * side) * smoothstep(0.0, 6.0, ahead) * exp(-ahead / 24.0) * smoothstep(1.7 + ahead * 0.02, 0.5, q.y) * (i == 0 ? 1.0 : 0.6);
            }
            beam = min(beam, 1.4) * f.gain.w;
            c = c * (1.0 + float3(3.6, 3.35, 2.9) * beam) + float3(0.042, 0.038, 0.031) * beam;
        }
        if (f.fogColor.w > 0.0) {
            float4 air = fogging(normalize((f.camera * float4(p, 0.0)).xyz), length(p), sky, f);
            c = mix(c, air.rgb, air.a);
        }
        c += glow.sample(smooth, uv).rgb;
        c = compress(c * f.gain.rgb);
        float y = luma(c);
        c *= mix(f.shadows.rgb, f.highlights.rgb, smoothstep(0.02, 0.62, y));
        c = max(c + f.lift.rgb * (1.0 - y), 0.0);
        y = max(luma(c), 1e-5);
        float lit = 0.18 * pow(y / 0.18, f.tone.x);
        c *= lit / y;
        float vivid = 1.0 - min(c.r, min(c.g, c.b)) / max(peak(c), 1e-4);
        float keep = mix(f.tone.y, 1.0, vivid * vivid) * (1.0 - 0.3 * smoothstep(0.7, 1.2, lit));
        c = max(mix(float3(lit), c, keep), 0.0);
        c = select(c, 0.78 + 0.22 * (1.0 - exp(-(c - 0.78) / 0.22)), c > 0.78);
        float2 lens = away * float2(1.15, 1.0);
        c *= 1.0 - f.tone.z * smoothstep(0.34, 0.84, length(lens));
        float noise = hash(float2(id) + f.detail.w) + hash(float2(id.yx) + f.detail.w + 61.7) - 1.0;
        float grain = 1.0 / 255.0 + f.tone.w * (1.0 - smoothstep(0.25, 0.9, y));
        c += noise * grain * 2.2 * pow(max(c, 0.0004), float3(0.545));
        target.write(float4(saturate(c), 1), id);
    }
    """
}
