import CBlocFugeur
import Darwin
import Foundation
import Metal
import MetalKit
import AppKit
import ImageIO
import simd

struct GPUInstance {
    var model: float4x4
    var color: SIMD4<Float>
    var mat: SIMD4<Float>
}

struct GPUUniforms {
    var viewProj: float4x4
    var lightVP: float4x4
    var camera: SIMD4<Float>
    var lightDir: SIMD4<Float>
    var lightColor: SIMD4<Float>
    var fillDir: SIMD4<Float>
    var fillColor: SIMD4<Float>
    var rimColor: SIMD4<Float>
    var params: SIMD4<Float>
    var palA: SIMD4<Float>
    var palB: SIMD4<Float>
    var palC: SIMD4<Float>
    var palD: SIMD4<Float>
}

struct UIVertex {
    var xy: SIMD2<Float>
    var uv: SIMD2<Float>
    var color: SIMD4<Float>
}

private func mat4(_ m: [Float]) -> float4x4 {
    float4x4(columns: (
        SIMD4(m[0], m[1], m[2], m[3]),
        SIMD4(m[4], m[5], m[6], m[7]),
        SIMD4(m[8], m[9], m[10], m[11]),
        SIMD4(m[12], m[13], m[14], m[15])
    ))
}

private func trs(_ x: Float, _ y: Float, _ z: Float, _ rx: Float, _ ry: Float, _ rz: Float, _ sx: Float, _ sy: Float, _ sz: Float) -> float4x4 {
    var m = [Float](repeating: 0, count: 16)
    m.withUnsafeMutableBufferPointer { bf_mat4_trs($0.baseAddress, x, y, z, rx, ry, rz, sx, sy, sz) }
    return mat4(m)
}

private func mulMat(_ a: [Float], _ b: [Float]) -> [Float] {
    var out = [Float](repeating: 0, count: 16)
    a.withUnsafeBufferPointer { ap in
        b.withUnsafeBufferPointer { bp in
            out.withUnsafeMutableBufferPointer { bf_mat4_mul($0.baseAddress, ap.baseAddress, bp.baseAddress) }
        }
    }
    return out
}

private func look(_ eye: [Float], _ target: [Float], _ up: [Float]) -> [Float] {
    var m = [Float](repeating: 0, count: 16)
    eye.withUnsafeBufferPointer { e in
        target.withUnsafeBufferPointer { t in
            up.withUnsafeBufferPointer { u in
                m.withUnsafeMutableBufferPointer {
                    bf_mat4_look_at($0.baseAddress, e.baseAddress, t.baseAddress, u.baseAddress)
                }
            }
        }
    }
    return m
}

private func perspective(_ fov: Float, _ aspect: Float, _ near: Float, _ far: Float) -> [Float] {
    var m = [Float](repeating: 0, count: 16)
    m.withUnsafeMutableBufferPointer { bf_mat4_perspective($0.baseAddress, fov, aspect, near, far) }
    return m
}

private func ortho(_ width: Float, _ height: Float, _ near: Float, _ far: Float) -> [Float] {
    var m = [Float](repeating: 0, count: 16)
    m[0] = 2 / width
    m[5] = 2 / height
    m[10] = 1 / (near - far)
    m[14] = near / (near - far)
    m[15] = 1
    return m
}

private let metalSource = """
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float4x4 viewProj;
    float4x4 lightVP;
    float4 camera;
    float4 lightDir;
    float4 lightColor;
    float4 fillDir;
    float4 fillColor;
    float4 rimColor;
    float4 params;
    float4 palA;
    float4 palB;
    float4 palC;
    float4 palD;
};
struct Instance {
    float4x4 model;
    float4 color;
    float4 mat;
};
struct VIn {
    float3 pos [[attribute(0)]];
    float3 nrm [[attribute(1)]];
};
struct VOut {
    float4 pos [[position]];
    float3 world;
    float3 nrm;
    float3 local;
    float3 center;
    float4 color;
    float4 mat;
};
struct GOut {
    float4 color [[color(0)]];
    float4 normd [[color(1)]];
};

constant float2 kPoisson[8] = {
    float2(-0.61, 0.35), float2(0.31, 0.72), float2(0.82, 0.12), float2(0.18, -0.55),
    float2(-0.28, -0.82), float2(-0.85, -0.18), float2(0.55, -0.28), float2(-0.12, 0.22)
};

float D_GGX(float NoH, float a) {
    float a2 = a * a;
    float d = (NoH * a2 - NoH) * NoH + 1.0;
    return a2 / max(3.14159265 * d * d, 1e-5);
}
float G_Schlick(float NoV, float NoL, float a) {
    float k = (a + 1.0);
    k = (k * k) * 0.125;
    float gv = NoV / (NoV * (1.0 - k) + k);
    float gl = NoL / (NoL * (1.0 - k) + k);
    return gv * gl;
}
float3 F_Schlick(float HoV, float3 F0) {
    return F0 + (1.0 - F0) * pow(saturate(1.0 - HoV), 5.0);
}
float3 hueShift(float3 c, float deg) {
    float a = deg * 0.01745329251;
    float s = sin(a), co = cos(a);
    float3 k = float3(0.57735);
    return c * co + cross(k, c) * s + k * dot(k, c) * (1.0 - co);
}

float3 gelWarp(float3 p, float time, float phase, float thrust) {
    float w = sin(time * 8.2 + p.y * 6.4 + phase);
    float w2 = cos(time * 6.3 + p.x * 5.1 + phase * 1.3);
    p.x += w * 0.055 * (0.35 + abs(p.y));
    p.z += w2 * 0.042;
    p.y += sin(time * 9.4 + p.z * 4.2) * 0.030;
    p.y += p.y * thrust * 0.55;
    p.x *= 1.0 - thrust * 0.14;
    p.z *= 1.0 - thrust * 0.20;
    return p;
}

float4 placeInstance(float3 lp, float3 nrm, constant Uniforms &u, Instance it, thread float3 &wn) {
    float kind = it.mat.z;
    float4 w;
    if (kind > 10.5 && kind < 12.5) {
        float3 center = it.model[3].xyz;
        float sx = length(it.model[0].xyz);
        float sy = length(it.model[1].xyz);
        float3 toCam = u.camera.xyz - center;
        float3 fwd = length(toCam) > 1e-4 ? normalize(toCam) : float3(0.0, 0.0, 1.0);
        float3 upv = float3(0.0, 1.0, 0.0);
        if (abs(dot(upv, fwd)) > 0.96) upv = float3(1.0, 0.0, 0.0);
        float3 right = normalize(cross(upv, fwd));
        upv = cross(fwd, right);
        w = float4(center + right * lp.x * sx + upv * lp.y * sy, 1.0);
        wn = fwd;
        return w;
    }
    w = it.model * float4(lp, 1.0);
    wn = (it.model * float4(nrm, 0.0)).xyz;
    if (kind > 2.5 && kind < 3.5) {
        float thrust = saturate(it.mat.y);
        if (thrust > 0.001) {
            float3 c = it.model[3].xyz;
            float3 rel = w.xyz - c;
            w.y += rel.y * thrust * 0.85;
            w.x = c.x + (w.x - c.x) * (1.0 - 0.16 * thrust);
            w.z = c.z + (w.z - c.z) * (1.0 - 0.20 * thrust);
            w.y += sin(u.params.x * 17.0 + rel.y * 6.0) * thrust * 0.045;
            wn.y *= 1.0 / (1.0 + thrust * 0.85);
        }
    }
    return w;
}

vertex VOut cubeVS(VIn in [[stage_in]], constant Uniforms &u [[buffer(1)]], const device Instance *inst [[buffer(2)]], uint iid [[instance_id]]) {
    Instance it = inst[iid];
    float kind = it.mat.z;
    float3 lp = in.pos;
    float3 nrm = in.nrm;
    if (kind > 2.5 && kind < 3.5) {
        float thrust = saturate(it.mat.y);
        float phase = it.model[3].x * 2.7 + it.model[3].z;
        lp = gelWarp(lp, u.params.x, phase, thrust);
        nrm.x += sin(u.params.x * 8.2 + lp.y * 6.0) * 0.22 * (0.35 + thrust);
        nrm = normalize(nrm);
    }
    float3 wn;
    float4 w = placeInstance(lp, nrm, u, it, wn);
    VOut o;
    o.pos = u.viewProj * w;
    o.world = w.xyz;
    o.nrm = wn;
    o.local = in.pos;
    o.center = it.model[3].xyz;
    o.color = it.color;
    o.mat = it.mat;
    return o;
}
vertex VOut shadowVS(VIn in [[stage_in]], constant Uniforms &u [[buffer(1)]], const device Instance *inst [[buffer(2)]], uint iid [[instance_id]]) {
    Instance it = inst[iid];
    float kind = it.mat.z;
    float3 lp = in.pos;
    float3 nrm = in.nrm;
    if (kind > 2.5 && kind < 3.5) {
        lp = gelWarp(lp, u.params.x, it.model[3].x * 2.7 + it.model[3].z, saturate(it.mat.y));
    }
    float3 wn;
    float4 w = placeInstance(lp, nrm, u, it, wn);
    VOut o;
    o.pos = u.lightVP * w;
    o.world = w.xyz;
    o.nrm = wn;
    o.local = in.pos;
    o.center = it.model[3].xyz;
    o.color = it.color;
    o.mat = it.mat;
    return o;
}

float vfxSlot(float kind) {
    if (kind > 2.5 && kind < 3.5) return 0.0;
    if (kind > 9.5 && kind < 10.5) return 2.0;
    if (kind > 8.5 && kind < 9.5) return 3.0;
    if (kind > 6.5 && kind < 8.5) return 1.0;
    return -1.0;
}

float4 vfxTex(texture2d<float> atlas, float slot, float map, float2 uv) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 p = float2((map + saturate(uv.x)) / 4.0, (slot + saturate(uv.y)) / 4.0);
    return atlas.sample(s, p);
}

float4 flipSample(texture2d<float> tex, float2 uv, float time, float fps) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float cols = 8.0;
    float rows = 2.0;
    float n = cols * rows;
    float idx = floor(fmod(max(time, 0.0) * fps, n));
    float col = fmod(idx, cols);
    float row = floor(idx / cols);
    float2 cell = (float2(col, row) + saturate(uv)) / float2(cols, rows);
    return tex.sample(s, cell);
}

fragment GOut cubePS(VOut i [[stage_in]], constant Uniforms &u [[buffer(1)]], depth2d<float> shadowMap [[texture(0)]], texture2d<float> vfxPbr [[texture(1)]], texture2d<float> vfxFire [[texture(2)]], texture2d<float> vfxSmoke [[texture(3)]]) {
    float3 n = normalize(i.nrm);
    float3 v = normalize(u.camera.xyz - i.world);
    float3 l = normalize(u.lightDir.xyz);
    float NoL = saturate(dot(n, l));
    float NoV = saturate(dot(n, v));
    float3 h = normalize(l + v);
    float rough = clamp(i.mat.x, 0.045, 1.0);
    float metal = saturate(i.mat.y);
    float3 albedo = max(i.color.rgb, float3(0.0));
    float3 F0 = mix(float3(0.04), albedo, metal);
    float a = rough * rough;
    float3 F = F_Schlick(saturate(dot(h, v)), F0);
    float3 spec = D_GGX(saturate(dot(n, h)), a) * G_Schlick(NoV, NoL, rough) * F / max(4.0 * NoV * NoL, 1e-3);
    float3 kd = (1.0 - F) * (1.0 - metal);
    float shade = 1.0;
    if (i.mat.w >= 0.0) {
        float4 lc = u.lightVP * float4(i.world, 1.0);
        float3 p = lc.xyz / max(lc.w, 1e-4);
        float2 suv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
        float sz = p.z - 0.0025;
        if (suv.x > 0.0 && suv.y > 0.0 && suv.x < 1.0 && suv.y < 1.0 && sz > 0.0 && sz < 1.0) {
            constexpr sampler cmp(coord::normalized, filter::linear, address::clamp_to_edge, compare_func::less);
            float acc = 0.0;
            for (int k = 0; k < 8; k++) acc += shadowMap.sample_compare(cmp, suv + kPoisson[k] * 0.0022, sz);
            shade = mix(0.38, 1.0, acc / 8.0);
        }
    }
    float3 direct = (kd * albedo * (1.0 / 3.14159265) + spec) * u.lightColor.rgb * NoL * shade;
    float3 fillL = normalize(u.fillDir.xyz);
    float3 fill = albedo * u.fillColor.rgb * saturate(dot(n, fillL));
    float rim = pow(saturate(1.0 - NoV), 2.5);
    float cavity = mix(0.62, 1.0, saturate(n.y * 0.55 + 0.45));
    float well = mix(0.78, 1.0, saturate(i.world.y / 21.0));
    float ao = cavity * well;
    if (i.mat.w > 0.0) ao *= saturate(i.mat.w);
    float3 col = (direct + fill + albedo * 0.07 + u.rimColor.rgb * rim) * ao;
    col += albedo * max(i.color.a, 0.0);
    if (u.params.w > 0.5) col = hueShift(col, u.params.y * 0.35);
    GOut o;
    float kind = i.mat.z;
    if (kind > 10.5 && kind < 12.5) {
        /* Panneau feu (12) ou fumée (11), face caméra. Flipbook 8×2, sinon pastille. */
        bool fire = kind > 11.5;
        float2 uv = i.local.xy + 0.5;
        float4 s = float4(0.0);
        if (fire && vfxFire.get_width() > 8) s = flipSample(vfxFire, uv, u.params.x, 12.0);
        if (!fire && vfxSmoke.get_width() > 8) s = flipSample(vfxSmoke, uv, u.params.x, 8.0);
        if (fire) {
            float heat = max(s.a, max(s.r, max(s.g, s.b)));
            if (vfxFire.get_width() <= 8) heat = saturate(1.0 - length(i.local.xy) * 1.7);
            float3 hot = float3(1.0, 0.92, 0.45);
            float3 flame = albedo * heat + hot * pow(saturate(heat), 2.0) * 0.55;
            o.color = float4(flame, 1.0);
        } else {
            float cover = s.a;
            float shade = max(s.r, max(s.g, s.b));
            if (vfxSmoke.get_width() <= 8) {
                cover = saturate(1.0 - length(i.local.xy) * 1.45) * saturate(i.color.a + 0.25);
                shade = 1.0;
            }
            o.color = float4(albedo * max(shade, 0.35), cover);
        }
        o.normd = float4(n * 0.5 + 0.5, length(u.camera.xyz - i.world));
        return o;
    }
    if (kind > 6.5) {
        /* 7 sphère vomi, 8 larme vomi, 9 goutte de gelée, 10 grumeau / flaque. */
        float3 qp = i.local;
        bool tear = kind > 7.5 && kind < 8.5;
        bool lump = kind > 9.5;
        if (tear) {
            float t = saturate(i.local.y * 0.9 + 0.55);
            qp.xz /= max(0.12, mix(0.28, 0.50, t));
            qp.y = (i.local.y + 0.08) / 0.58;
        } else {
            qp /= 0.50;
            if (lump) {
                qp.x += 0.08 * sin(qp.y * 9.0 + qp.z * 6.0);
                qp.z += 0.06 * cos(qp.x * 8.0);
            }
        }
        float d = min(length(qp), 1.0);
        float3 nw = i.world - i.center;
        float nlen = length(nw);
        float3 sn = nlen > 1e-5 ? nw / nlen : normalize(i.nrm);
        if (dot(sn, v) < 0.0) sn = -sn;
        float ndv = saturate(dot(sn, v));
        float slot = vfxSlot(kind);
        float2 duv = fract(i.local.xy * 0.5 + 0.5 + float2(0.0, u.params.x * 0.06));
        if (slot >= 0.0 && vfxPbr.get_width() > 8) {
            float4 nr = vfxTex(vfxPbr, slot, 1.0, duv);
            if (nr.a > 0.5) {
                float3 ts = nr.xyz * 2.0 - 1.0;
                sn = normalize(sn + float3(ts.x, ts.y, 0.0) * 0.28);
                ndv = saturate(dot(sn, v));
            }
        }
        float3 glow;
        float alpha;
        if (lump) {
            glow = albedo * (0.55 + 0.9 * ndv) * (0.72 + 0.28 * ndv);
            glow += float3(1.0, 0.95, 0.85) * pow(ndv, 16.0) * 0.55;
            alpha = saturate((1.0 - d) * 1.5) * 0.92;
        } else if (kind > 8.5) {
            glow = albedo * (0.42 + 1.05 * ndv);
            glow += float3(0.85, 0.95, 1.0) * pow(ndv, 22.0);
            glow += albedo * pow(1.0 - ndv, 1.8) * 0.55;
            alpha = saturate((1.0 - d) * 1.6) * 0.80;
        } else {
            glow = albedo * (0.40 + 0.90 * ndv) + albedo * max(i.color.a, 0.0);
            glow += float3(0.15, 0.55, 0.10) * pow(1.0 - ndv, 1.4);
            glow += float3(1.0) * pow(ndv, 18.0) * 0.35;
            alpha = saturate((1.0 - d) * 1.7) * (tear ? 0.72 : 0.88);
        }
        o.color = float4(glow, max(alpha, 0.22));
        o.normd = float4(sn * 0.5 + 0.5, length(u.camera.xyz - i.world));
        return o;
    } else if (kind > 5.5) {
        /* Fantôme fil de fer : non éclairé, alpha variable (color.a). */
        o.color = float4(albedo, saturate(i.color.a));
    } else if (kind > 4.5) {
        /* Matériau non éclairé : parois du puits restent noir franc. */
        o.color = float4(albedo, 1.0);
    } else if (kind > 2.5 && kind < 3.5) {
        /* Gélatine du générique : mêmes teintes que les éclats, volume translucide. */
        float2 guv = fract(i.local.xz * 0.5 + 0.5 + float2(u.params.x * 0.03, 0.0));
        float3 gn = n;
        float roughG = rough;
        if (vfxPbr.get_width() > 8) {
            float4 alb = vfxTex(vfxPbr, 0.0, 0.0, guv);
            float4 nr = vfxTex(vfxPbr, 0.0, 1.0, guv);
            float4 rg = vfxTex(vfxPbr, 0.0, 2.0, guv);
            if (alb.a > 0.5) {
                float luma = dot(alb.rgb, float3(0.299, 0.587, 0.114));
                albedo *= mix(0.88, 1.12, saturate(luma));
            }
            if (nr.a > 0.5) {
                float3 ts = nr.xyz * 2.0 - 1.0;
                gn = normalize(n + float3(ts.x, ts.y, 0.0) * 0.30);
            }
            if (rg.a > 0.5) roughG = saturate(rg.r);
        }
        float NoLg = saturate(dot(gn, l));
        float NoVg = saturate(dot(gn, v));
        float3 hg = normalize(l + v);
        float fres = pow(saturate(1.0 - NoVg), 2.05);
        float spark = saturate(i.color.a);
        float specG = pow(saturate(dot(gn, hg)), mix(48.0, 16.0, roughG));
        float3 gel = albedo * (0.34 + 0.66 * (0.30 + 0.70 * NoLg));
        gel += float3(0.62, 0.86, 1.0) * fres * 0.95;
        gel += float3(0.10, 0.18, 0.28) * (1.0 - NoLg) * 0.40;
        gel += float3(0.85, 0.95, 1.0) * (spark * 0.65 + specG * 0.55);
        gel *= mix(0.78, 1.0, shade);
        float alpha = mix(0.58, 0.90, saturate(fres * 0.65 + NoLg * 0.22 + spark * 0.2));
        o.color = float4(gel, alpha);
        o.normd = float4(gn * 0.5 + 0.5, length(u.camera.xyz - i.world));
        return o;
    } else if (kind > 1.5 && kind < 2.5) {
        /* Glace pilée : fresnel, spéculaire, translucidité, givre. */
        float fres = pow(saturate(1.0 - NoV), 1.55);
        float spark = saturate(i.color.a);
        float3 iceCol = albedo * (0.28 + 0.72 * (0.32 + 0.68 * NoL)) + spec * 1.75;
        iceCol += float3(0.62, 0.86, 1.0) * fres * 0.95;
        iceCol += float3(0.10, 0.18, 0.28) * (1.0 - NoL) * 0.40;
        iceCol += float3(0.85, 0.95, 1.0) * spark;
        iceCol *= mix(0.72, 1.0, shade);
        float alpha = mix(0.56, 0.94, saturate(fres * 0.7 + NoL * 0.25 + spark));
        o.color = float4(iceCol, alpha);
    } else if (kind > 0.5 && kind < 1.5) {
        o.color = float4(albedo * (0.45 + 0.55 * NoL) + spec * 0.3, 0.30);
    } else {
        o.color = float4(col, 1.0);
    }
    o.normd = float4(n * 0.5 + 0.5, length(u.camera.xyz - i.world));
    return o;
}

struct FsOut { float4 pos [[position]]; float2 uv; };
vertex FsOut fsVS(uint id [[vertex_id]]) {
    float2 p = float2(float((id << 1) & 2), float(id & 2));
    FsOut o;
    o.pos = float4(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0);
    /* p vaut (0,0), (2,0), (0,2) : sur l'écran, uv doit aller de 0 à 1, pas 0 à 0,5.
       L'ancien « p * 0.5 » ne montrait que le quart supérieur gauche du puits,
       agrandi, décalé à droite et en grande partie invisible. */
    o.uv = p;
    return o;
}
fragment GOut bgPS(FsOut i [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
    /* Ciel bleu crépuscule calme (hors puits). Couleurs linéaires pré-corrigées
       pour le tonemap + gamma du composite, afin d'obtenir en sRGB
       un haut ~#3A6EA5 et un bas un peu plus sombre ~#2A4E7A, sans gris. */
    float2 uv = i.uv;
    /* Fond noir franc (demande Julien) : plus de ciel bleu ni de bande verte. */
    float3 col = float3(0.0) * saturate(uv.y);
    col += u.params.x * 0.0;
    GOut o;
    o.color = float4(col, 0.0);
    o.normd = float4(0.5, 0.5, 1.0, 90.0);
    return o;
}

fragment float4 ssaoPS(FsOut i [[stage_in]], texture2d<float> normd [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 texel = 1.0 / float2(normd.get_width(), normd.get_height());
    float d0 = normd.sample(s, i.uv).a;
    if (d0 > 70.0) return float4(1.0);
    float occ = 0.0;
    for (int k = 0; k < 12; k++) {
        float2 off = kPoisson[k % 8] * (16.0 + float(k) * 2.0) * texel;
        float d1 = normd.sample(s, i.uv + off).a;
        float diff = d0 - d1;
        if (diff > 0.05 && diff < 2.2) occ += 1.0;
    }
    float ao = 1.0 - occ * (0.55 / 12.0);
    return float4(ao, ao, ao, 1.0);
}

fragment float4 brightPS(FsOut i [[stage_in]], texture2d<float> hdr [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float3 c = hdr.sample(s, i.uv).rgb;
    float m = max(c.r, max(c.g, c.b));
    return float4(c * smoothstep(0.82, 1.45, m), 1.0);
}

fragment float4 blurPS(FsOut i [[stage_in]], texture2d<float> src [[texture(0)]], constant float4 &dir [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 texel = dir.xy / float2(src.get_width(), src.get_height());
    float w0 = 0.227027;
    float w1 = 0.1945946;
    float w2 = 0.1216216;
    float w3 = 0.054054;
    float w4 = 0.016216;
    float3 acc = src.sample(s, i.uv).rgb * w0;
    acc += src.sample(s, i.uv + texel * 1.4).rgb * w1;
    acc += src.sample(s, i.uv - texel * 1.4).rgb * w1;
    acc += src.sample(s, i.uv + texel * 3.2).rgb * w2;
    acc += src.sample(s, i.uv - texel * 3.2).rgb * w2;
    acc += src.sample(s, i.uv + texel * 5.4).rgb * w3;
    acc += src.sample(s, i.uv - texel * 5.4).rgb * w3;
    acc += src.sample(s, i.uv + texel * 7.6).rgb * w4;
    acc += src.sample(s, i.uv - texel * 7.6).rgb * w4;
    return float4(acc, 1.0);
}

fragment float4 compositePS(FsOut i [[stage_in]], texture2d<float> hdr [[texture(0)]], texture2d<float> bloom [[texture(1)]], texture2d<float> ao [[texture(2)]], constant Uniforms &u [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float4 h = hdr.sample(s, i.uv);
    /* Ciel (alpha 0, écrit par bgPS) : dégradé sRGB direct, sans tonemap
       ni bloom — c'est le tonemap qui grisait le bleu crépuscule. */
    if (h.a < 0.05) {
        if (u.palA.w > 1.5) {
            /* Menu principal : dégradé vertical bleu poudre très doux (haut plus clair,
               bas plus foncé), interpolation continue + dither triangulaire anti-bandes. */
            float t = saturate(i.uv.y);
            float3 top = float3(0.831, 0.898, 0.941); /* #D4E5F0 bleu poudre pâle */
            float3 mid = float3(0.773, 0.839, 0.894); /* #C5D6E4 */
            float3 bot = float3(0.718, 0.784, 0.847); /* #B7C8D8 */
            float3 sky = (t < 0.5) ? mix(top, mid, smoothstep(0.0, 1.0, t * 2.0)) : mix(mid, bot, smoothstep(0.0, 1.0, (t - 0.5) * 2.0));
            float2 q = i.pos.xy;
            float n1 = fract(sin(dot(q, float2(12.9898, 78.233))) * 43758.5453);
            float n2 = fract(sin(dot(q + 17.0, float2(39.3468, 11.135))) * 24634.6345);
            sky += float3((n1 + n2 - 1.0) / 255.0);
            return float4(sky, 1.0);
        }
        /* Fond noir franc (partie, options, etc.). */
        return float4(0.0, 0.0, 0.0, 1.0);
    }
    float occ = ao.sample(s, i.uv).r;
    float3 scene = h.rgb * mix(1.0, saturate(occ), saturate(h.a));
    scene += bloom.sample(s, i.uv).rgb * 0.36;
    scene += float3(saturate(u.params.z) * 0.55);
    scene = scene / (scene + float3(1.0));
    scene = pow(max(scene, float3(0.0)), float3(0.4545));
    return float4(scene, 1.0);
}

struct UIIn {
    float2 pos [[attribute(0)]];
    float2 uv [[attribute(1)]];
    float4 col [[attribute(2)]];
};
struct UIOut { float4 pos [[position]]; float2 uv; float4 col; };
vertex UIOut uiVS(UIIn in [[stage_in]], constant float2 &screen [[buffer(1)]]) {
    UIOut o;
    float2 ndc;
    ndc.x = (in.pos.x / screen.x) * 2.0 - 1.0;
    ndc.y = 1.0 - (in.pos.y / screen.y) * 2.0;
    o.pos = float4(ndc, 0.0, 1.0);
    o.uv = in.uv;
    o.col = in.col;
    return o;
}
fragment float4 uiPS(UIOut i [[stage_in]], texture2d<float> font [[texture(0)]]) {
    constexpr sampler s(filter::nearest, address::clamp_to_edge);
    float a = 1.0;
    if (i.uv.x >= 0.0) a = font.sample(s, i.uv).a;
    return float4(i.col.rgb, i.col.a * a);
}
"""

@MainActor
final class MetalRenderer {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let msaaCount: Int
    let cubePipe: MTLRenderPipelineState
    let cubePipePreview: MTLRenderPipelineState
    let ghostPipe: MTLRenderPipelineState
    let addPipe: MTLRenderPipelineState
    let shadowPipe: MTLRenderPipelineState
    let bgPipe: MTLRenderPipelineState
    let ssaoPipe: MTLRenderPipelineState
    let brightPipe: MTLRenderPipelineState
    let blurPipe: MTLRenderPipelineState
    let compositePipe: MTLRenderPipelineState
    let uiPipe: MTLRenderPipelineState
    let depthWrite: MTLDepthStencilState
    let depthRead: MTLDepthStencilState
    let depthOff: MTLDepthStencilState
    let mesh: MTLBuffer
    let meshCount: Int
    let instances: MTLBuffer
    let uniforms: MTLBuffer
    let uiVerts: MTLBuffer
    let font: MTLTexture
    let vfxPbr: MTLTexture
    let vfxFire: MTLTexture
    let vfxSmoke: MTLTexture
    let atlas: PixelFont.Atlas
    let frames = 3
    let maxInst = 48000
    static let testPointer: [Float]? = ProcessInfo.processInfo.environment["BF_TEST_POINTER"].map { $0.split(separator: ",").compactMap { Float($0) } }
    static let xflags = ProcessInfo.processInfo.environment["BF_X"] ?? ""
    var dbgInstTotal = 0
    let uniStride = 512
    var frame = 0
    let gate = GPUGate()
    var texW = 0
    var texH = 0
    var msaaColor: MTLTexture?
    var msaaNorm: MTLTexture?
    var msaaDepth: MTLTexture?
    var hdr: MTLTexture?
    var norm: MTLTexture?
    var ssao: MTLTexture?
    var ssaoBlur: MTLTexture?
    var bloomA: MTLTexture?
    var bloomB: MTLTexture?
    var shadowMap: MTLTexture?
    var previewDepth: MTLTexture?
    var frameModels: [float4x4] = []
    var opaque: [GPUInstance] = []
    var trans: [GPUInstance] = []
    var bits: [GPUInstance] = []
    var preview: [GPUInstance] = []
    var logo: [GPUInstance] = []
    var texts: [UIVertex] = []
    var iceIntro: IceIntroController?
    var titleLogoRect: UIRect?
    var titleLogoTime: Float = 0
    var scenePhase: Int32 = 0

    init?(device: MTLDevice) {
        self.device = device
        guard let queue = device.makeCommandQueue() else { return nil }
        self.queue = queue
        msaaCount = device.supportsTextureSampleCount(4) ? 4 : 1
        let opts = MTLCompileOptions()
        opts.languageVersion = .version3_0
        let library: MTLLibrary
        do { library = try device.makeLibrary(source: metalSource, options: opts) }
        catch {
            fputs("Compilation Metal : \(error)\n", stderr)
            return nil
        }
        guard let cubeVS = library.makeFunction(name: "cubeVS"),
              let shadowVS = library.makeFunction(name: "shadowVS"),
              let cubePS = library.makeFunction(name: "cubePS"),
              let fsVS = library.makeFunction(name: "fsVS"),
              let bgPS = library.makeFunction(name: "bgPS"),
              let ssaoPS = library.makeFunction(name: "ssaoPS"),
              let brightPS = library.makeFunction(name: "brightPS"),
              let blurPS = library.makeFunction(name: "blurPS"),
              let compositePS = library.makeFunction(name: "compositePS"),
              let uiVS = library.makeFunction(name: "uiVS"),
              let uiPS = library.makeFunction(name: "uiPS") else { return nil }

        let vdesc = MTLVertexDescriptor()
        vdesc.attributes[0].format = .float3
        vdesc.attributes[0].offset = 0
        vdesc.attributes[0].bufferIndex = 0
        vdesc.attributes[1].format = .float3
        vdesc.attributes[1].offset = 12
        vdesc.attributes[1].bufferIndex = 0
        vdesc.layouts[0].stride = 24
        let uid = MTLVertexDescriptor()
        uid.attributes[0].format = .float2
        uid.attributes[0].offset = 0
        uid.attributes[0].bufferIndex = 0
        uid.attributes[1].format = .float2
        uid.attributes[1].offset = 8
        uid.attributes[1].bufferIndex = 0
        uid.attributes[2].format = .float4
        uid.attributes[2].offset = 16
        uid.attributes[2].bufferIndex = 0
        uid.layouts[0].stride = MemoryLayout<UIVertex>.stride

        func make(_ vs: MTLFunction, _ ps: MTLFunction?, _ vd: MTLVertexDescriptor?, _ samples: Int, _ color: MTLPixelFormat, _ depth: MTLPixelFormat, _ extra: MTLPixelFormat?, _ blend: ((MTLRenderPipelineColorAttachmentDescriptor, Int) -> Void)?) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = vs
            d.fragmentFunction = ps
            d.vertexDescriptor = vd
            d.sampleCount = samples
            d.colorAttachments[0].pixelFormat = color
            blend?(d.colorAttachments[0], 0)
            if let extra {
                d.colorAttachments[1].pixelFormat = extra
                blend?(d.colorAttachments[1], 1)
            }
            d.depthAttachmentPixelFormat = depth
            return try? device.makeRenderPipelineState(descriptor: d)
        }
        let none: (MTLRenderPipelineColorAttachmentDescriptor, Int) -> Void = { _, _ in }
        let keepSecond: (MTLRenderPipelineColorAttachmentDescriptor, Int) -> Void = { att, index in
            guard index == 1 else { return }
            att.isBlendingEnabled = true
            att.sourceRGBBlendFactor = .zero
            att.destinationRGBBlendFactor = .one
            att.sourceAlphaBlendFactor = .zero
            att.destinationAlphaBlendFactor = .one
        }
        guard let cubePipe = make(cubeVS, cubePS, vdesc, msaaCount, .rgba16Float, .depth32Float, .rgba16Float, none),
              let cubePipePreview = make(cubeVS, cubePS, vdesc, 1, .rgba16Float, .depth32Float, nil, none),
              let ghostPipe = make(cubeVS, cubePS, vdesc, msaaCount, .rgba16Float, .depth32Float, .rgba16Float, { att, index in
                  if index == 0 {
                      att.isBlendingEnabled = true
                      att.sourceRGBBlendFactor = .sourceAlpha
                      att.destinationRGBBlendFactor = .oneMinusSourceAlpha
                      att.sourceAlphaBlendFactor = .zero
                      att.destinationAlphaBlendFactor = .one
                  } else { keepSecond(att, index) }
              }),
              let addPipe = make(cubeVS, cubePS, vdesc, msaaCount, .rgba16Float, .depth32Float, .rgba16Float, { att, index in
                  if index == 0 {
                      att.isBlendingEnabled = true
                      att.sourceRGBBlendFactor = .one
                      att.destinationRGBBlendFactor = .one
                      att.sourceAlphaBlendFactor = .zero
                      att.destinationAlphaBlendFactor = .one
                  } else { keepSecond(att, index) }
              }),
              let shadowPipe = make(shadowVS, nil, vdesc, 1, .invalid, .depth32Float, nil, nil),
              let bgPipe = make(fsVS, bgPS, nil, msaaCount, .rgba16Float, .depth32Float, .rgba16Float, none),
              let ssaoPipe = make(fsVS, ssaoPS, nil, 1, .rgba16Float, .invalid, nil, none),
              let brightPipe = make(fsVS, brightPS, nil, 1, .rgba16Float, .invalid, nil, none),
              let blurPipe = make(fsVS, blurPS, nil, 1, .rgba16Float, .invalid, nil, none),
              let compositePipe = make(fsVS, compositePS, nil, 1, .bgra8Unorm, .invalid, nil, none),
              let uiPipe = make(uiVS, uiPS, uid, 1, .bgra8Unorm, .invalid, nil, { att, index in
                  if index == 0 {
                      att.isBlendingEnabled = true
                      att.sourceRGBBlendFactor = .sourceAlpha
                      att.destinationRGBBlendFactor = .oneMinusSourceAlpha
                      att.sourceAlphaBlendFactor = .one
                      att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                  }
              }) else { return nil }
        self.cubePipe = cubePipe
        self.cubePipePreview = cubePipePreview
        self.ghostPipe = ghostPipe
        self.addPipe = addPipe
        self.shadowPipe = shadowPipe
        self.bgPipe = bgPipe
        self.ssaoPipe = ssaoPipe
        self.brightPipe = brightPipe
        self.blurPipe = blurPipe
        self.compositePipe = compositePipe
        self.uiPipe = uiPipe

        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .less
        ds.isDepthWriteEnabled = true
        depthWrite = device.makeDepthStencilState(descriptor: ds)!
        ds.isDepthWriteEnabled = false
        depthRead = device.makeDepthStencilState(descriptor: ds)!
        ds.depthCompareFunction = .always
        depthOff = device.makeDepthStencilState(descriptor: ds)!

        let need = Int(bf_mesh_rounded_cube(nil, 0))
        var verts = [BfVert](repeating: BfVert(), count: max(need, 1))
        let count = verts.withUnsafeMutableBufferPointer { bf_mesh_rounded_cube($0.baseAddress, Int32(need)) }
        meshCount = Int(count)
        mesh = device.makeBuffer(bytes: verts, length: MemoryLayout<BfVert>.stride * max(meshCount, 1), options: .storageModeShared)!
        let instBytes = MemoryLayout<GPUInstance>.stride * maxInst * frames
        instances = device.makeBuffer(length: instBytes, options: .storageModeShared)!
        uniforms = device.makeBuffer(length: uniStride * 2 * frames, options: .storageModeShared)!
        uiVerts = device.makeBuffer(length: MemoryLayout<UIVertex>.stride * MetalRenderer.uiMax * frames, options: .storageModeShared)!

        let built = PixelFont.makeAtlas()
        atlas = built
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: built.width, height: built.height, mipmapped: false)
        td.usage = [.shaderRead]
        font = device.makeTexture(descriptor: td)!
        /* Copie locale : withUnsafeBytes ne doit pas capturer self avant la fin de init. */
        let fontTexture = font
        let atlasPixels = built.pixels
        atlasPixels.withUnsafeBytes { raw in
            fontTexture.replace(region: MTLRegionMake2D(0, 0, built.width, built.height), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: built.width * 4)
        }
        let vfx = VfxLibrary.make(device: device)
        vfxPbr = vfx.pbr
        vfxFire = vfx.fire
        vfxSmoke = vfx.smoke
        let sd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 2048, height: 2048, mipmapped: false)
        sd.usage = [.renderTarget, .shaderRead]
        sd.storageMode = .private
        shadowMap = device.makeTexture(descriptor: sd)
    }

    var capturePath: String?
    /// Tetris Gilligan : image de l'écran courant, livrée sur le fil principal.
    var snapshotRequest: (@MainActor @Sendable (TgImageBox) -> Void)?
    private weak var uiView: MTKView?

    func draw(view: MTKView, game: UnsafeMutablePointer<BfGame>, snap: Snap, mood: FaceMood, ui: InterfaceModel, flies: [BfFly], flyCount: Int, parts: UnsafePointer<BfParticle>, partCap: Int) {
        uiView = view
        let w = Int(view.drawableSize.width)
        let h = Int(view.drawableSize.height)
        guard w >= 2, h >= 2, let drawable = view.currentDrawable, ensureTargets(w, h), let shadowMap else { return }
        gate.wait()
        guard let cmd = queue.makeCommandBuffer() else {
            gate.signal()
            return
        }
        cmd.addCompletedHandler { [gate] _ in gate.signal() }

        opaque.removeAll(keepingCapacity: true)
        trans.removeAll(keepingCapacity: true)
        bits.removeAll(keepingCapacity: true)
        preview.removeAll(keepingCapacity: true)
        logo.removeAll(keepingCapacity: true)
        texts.removeAll(keepingCapacity: true)
        MetalRenderer.resetUiSommetsPerdus()
        bf_quads_perdus_reset()
        bf_logo_art_perdus_reset()
        titleLogoRect = nil
        for mark in ui.marks {
            if case let .titleArt(r, tm) = mark {
                titleLogoRect = r
                titleLogoTime = tm
            }
        }
        let pal = ui.palette
        let aspect = Float(w) / Float(h)
        prepareCamera(game: game, snap: snap, pal: pal, aspect: aspect, screenW: Float(w), screenH: Float(h), playHole: ui.playHole)
        buildScene(game: game, snap: snap, mood: mood, pal: pal, flies: flies, flyCount: flyCount, parts: parts, partCap: partCap, hole: ui.nextHole)
        let wantTitleLogo = snap.phase == BF_PHASE_TITLE && (iceIntro?.active != true) && titleLogoRect != nil && !MetalRenderer.xflags.contains("logo")
        if wantTitleLogo {
            buildTitleLogo3D(time: titleLogoTime)
        }
        let mainUni = storeUniforms(slot: 0, hole: nil)
        let previewUni = storeUniforms(slot: 1, hole: ui.nextHole)
        let combined = opaque + trans + bits + preview + logo
        let base = upload(combined)
        let logoStart = opaque.count + trans.count + bits.count + preview.count
        let previewVP = viewport(ui.nextHole, Float(w), Float(h))
        let wantPreview = previewVP != nil && !preview.isEmpty

        if let shadow = cmd.makeRenderCommandEncoder(descriptor: shadowPass(shadowMap)) {
            shadow.setCullMode(.back)
            shadow.setFrontFacing(.counterClockwise)
            shadow.setDepthBias(0.0018, slopeScale: 1.75, clamp: 0.03)
            drawRange(shadow, 0, opaque.count, shadowPipe, depthWrite, mainUni, base)
            shadow.endEncoding()
        }

        guard let msaaColor, let msaaNorm, let msaaDepth, let hdr, let norm, let ssao, let ssaoBlur, let bloomA, let bloomB, let previewDepth else { cmd.commit(); return }
        /* Toujours résoudre tout le puits, puis dessiner l'aperçu 3D sur le tampon déjà résolu. */
        let scene = scenePass(msaaColor, msaaNorm, msaaDepth, hdr, norm, pal, resolve: true)
        if let enc = cmd.makeRenderCommandEncoder(descriptor: scene) {
            enc.setCullMode(.back)
            enc.setFrontFacing(.counterClockwise)
            enc.setRenderPipelineState(bgPipe)
            enc.setDepthStencilState(depthOff)
            enc.setVertexBuffer(uniforms, offset: mainUni, index: 1)
            enc.setFragmentBuffer(uniforms, offset: mainUni, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            drawRange(enc, 0, opaque.count, cubePipe, depthWrite, mainUni, base)
            drawRange(enc, opaque.count, trans.count, ghostPipe, depthRead, mainUni, base)
            drawRange(enc, opaque.count + trans.count, bits.count, addPipe, depthRead, mainUni, base)
            enc.endEncoding()
        }
        if wantPreview, let vp = previewVP {
            let p = MTLRenderPassDescriptor()
            p.colorAttachments[0].texture = hdr
            p.colorAttachments[0].loadAction = .load
            p.colorAttachments[0].storeAction = .store
            p.depthAttachment.texture = previewDepth
            p.depthAttachment.loadAction = .clear
            p.depthAttachment.storeAction = .dontCare
            p.depthAttachment.clearDepth = 1
            if let enc = cmd.makeRenderCommandEncoder(descriptor: p) {
                enc.setCullMode(.back)
                enc.setFrontFacing(.counterClockwise)
                enc.setViewport(vp.view)
                enc.setScissorRect(vp.scissor)
                drawRange(enc, opaque.count + trans.count + bits.count, preview.count, cubePipePreview, depthWrite, previewUni, base)
                enc.endEncoding()
            }
        }

        if wantTitleLogo, let r = titleLogoRect, r.w > 8, r.h > 8, !logo.isEmpty {
            let logoUni = storeLogoUniforms(aspect: r.w / max(r.h, 1), time: titleLogoTime)
            let p = MTLRenderPassDescriptor()
            p.colorAttachments[0].texture = hdr
            p.colorAttachments[0].loadAction = .load
            p.colorAttachments[0].storeAction = .store
            p.depthAttachment.texture = previewDepth
            p.depthAttachment.loadAction = .clear
            p.depthAttachment.storeAction = .dontCare
            p.depthAttachment.clearDepth = 1
            if let enc = cmd.makeRenderCommandEncoder(descriptor: p) {
                enc.setCullMode(.back)
                enc.setFrontFacing(.counterClockwise)
                let yb = Double(r.y) /* Metal : origine en haut à gauche, pas de flip */
                let inset: Double = 4
                enc.setViewport(MTLViewport(originX: Double(r.x) + inset, originY: yb + inset, width: max(1, Double(r.w) - inset * 2), height: max(1, Double(r.h) - inset * 2), znear: 0, zfar: 1))
                let sx = max(1, Int(r.x + 4))
                let sy = max(1, Int(r.y + 4))
                let sw = max(1, min(w - sx, Int(r.w - 8)))
                let sh = max(1, min(h - sy, Int(r.h - 8)))
                enc.setScissorRect(MTLScissorRect(x: sx, y: sy, width: sw, height: sh))
                drawRange(enc, logoStart, logo.count, cubePipePreview, depthWrite, logoUni, base)
                enc.endEncoding()
            }
        }
        fullscreen(cmd, ssaoPipe, ssao, [norm])
        var horiz = SIMD4<Float>(1, 0, 0, 0)
        var vert = SIMD4<Float>(0, 1, 0, 0)
        fullscreen(cmd, blurPipe, ssaoBlur, [ssao], &horiz)
        fullscreen(cmd, blurPipe, ssao, [ssaoBlur], &vert)
        fullscreen(cmd, brightPipe, bloomA, [hdr])
        fullscreen(cmd, blurPipe, bloomB, [bloomA], &horiz)
        fullscreen(cmd, blurPipe, bloomA, [bloomB], &vert)

        let present = MTLRenderPassDescriptor()
        present.colorAttachments[0].texture = drawable.texture
        present.colorAttachments[0].loadAction = .clear
        present.colorAttachments[0].storeAction = .store
        present.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        if let enc = cmd.makeRenderCommandEncoder(descriptor: present) {
            let vp = MTLViewport(originX: 0, originY: 0, width: Double(drawable.texture.width), height: Double(drawable.texture.height), znear: 0, zfar: 1)
            enc.setViewport(vp)
            enc.setScissorRect(MTLScissorRect(x: 0, y: 0, width: drawable.texture.width, height: drawable.texture.height))
            enc.setRenderPipelineState(compositePipe)
            enc.setFragmentTexture(hdr, index: 0)
            enc.setFragmentTexture(bloomA, index: 1)
            enc.setFragmentTexture(ssao, index: 2)
            enc.setFragmentBuffer(uniforms, offset: mainUni, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }

        uiTime = snap.time
        /* Bulle forte (70 px) seulement menu fermé. Liste STYLE ouverte : les
           cadres d'en dessous restaient dans le rayon et jaillissaient hors de
           la plaque, en scintillant sur les bords de la liste. */
        bf_ui_brick_repel_mode(snap.phase == BF_PHASE_TITLE && !snap.styleDdOpen ? 1 : 0)
        /* Menu principal : la bulle du curseur repousse aussi les caractères, les chiffres 0–9 et JOUER (points 9 et 10). */
        uiRepelText = snap.phase == BF_PHASE_TITLE && !MetalRenderer.xflags.contains("rep")
        if iceIntro?.active != true {
            paintUI(ui, Float(w), Float(h))
        }
        if snap.flash > 0.02 {
            quad(0, 0, Float(w), Float(h), PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1), SIMD4(1, 1, 1, snap.flash * 0.28))
        }
        if !texts.isEmpty, let uiEnc = cmd.makeRenderCommandEncoder(descriptor: uiPass(drawable.texture)) {
            let slice = MemoryLayout<UIVertex>.stride * MetalRenderer.uiMax
            let off = (frame % frames) * slice
            let count = min(texts.count, MetalRenderer.uiMax)
        if MetalRenderer.uiSommetsPerdus != 0 || bf_quads_perdus() != 0 || bf_logo_art_perdus() != 0 {
            fputs("plafond interface Mac depasse\n", stderr)
        }
        #if DEBUG
        assert(MetalRenderer.uiSommetsPerdus == 0)
        assert(bf_quads_perdus() == 0)
        assert(bf_logo_art_perdus() == 0)
        #endif
            texts.withUnsafeBytes { raw in
                memcpy(uiVerts.contents().advanced(by: off), raw.baseAddress!, MemoryLayout<UIVertex>.stride * count)
            }
            var screen = SIMD2<Float>(Float(w), Float(h))
            uiEnc.setRenderPipelineState(uiPipe)
            uiEnc.setVertexBuffer(uiVerts, offset: off, index: 0)
            uiEnc.setVertexBytes(&screen, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
            uiEnc.setFragmentTexture(font, index: 0)
            uiEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: count)
            uiEnc.endEncoding()
        }
        if let path = capturePath {
            capturePath = nil
            encodeCapture(cmd, drawable.texture, path)
        }
        if let req = snapshotRequest {
            snapshotRequest = nil
            encodeSnapshot(cmd, drawable.texture, req)
        }
        cmd.present(drawable)
        cmd.commit()
        frame += 1
    }

    private func encodeSnapshot(_ cmd: MTLCommandBuffer, _ texture: MTLTexture, _ req: @escaping @MainActor @Sendable (TgImageBox) -> Void) {
        let w = texture.width
        let h = texture.height
        let bpr = ((w * 4 + 255) / 256) * 256
        guard w > 0, h > 0, let buf = device.makeBuffer(length: bpr * h, options: .storageModeShared) else { return }
        guard let blit = cmd.makeBlitCommandEncoder() else { return }
        blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: w, height: h, depth: 1), to: buf, destinationOffset: 0,
                  destinationBytesPerRow: bpr, destinationBytesPerImage: bpr * h)
        blit.endEncoding()
        cmd.addCompletedHandler { _ in
            guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(data: buf.contents(), width: w, height: h, bitsPerComponent: 8, bytesPerRow: bpr, space: cs,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                  let img = ctx.makeImage() else { return }
            let box = TgImageBox(img)
            DispatchQueue.main.async { req(box) }
        }
    }

    private func encodeCapture(_ cmd: MTLCommandBuffer, _ texture: MTLTexture, _ path: String) {
        let w = texture.width
        let h = texture.height
        let bpr = ((w * 4 + 255) / 256) * 256
        guard w > 0, h > 0, let buf = device.makeBuffer(length: bpr * h, options: .storageModeShared) else { return }
        guard let blit = cmd.makeBlitCommandEncoder() else { return }
        blit.copy(
            from: texture,
            sourceSlice: 0,
            sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: w, height: h, depth: 1),
            to: buf,
            destinationOffset: 0,
            destinationBytesPerRow: bpr,
            destinationBytesPerImage: bpr * h
        )
        blit.endEncoding()
        cmd.addCompletedHandler { _ in
            let src = buf.contents()
            var pixels = [UInt8](repeating: 0, count: w * h * 4)
            for y in 0..<h {
                let row = src.advanced(by: y * bpr).bindMemory(to: UInt8.self, capacity: w * 4)
                /* Première ligne du tampon = haut de l'image (origine Metal). */
                for x in 0..<w {
                    let i = (y * w + x) * 4
                    let j = x * 4
                    /* BGRA -> RGBA ; ligne retournée pour l'origine CG. */
                    pixels[i] = row[j + 2]
                    pixels[i + 1] = row[j + 1]
                    pixels[i + 2] = row[j]
                    pixels[i + 3] = row[j + 3]
                }
            }
            pixels.withUnsafeMutableBytes { raw in
                guard let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return }
                guard let ctx = CGContext(
                    data: raw.baseAddress,
                    width: w,
                    height: h,
                    bitsPerComponent: 8,
                    bytesPerRow: w * 4,
                    space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) else { return }
                guard let img = ctx.makeImage() else { return }
                let url = URL(fileURLWithPath: path) as CFURL
                guard let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) else { return }
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
        }
    }

    private func viewport(_ r: UIRect, _ width: Float, _ height: Float) -> (view: MTLViewport, scissor: MTLScissorRect)? {
        var x = Int(floor(r.x))
        var yTop = Int(floor(r.y))
        var bw = Int(ceil(r.w))
        var bh = Int(ceil(r.h))
        let limitW = Int(width)
        let limitH = Int(height)
        if x < 0 { bw += x; x = 0 }
        if yTop < 0 { bh += yTop; yTop = 0 }
        if x >= limitW || yTop >= limitH || bw < 1 || bh < 1 { return nil }
        if x + bw > limitW { bw = limitW - x }
        if yTop + bh > limitH { bh = limitH - yTop }
        if bw < 1 || bh < 1 { return nil }
        /* Metal : origine en haut à gauche (pas OpenGL). Sans ce flip,
           l'aperçu 3D « PROCHAINE » monte dans sa boîte au lieu de flotter trop bas. */
        let y = yTop
        let view = MTLViewport(originX: Double(x), originY: Double(y), width: Double(bw), height: Double(bh), znear: 0, zfar: 1)
        let scissor = MTLScissorRect(x: x, y: y, width: bw, height: bh)
        return (view, scissor)
    }

    private func upload(_ list: [GPUInstance]) -> Int {
        let slice = MemoryLayout<GPUInstance>.stride * maxInst
        let base = (frame % frames) * slice
        if list.isEmpty { return base }
        let n = min(list.count, maxInst)
        if MetalRenderer.xflags.contains("log") && frame % 180 == 0 { FileHandle.standardError.write(Data("upload n=\(list.count)\n".utf8)) }
        list.withUnsafeBytes { raw in
            memcpy(instances.contents().advanced(by: base), raw.baseAddress!, MemoryLayout<GPUInstance>.stride * n)
        }
        return base
    }

    private func drawRange(_ enc: MTLRenderCommandEncoder, _ start: Int, _ count: Int, _ pipe: MTLRenderPipelineState, _ depth: MTLDepthStencilState, _ uni: Int, _ base: Int) {
        if count <= 0 { return }
        let stride = MemoryLayout<GPUInstance>.stride
        enc.setRenderPipelineState(pipe)
        enc.setDepthStencilState(depth)
        enc.setVertexBuffer(mesh, offset: 0, index: 0)
        enc.setVertexBuffer(uniforms, offset: uni, index: 1)
        enc.setVertexBuffer(instances, offset: base + start * stride, index: 2)
        if pipe !== shadowPipe {
            enc.setFragmentBuffer(uniforms, offset: uni, index: 1)
            if let shadowMap { enc.setFragmentTexture(shadowMap, index: 0) }
            enc.setFragmentTexture(vfxPbr, index: 1)
            enc.setFragmentTexture(vfxFire, index: 2)
            enc.setFragmentTexture(vfxSmoke, index: 3)
        }
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: meshCount, instanceCount: count)
    }

    private func fullscreen(_ cmd: MTLCommandBuffer, _ pipe: MTLRenderPipelineState, _ target: MTLTexture, _ inputs: [MTLTexture], _ dir: UnsafeMutablePointer<SIMD4<Float>>? = nil) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }
        /* Vue = taille de la cible (y compris les passes demi-résolution),
           pour qu'aucun viewport/scissor du puits ou de l'aperçu ne fuite. */
        let vp = MTLViewport(originX: 0, originY: 0, width: Double(target.width), height: Double(target.height), znear: 0, zfar: 1)
        enc.setViewport(vp)
        enc.setScissorRect(MTLScissorRect(x: 0, y: 0, width: target.width, height: target.height))
        enc.setRenderPipelineState(pipe)
        for (i, tex) in inputs.enumerated() { enc.setFragmentTexture(tex, index: i) }
        if let dir { enc.setFragmentBytes(dir, length: MemoryLayout<SIMD4<Float>>.stride, index: 0) }
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    private func storeUniforms(slot: Int, hole: UIRect?) -> Int {
        let off = (frame % frames) * uniStride * 2 + slot * uniStride
        var uni = pendingUni
        if let hole, !hole.empty {
            let eye: [Float] = [0, 0.0, 9.0]
            let target: [Float] = [0, 0, 0]
            let up: [Float] = [0, 1, 0]
            let aspect = hole.w / max(hole.h, 1)
            uni.viewProj = mat4(mulMat(perspective(28, aspect, 0.08, 40), look(eye, target, up)))
            uni.camera = SIMD4(eye[0], eye[1], eye[2], 1)
        }
        withUnsafeBytes(of: &uni) { raw in
            memcpy(uniforms.contents().advanced(by: off), raw.baseAddress!, MemoryLayout<GPUUniforms>.stride)
        }
        return off
    }

    private var pendingUni = GPUUniforms(
        viewProj: matrix_identity_float4x4, lightVP: matrix_identity_float4x4,
        camera: .zero, lightDir: .zero, lightColor: .zero, fillDir: .zero, fillColor: .zero,
        rimColor: .zero, params: .zero, palA: .zero, palB: .zero, palC: .zero, palD: .zero
    )

    /// Écrit les deux jeux d'uniformes. `game` sert à la caméra du cœur.
    func prepareCamera(game: UnsafeMutablePointer<BfGame>, snap: Snap, pal: CyclePalette, aspect: Float, screenW: Float, screenH: Float, playHole: UIRect) {
        if let ice = iceIntro, ice.active {
            _ = (game, snap, playHole, screenW, screenH)
            let shot = ice.cinematic()
            let eye = [shot.eye.x, shot.eye.y, shot.eye.z]
            let target = [shot.target.x, shot.target.y, shot.target.z]
            let up: [Float] = [0, 1, 0]
            let viewM = look(eye, target, up)
            let proj = perspective(shot.fov, aspect, 0.12, 160)
            let lightEye = [shot.light.x * 18, shot.light.y * 18, shot.light.z * 18]
            let lightAt: [Float] = [0, 0, 0]
            let lightUp: [Float] = [0, 1, 0]
            let lightVP = mulMat(ortho(36, 36, 1, 80), look(lightEye, lightAt, lightUp))
            pendingUni = GPUUniforms(
                viewProj: mat4(mulMat(proj, viewM)),
                lightVP: mat4(lightVP),
                camera: SIMD4(shot.eye, 1),
                lightDir: SIMD4(shot.light, 0),
                lightColor: SIMD4(shot.key, 0),
                fillDir: SIMD4(simd_normalize(SIMD3<Float>(-0.35, 0.22, 0.60)), 0),
                fillColor: SIMD4(shot.fill, 0),
                rimColor: SIMD4(shot.rim, 0),
                params: SIMD4(ice.elapsed, 0, 0, 0),
                palA: SIMD4(pal.bg, 1),
                palB: SIMD4(pal.motif, 1),
                palC: SIMD4(pal.accent, 1),
                palD: SIMD4(pal.fog, 1)
            )
            return
        }
        var eye = [Float](repeating: 0, count: 3)
        var target = [Float](repeating: 0, count: 3)
        var up = [Float](repeating: 0, count: 3)
        var fov: Float = 42
        var projArr = [Float](repeating: 0, count: 16)
        let playing = snap.phase == BF_PHASE_PLAY || snap.phase == BF_PHASE_PAUSE || snap.phase == BF_PHASE_OVER
        eye.withUnsafeMutableBufferPointer { e in
            target.withUnsafeMutableBufferPointer { t in
                up.withUnsafeMutableBufferPointer { u in
                    if playing, !playHole.empty {
                        var field = BfRect(x: playHole.x, y: playHole.y, w: playHole.w, h: playHole.h)
                        projArr.withUnsafeMutableBufferPointer { p in
                            bf_camera_playfield(game, screenW, screenH, &field, e.baseAddress, t.baseAddress, u.baseAddress, &fov, p.baseAddress)
                        }
                    } else {
                        bf_camera_look(game, e.baseAddress, t.baseAddress, u.baseAddress, &fov)
                    }
                }
            }
        }
        let viewM = look(eye, target, up)
        let proj = (playing && !playHole.empty) ? projArr : perspective(fov, aspect, 0.12, 160)
        let lightEye: [Float] = [16, 30, 22]
        let lightAt: [Float] = [0, 9, 0]
        let lightUp: [Float] = [0, 1, 0]
        let lightVP = mulMat(ortho(46, 46, 1, 95), look(lightEye, lightAt, lightUp))
        let key = simd_normalize(SIMD3<Float>(lightEye[0] - lightAt[0], lightEye[1] - lightAt[1], lightEye[2] - lightAt[2]))
        pendingUni = GPUUniforms(
            viewProj: mat4(mulMat(proj, viewM)),
            lightVP: mat4(lightVP),
            camera: SIMD4(eye[0], eye[1], eye[2], 1),
            lightDir: SIMD4(key, 0),
            lightColor: SIMD4(simd_clamp(SIMD3(1.0, 0.96, 0.90) * 0.72 + pal.accent * 0.38, SIMD3(0), SIMD3(repeating: 1.6)), 0),
            fillDir: SIMD4(simd_normalize(SIMD3(-0.65, 0.35, 0.45)), 0),
            fillColor: SIMD4(pal.frame * 0.22, 0),
            rimColor: SIMD4(pal.accent * 0.55, 0),
            params: SIMD4(snap.time, snap.hue, snap.flash, snap.tempete ? Float(1) : 0),
            palA: SIMD4(pal.bg, snap.phase == BF_PHASE_TITLE ? 2 : 1),
            palB: SIMD4(pal.motif, 1),
            palC: SIMD4(pal.accent, 1),
            palD: SIMD4(pal.fog, 1)
        )
        if snap.phase == BF_PHASE_TITLE || snap.phase == BF_PHASE_INTRO {
            /* Menu et introduction : lumière chaude neutre, sans liseré vert sur la brique. */
            pendingUni.lightColor = SIMD4(0.84, 0.80, 0.74, 0)
            pendingUni.rimColor = SIMD4(0.26, 0.19, 0.15, 0)
        }
    }

    private func buildScene(game: UnsafeMutablePointer<BfGame>, snap: Snap, mood: FaceMood, pal: CyclePalette, flies: [BfFly], flyCount: Int, parts: UnsafePointer<BfParticle>, partCap: Int, hole: UIRect) {
        scenePhase = snap.phase
        if let ice = iceIntro, ice.active {
            _ = (game, mood, flies, flyCount, parts, partCap, hole)
            addIceIntroScene(ice)
            return
        }
        let aspect = 1.6 as Float
        _ = aspect
        ensureFrame()
        /* Briques du cadre : terre cuite / sable, non éclairées, sans teinte sauge. */
        let clay = SIMD3<Float>(0.72, 0.52, 0.38)
        let clayLt = SIMD3<Float>(0.84, 0.68, 0.52)
        let frameOff = (snap.phase == BF_PHASE_TITLE && !MetalRenderer.xflags.contains("rep")) ? frameRepelOffsets(time: snap.time) : []
        for (i, m) in frameModels.enumerated() {
            let tint = (i & 1) == 0 ? clay : clayLt
            var mm = m
            if i < frameOff.count {
                mm.columns.3.x += frameOff[i].x
                mm.columns.3.y += frameOff[i].y
            }
            push(&opaque, mm, tint, 0.95, 0, 5, -1, 0)
        }
        /* Bureau 3D en bois teinté rouge sous le puits (remplace la dalle teintée verte). */
        /* Valeurs pré-compensées pour le tonemap : rouge franc, pas saumon. */
        let wood = SIMD3<Float>(0.40, 0.008, 0.006)
        let woodHi = SIMD3<Float>(0.55, 0.015, 0.010)
        let woodLo = SIMD3<Float>(0.18, 0.004, 0.003)
        push(&opaque, trs(0, -1.08, 0.55, 0, 0, 0, 14.4, 0.42, 7.6), wood, 0.95, 0, 5, -1, 0)
        push(&opaque, trs(0, -0.84, 0.55, 0, 0, 0, 14.0, 0.10, 7.2), woodHi, 0.95, 0, 5, -1, 0)
        push(&opaque, trs(0, -1.28, 0.55, 0, 0, 0, 14.6, 0.10, 7.8), woodLo, 0.95, 0, 5, -1, 0)
        let legH: Float = 2.15
        let legY: Float = -1.08 - 0.21 - legH * 0.5
        let legW: Float = 0.42
        for ox in [-6.2 as Float, 6.2] {
            for oz in [-2.6 as Float, 2.8] {
                push(&opaque, trs(ox, legY, oz, 0, 0, 0, legW, legH, legW), woodLo, 0.95, 0, 5, -1, 0)
            }
        }
        /* Tablier avant, visible sous le puits. */
        push(&opaque, trs(0, -1.55, 3.9, 0, 0, 0, 13.6, 0.55, 0.22), woodHi, 0.95, 0, 5, -1, 0)
        /* Dalle 3D, derrière le puits seulement : le rectangle de jeu lit noir
           parce que cet objet est dans le décor, pas un aplats 2D ni un ciel noir. */
        /* Puits : fond et parois noirs francs, sans éclairage (kind 5),
           pour qu'aucune bande verte/sauge ne reste dans ou autour du puits.
           Les briques du cadre restent inchangées. */
        let wellInk = SIMD3<Float>(0.010, 0.010, 0.012)
        push(&opaque, trs(0, 10.2, -0.85, 0, 0, 0, 12.2, 22.5, 0.40), wellInk, 0.95, 0, 5, -1, 0)
        let cellW: Float = 1.05
        let x0 = (0 - 4.5) * cellW
        let x1 = (9 - 4.5) * cellW
        let wallX: Float = 0.55
        let leftInner = x0 - 0.70
        let rightInner = x1 + 0.70
        let yMid: Float = 10.2
        let yH: Float = 22.5
        let zMid: Float = -0.15
        let zD: Float = 1.40
        push(&opaque, trs(leftInner, yMid, zMid, 0, 0, 0, wallX, yH, zD), wellInk, 0.95, 0, 5, -1, 0)
        push(&opaque, trs(rightInner, yMid, zMid, 0, 0, 0, wallX, yH, zD), wellInk, 0.95, 0, 5, -1, 0)
        let xW = (rightInner - leftInner) + wallX
        push(&opaque, trs(0, yMid + yH * 0.5, zMid, 0, 0, 0, xW, 0.55, zD), wellInk, 0.95, 0, 5, -1, 0)
        push(&opaque, trs(0, yMid - yH * 0.5, zMid, 0, 0, 0, xW, 0.55, zD), wellInk, 0.95, 0, 5, -1, 0)

        /* Contour vert menthe (non éclairé, lumineux) collé autour de la zone de jeu. */
        if snap.phase == BF_PHASE_PLAY || snap.phase == BF_PHASE_PAUSE || snap.phase == BF_PHASE_OVER {
            var ax: Float = 0, ay: Float = 0, az: Float = 0
            var bx: Float = 0, by: Float = 0, bz: Float = 0
            bf_cell_origin(0, 0, &ax, &ay, &az)
            bf_cell_origin(Int32(BF_COLS - 1), Int32(BF_VISIBLE - 1), &bx, &by, &bz)
            let mint = SIMD3<Float>(0.48, 12.0, 1.56)
            let half: Float = 0.5 * 1.05 + 0.04
            let t: Float = 0.09
            let l = ax - half - t * 0.5, r = bx + half + t * 0.5
            let btm = ay - half - t * 0.5, top = by + half + t * 0.5
            let z = az + 0.52
            let cxm = (l + r) * 0.5, cym = (btm + top) * 0.5
            push(&opaque, trs(cxm, btm, z, 0, 0, 0, r - l + t, t, t), mint, 0.95, 0, 5, -1, 0)
            push(&opaque, trs(cxm, top, z, 0, 0, 0, r - l + t, t, t), mint, 0.95, 0, 5, -1, 0)
            push(&opaque, trs(l, cym, z, 0, 0, 0, t, top - btm + t, t), mint, 0.95, 0, 5, -1, 0)
            push(&opaque, trs(r, cym, z, 0, 0, 0, t, top - btm + t, t), mint, 0.95, 0, 5, -1, 0)
        }
        addDecor(snap.time, pal)

        if snap.phase == BF_PHASE_PLAY || snap.phase == BF_PHASE_PAUSE || snap.phase == BF_PHASE_OVER {
            for y in 0..<Int(BF_ROWS) {
                for x in 0..<Int(BF_COLS) {
                    let piece = bf_board(game, Int32(x), Int32(y))
                    if piece != 0 { block(x, y, piece, 0, ghost: false, pal: pal, level: snap.level) }
                }
            }
            var live = BfView()
            bf_view(game, &live)
            var xs = [Int32](repeating: 0, count: 4)
            var ys = [Int32](repeating: 0, count: 4)
            let an = Int(xs.withUnsafeMutableBufferPointer { xp in
                ys.withUnsafeMutableBufferPointer { yp in bf_active_cells(game, xp.baseAddress, yp.baseAddress) }
            })
            var taken = Set<Int>()
            let ax = xs
            let ay = ys
            for i in 0..<an { taken.insert(Int(ax[i]) + Int(ay[i]) * 64) }
            let gn = Int(xs.withUnsafeMutableBufferPointer { xp in
                ys.withUnsafeMutableBufferPointer { yp in bf_ghost_cells(game, xp.baseAddress, yp.baseAddress) }
            })
            let falling = pieceColor(snap.level, live.active_piece)
            for i in 0..<gn where !taken.contains(Int(xs[i]) + Int(ys[i]) * 64) {
                block(Int(xs[i]), Int(ys[i]), live.active_piece, 0, ghost: true, pal: pal, level: snap.level, rgbOverride: falling)
            }
            for i in 0..<an {
                block(Int(ax[i]), Int(ay[i]), live.active_piece, live.active_power, ghost: false, pal: pal, level: snap.level)
            }
        }
        for i in 0..<flyCount {
            let f = flies[i]
            let rgb = pieceColor(snap.level, f.piece)
            push(&opaque, trs(f.x, f.y, f.z, f.age * f.spin, 0, f.age * 1.4, 0.92, 0.92, 0.92), rgb, 0.28, 0.05, 2, 1, 0.6)
        }
        placeCharacter(game, snap, mood, pal)
        var drawn = 0
        if partCap > 0 {
            for i in 0..<partCap where parts[i].life > 0 && drawn < 640 {
                let p = parts[i]
                let s = p.size
                push(&bits, trs(p.x, p.y, p.z, 0, 0, 0, s, s, s), SIMD3(p.r, p.g, p.b), 0.4, 0, 2, -1, 0.8)
                drawn += 1
            }
        }
        if !hole.empty, snap.next0 > 0 {
            placePreview(snap.next0, snap.time, pal, snap.level)
        }
        _ = game
    }

    private func pieceColor(_ level: Int32, _ piece: Int32) -> SIMD3<Float> {
        if piece == BF_CELL_DEBRIS { return PorteCrayonsTheme.debris }
        if piece == BF_CELL_SCAFFOLD { return PorteCrayonsTheme.scaffold }
        if MacVisualTheme.porteCrayons { return PorteCrayonsTheme.piece(Int(piece)) }
        var rgb = [Float](repeating: 1, count: 3)
        rgb.withUnsafeMutableBufferPointer { bf_palette(level, piece, $0.baseAddress) }
        return SIMD3(rgb[0], rgb[1], rgb[2])
    }

    private func coreExpression(_ mood: FaceMood) -> Int32 {
        if mood.expr == .talk || mood.expr == .idle { return 0 }
        switch mood.expr {
        case .cheer, .proud, .howl: return 1
        case .wince, .wink: return 2
        case .gasp: return 3
        case .idle, .talk: return 0
        }
    }

    private func block(_ x: Int, _ y: Int, _ piece: Int32, _ power: Int32, ghost: Bool, pal: CyclePalette, level: Int32, rgbOverride: SIMD3<Float>? = nil) {
        var ox: Float = 0, oy: Float = 0, oz: Float = 0
        bf_cell_origin(Int32(x), Int32(y), &ox, &oy, &oz)
        let base = rgbOverride ?? pieceColor(level, piece)
        if ghost {
            /* Cage fil de fer 3D : pâle, peu saturée, translucide, distincte de la pièce. */
            let luma = base.x * 0.2126 + base.y * 0.7152 + base.z * 0.0722
            var pale = SIMD3<Float>(repeating: 0.90) + (base - SIMD3(repeating: luma)) * 0.16
            pale = simd_clamp(pale, SIMD3(repeating: 0.82), SIMD3(repeating: 0.98))
            let s: Float = 0.94
            let t: Float = 0.050
            let h = s * 0.5
            let edges: [(Float, Float, Float, Float, Float, Float)] = [
                (0,  h,  h, s, t, t), (0,  h, -h, s, t, t),
                (0, -h,  h, s, t, t), (0, -h, -h, s, t, t),
                ( h, 0,  h, t, s, t), ( h, 0, -h, t, s, t),
                (-h, 0,  h, t, s, t), (-h, 0, -h, t, s, t),
                ( h,  h, 0, t, t, s), ( h, -h, 0, t, t, s),
                (-h,  h, 0, t, t, s), (-h, -h, 0, t, t, s)
            ]
            for e in edges {
                push(&trans, trs(ox + e.0, oy + e.1, oz + e.2, 0, 0, 0, e.3, e.4, e.5), pale, 0.95, 0, 6, -1, 0.72)
            }
            return
        }
        let tint = simd_clamp(base * 0.88 + pal.accent * 0.12, SIMD3(repeating: 0), SIMD3(repeating: 1.15))
        let model = trs(ox, oy, oz, 0, 0, 0, 0.94, 0.94, 0.94)
        if power != 0 {
            push(&opaque, model, tint, 0.2, 0.08, 2, 1, 1.35)
        } else {
            push(&opaque, model, tint, 0.3, 0.04, 0, 1, 0)
        }
    }

    private func placePreview(_ piece: Int32, _ time: Float, _ pal: CyclePalette, _ level: Int32) {
        var xs = [Int32](repeating: 0, count: 4)
        var ys = [Int32](repeating: 0, count: 4)
        let n = Int(xs.withUnsafeMutableBufferPointer { xp in
            ys.withUnsafeMutableBufferPointer { yp in bf_piece_cells(piece, 0, xp.baseAddress, yp.baseAddress) }
        })
        if n == 0 { return }
        var sx = 0
        var sy = 0
        for i in 0..<n { sx += Int(xs[i]); sy += Int(ys[i]) }
        let cx = Float(sx) / Float(n)
        let cy = Float(sy) / Float(n)
        let rgb = simd_clamp(pieceColor(level, piece) * 0.88 + pal.accent * 0.12, SIMD3(repeating: 0), SIMD3(repeating: 1.15))
        /* Fond noir non éclairé, pièce bien centrée, légère oscillation (jamais de profil). */
        push(&preview, trs(0, 0, -3.0, 0, 0, 0, 12, 12, 0.15), SIMD3(0.0, 0.0, 0.0), 0.9, 0, 5, -1, 0)
        let parent = trs(0, 0, 0, 0.22 + 0.10 * sin(time * 0.6), 0.45 * sin(time * 0.85), 0, 1, 1, 1)
        for i in 0..<n {
            let local = trs(Float(xs[i]) - cx, Float(ys[i]) - cy, 0, 0, 0, 0, 0.92, 0.92, 0.92)
            push(&preview, parent * local, rgb, 0.26, 0.06, 0, -1, 0.55)
        }
    }

    /// Monde Y (ou X) où un point (x,z) / (y,z) touche le bord d'écran NDC = k.
    private func worldYAtNDC(_ k: Float, x: Float, z: Float) -> Float? {
        let m = pendingUni.viewProj
        let a = m.columns.1.y - k * m.columns.1.w
        let b = m.columns.0.y * x + m.columns.2.y * z + m.columns.3.y - k * (m.columns.0.w * x + m.columns.2.w * z + m.columns.3.w)
        if abs(a) < 1e-6 { return nil }
        let v = -b / a
        return v.isFinite ? v : nil
    }

    private func worldXAtNDC(_ k: Float, y: Float, z: Float) -> Float? {
        let m = pendingUni.viewProj
        let a = m.columns.0.x - k * m.columns.0.w
        let b = m.columns.1.x * y + m.columns.2.x * z + m.columns.3.x - k * (m.columns.1.w * y + m.columns.2.w * z + m.columns.3.w)
        if abs(a) < 1e-6 { return nil }
        let v = -b / a
        return v.isFinite ? v : nil
    }

    private func fallRand(_ seed: Int, _ k: Int) -> Float { aptHash(seed &* 7919 &+ k &* 104729 &+ 17) }

    /// Écran d'introduction : le personnage naît juste au-dessus du bord haut, pieds en premier,
    /// déjà en chute (vitesse initiale non nulle), jambes et bras qui « courent » dans le vide,
    /// rotations type McTwist (flip avant/arrière + vrille 540°/720° + roulis), dérive latérale.
    /// Nouvelle graine à chaque chute ; retiré seulement quand tout son volume a passé le bord bas.
    /// 1 chute sur 4 : vomi vert néon (gouttelettes, filaments) laissé en traînée suspendue,
    /// parfois des taches sur le visage. Tout est déterministe en fonction du temps (pas d'état).
    private func placeFallingCharacter(who: Int32, parts: [BfPart], snap: Snap, mood: FaceMood) {
        if parts.isEmpty { return }
        let zc: Float = 8.5
        func charPeriod(_ c: Int, _ who: Int32) -> Float {
            2.3 + 2.6 * self.fallRand(c &* 2_654_435 &+ Int(who) &* 131 &+ 7, 0)
        }
        var minY: Float = 1e9, maxY: Float = -1e9, minZ: Float = 1e9, maxZ: Float = -1e9
        for p in parts {
            minY = min(minY, p.y - p.sy * 0.5); maxY = max(maxY, p.y + p.sy * 0.5)
            minZ = min(minZ, p.z - p.sz * 0.5); maxZ = max(maxZ, p.z + p.sz * 0.5)
        }
        let hgt = max(0.1, maxY - minY)
        let cmY = (minY + maxY) * 0.5
        let cmZ = (minZ + maxZ) * 0.5
        var r0: Float = 0
        for p in parts {
            let dx = p.x, dy = p.y - cmY, dz = p.z - cmZ
            r0 = max(r0, (dx * dx + dy * dy + dz * dz).squareRoot() + max(p.sx, max(p.sy, p.sz)) * 0.5)
        }
        let yTop = worldYAtNDC(1, x: 0, z: zc) ?? 6
        let yBot = worldYAtNDC(-1, x: 0, z: zc) ?? -6
        let xR = worldXAtNDC(1, y: 0, z: zc) ?? 8
        let xL = worldXAtNDC(-1, y: 0, z: zc) ?? -8
        let halfW = max(1, (xR - xL) * 0.5)
        let xMid = (xR + xL) * 0.5
        let screenH = max(2, yTop - yBot)
        /* ~42 % de la hauteur visible : le personnage se lit clairement, sans toucher les bords. */
        let sc = max(0.45, min(5.0, screenH * 0.42 / hgt))
        let rad = r0 * sc
        var cycAcc: Float = 0
        var cyc = 0
        do {
            let avgP: Float = 3.6
            var guess = max(0, Int(snap.time / avgP) - 2)
            var t0: Float = 0
            if guess > 0 {
                for k in 0..<guess { t0 += charPeriod(k, who) }
                if t0 > snap.time {
                    while guess > 0 && t0 > snap.time {
                        guess -= 1
                        t0 -= charPeriod(guess, who)
                    }
                }
            }
            cyc = guess
            cycAcc = t0
            while cycAcc + charPeriod(cyc, who) <= snap.time && cyc < 100000 {
                cycAcc += charPeriod(cyc, who)
                cyc += 1
            }
        }
        let period = charPeriod(cyc, who)

        struct FP {
            var x0: Float, drift: Float, amp: Float, omega: Float, phi: Float
            var v0: Float, y0: Float, dist: Float
            var flip: Float, twist: Float, rzBase: Float, rzAmp: Float, rzF: Float
        }
        func params(_ c: Int) -> FP {
            let sd = c &* 2_654_435 &+ Int(who) &* 131 &+ 7
            let R = { (k: Int) -> Float in self.fallRand(sd, k) }
            let y0 = yTop + rad * 1.15
            let yEnd = yBot - rad * 1.15
            let flipDir: Float = R(6) > 0.5 ? 1 : -1
            let flipTurns: Float = R(7) > 0.5 ? 2 : 1
            let twistTurns: Float = R(8) > 0.5 ? 1.5 : 2.0   /* 540° ou 720° */
            let twistDir: Float = R(11) > 0.5 ? 1 : -1
            return FP(
                x0: xMid + (R(2) - 0.5) * 0.9 * halfW * 0.8, drift: (R(3) - 0.5) * 0.9 * halfW,
                amp: (0.05 + 0.15 * R(4)) * halfW, omega: 2 * Float.pi * (1.2 + R(5) * 1.6), phi: R(12) * 6.28,
                v0: (0.30 + 0.25 * R(1)) * (y0 - yEnd), y0: y0, dist: y0 - yEnd,
                flip: 2 * Float.pi * flipTurns * flipDir, twist: 2 * Float.pi * twistTurns * twistDir,
                rzBase: (R(9) - 0.5) * 1.4, rzAmp: 0.5 + 0.7 * R(10), rzF: 2 * Float.pi * (1 + R(13) * 1.5)
            )
        }
        func body(_ f: FP, _ tt: Float) -> float4x4 {
            let y = f.y0 - (f.v0 * tt + 0.5 * 2 * (f.dist - f.v0) * tt * tt)
            var x = f.x0 + f.drift * tt + f.amp * sin(f.omega * tt + f.phi)
            x = max(xL + rad * 0.4, min(xR - rad * 0.4, x))
            let flipE = tt + 0.12 * sin(2 * Float.pi * tt)
            let twE = (tt * tt * (3 - 2 * tt)) * 0.6 + tt * 0.4
            let rz = f.rzBase + f.rzAmp * sin(tt * f.rzF)
            return trs(x, y, zc, f.flip * flipE, f.twist * twE, rz, 1, 1, 1)
        }
        let fp = params(cyc)
        let tt = max(0, min(1, period > 0.001 ? (snap.time - cycAcc) / period : 0))
        let bm = body(fp, tt)

        /* Cycle de course en l'air : jambes et bras balancent autour des hanches / épaules. */
        let phase = snap.time * 15
        let hipY = minY + 0.42 * hgt
        let shY = minY + 0.80 * hgt
        let maxAbsX = max(0.05, parts.map { abs($0.x) }.max() ?? 0.5)
        for p in parts {
            let rel = p.y - minY
            let rgb = SIMD3<Float>(p.r, p.g, p.b)
            let side: Float = p.x >= 0 ? 1 : -1
            var pivotY: Float = 0
            var ang: Float = 0
            if rel < 0.42 * hgt {
                pivotY = hipY; ang = sin(phase + (side > 0 ? 0 : Float.pi)) * 0.95
            } else if rel > 0.45 * hgt, rel < 0.86 * hgt, abs(p.x) > 0.55 * maxAbsX {
                pivotY = shY; ang = -sin(phase + (side > 0 ? 0 : Float.pi)) * 0.75
            }
            if ang != 0 {
                let pivot = trs((p.x - 0) * sc, (pivotY - cmY) * sc, (p.z - cmZ) * sc, ang, 0, 0, 1, 1, 1)
                let local = trs(0, (p.y - pivotY) * sc, 0, 0, 0, 0, p.sx * sc, p.sy * sc, p.sz * sc)
                push(&opaque, bm * pivot * local, rgb, 0.45, 0.02, 0, 1, 0)
            } else {
                let local = trs(p.x * sc, (p.y - cmY) * sc, (p.z - cmZ) * sc, 0, 0, 0, p.sx * sc, p.sy * sc, p.sz * sc)
                push(&opaque, bm * local, rgb, 0.45, 0.02, 0, 1, 0)
            }
        }
        for bit in FaceArt.bits(who: Int(who), mood: mood) {
            let local = trs(bit.x * sc, (bit.y - cmY) * sc, (bit.z - cmZ) * sc, 0, 0, 0, bit.sx * sc, bit.sy * sc, bit.sz * sc)
            push(&opaque, bm * local, bit.color, 0.35, 0.02, 0, 1, 0.05)
        }

        /* Vomi : 1 chute sur 4 (tirage par graine), traînée suspendue dans l'air. */
        let neon = SIMD3<Float>(0.04, 14.0, 0.004)
        let halo = SIMD3<Float>(0.03, 4.0, 0.004)
        let life: Float = 2.4
        let headMid = minY + 0.86 * hgt
        var zFront = cmZ
        for p in parts where p.y - minY > 0.72 * hgt { zFront = max(zFront, p.z + p.sz * 0.5) }
        let mouth = SIMD4<Float>(0, (headMid - 0.08 * hgt - cmY) * sc, (zFront - cmZ) * sc, 1)
        for c in [cyc - 1, cyc] {
            let sd = c &* 2_654_435 &+ Int(who) &* 131 &+ 7
            if fallRand(sd, 20) >= 0.25 { continue }
            let f = params(c)
            let cPer = charPeriod(c, who)
            var cStart: Float = 0
            if c == cyc {
                cStart = cycAcc
            } else if c == cyc - 1 {
                cStart = cycAcc - cPer
            } else if c > 0 {
                for k in 0..<c { cStart += charPeriod(k, who) }
            }
            let count = 52
            for k in 0..<count {
                let jt = fallRand(sd, 100 + k)
                let tb = 0.10 + 0.52 * (Float(k) + jt * 0.8) / Float(count)
                let age = snap.time - (cStart + tb * cPer)
                if age < 0 || age > life { continue }
                let bmb = body(f, tb)
                let p0 = bmb * mouth
                let dl = simd_normalize(SIMD3<Float>((fallRand(sd, 300 + k) - 0.5) * 0.9, 0.05 + fallRand(sd, 400 + k) * 0.5, 1.0))
                let dw4 = bmb * SIMD4<Float>(dl, 0)
                let dw = SIMD3<Float>(dw4.x, dw4.y, dw4.z)
                let speed = (0.8 + fallRand(sd, 500 + k) * 1.8) * screenH * 0.16
                let travel = (1 - exp(-2.2 * age)) / 2.2
                let sag = 0.05 * screenH * 0.08 * age * age
                let pos = SIMD3<Float>(p0.x, p0.y, p0.z) + dw * speed * travel - SIMD3<Float>(0, sag, 0)
                let u = max(0, min(1, (age - 0.55 * life) / (0.45 * life)))
                let fade = 1 - u * u * (3 - 2 * u)
                let sz = sc * (0.05 + 0.13 * fallRand(sd, 600 + k) * fallRand(sd, 700 + k)) * fade
                if sz < 0.004 { continue }
                let fil = fallRand(sd, 800 + k) > 0.78
                let rz = -atan2(dw.x, max(0.001, dw.y))
                if fil {
                    /* Filament en larme (kind 8), allongé dans le sens de la trajectoire. */
                    push(&trans, trs(pos.x, pos.y, pos.z, 0, 0, rz, sz * 0.55, sz * 3.2, sz * 0.55), neon, 0.25, 0, 8, -1, 0.15)
                } else {
                    /* Goutte sphérique (kind 7) + petit cœur émissif. */
                    push(&trans, trs(pos.x, pos.y, pos.z, 0, 0, 0, sz * 1.15, sz * 1.15, sz * 1.15), neon, 0.2, 0, 7, -1, 0.35)
                    push(&bits, trs(pos.x, pos.y, pos.z, 0, 0, 0, sz * 0.55, sz * 0.55, sz * 0.55), neon, 0.2, 0, 7, -1, 0.85)
                }
                /* Halo translucide plus large (gouttelette « humide »). */
                push(&trans, trs(pos.x, pos.y, pos.z, 0, 0, rz, sz * (fil ? 1.1 : 2.15), sz * (fil ? 3.6 : 2.15), sz * (fil ? 1.1 : 2.15)), halo, 0.25, 0, fil ? 8 : 7, -1, 0.42 * fade)
                if k % 5 == 0 {
                    let chunk = SIMD3<Float>(0.48, 0.30, 0.10)
                    let hi = SIMD3<Float>(0.66, 0.46, 0.20)
                    push(&trans, trs(pos.x, pos.y - sz, pos.z, 0, 0, rz, sz * 1.35, sz * 0.55, sz * 1.05), chunk, 0.22, 0, 10, -1, 0.05)
                    push(&trans, trs(pos.x + sz * 0.2, pos.y - sz * 0.25, pos.z, 0, 0, 0, sz * 0.62, sz * 0.42, sz * 0.62), hi, 0.18, 0, 10, -1, 0.08)
                }
                if k % 7 == 0 {
                    push(&trans, trs(pos.x, pos.y - sz * 1.5, pos.z, 0, 0, rz, sz * 2.3, sz * 0.26, sz * 1.7), SIMD3<Float>(0.26, 0.15, 0.05), 0.2, 0, 10, -1, 0.02)
                }
            }
            /* Retour de vomi : taches sur le visage (liées à la tête, donc visibles selon la rotation). */
            if c == cyc, fallRand(sd, 21) < 0.5, tt > 0.62 {
                let grow = min(1, (tt - 0.62) / 0.06)
                for j in 0..<6 {
                    let ox = (fallRand(sd, 900 + j) - 0.5) * 0.55 * maxAbsX
                    let oy = (headMid - cmY + (fallRand(sd, 910 + j) - 0.5) * 0.16 * hgt) * sc
                    let local = trs(ox * sc, oy, (zFront - cmZ) * sc + 0.02 * sc, 0, 0, fallRand(sd, 920 + j) * 3, (0.08 + 0.10 * fallRand(sd, 930 + j)) * hgt * sc * grow, (0.06 + 0.12 * fallRand(sd, 940 + j)) * hgt * sc * grow, 0.06 * hgt * sc)
                    push(&trans, bm * local, neon, 0.25, 0, 7, -1, 0.2)
                }
            }
        }
    }

    private func placeCharacter(_ game: UnsafeMutablePointer<BfGame>, _ snap: Snap, _ mood: FaceMood, _ pal: CyclePalette) {
        let who: Int32
        let pose: Int32
        let local: Float
        let sc: Float
        let rootX: Float
        let rootY: Float
        let rootZ: Float
        let spin: Float
        if snap.phase == BF_PHASE_INTRO, snap.introWho != 0 {
            who = snap.introWho
            pose = Int32(BF_POSE_INTRO)
            local = snap.introZoom
            sc = 0.18 + snap.introZoom * 1.7
            rootX = 0
            rootY = 0.15
            rootZ = 8.5
            spin = snap.introSpin
        } else if mood.visible {
            who = Int32(mood.who)
            pose = snap.pose
            local = snap.poseT
            sc = 1.2
            rootX = -8.4
            rootY = 0.35
            rootZ = 6.2
            spin = 0
        } else {
            return
        }
        var parts = [BfPart](repeating: BfPart(), count: 64)
        let expr: Int32
        if (mood.expr == .talk || mood.expr == .idle), snap.speechWho == Int32(mood.who) {
            expr = snap.speechFace & 3
        } else {
            expr = coreExpression(mood)
        }
        let n = Int(parts.withUnsafeMutableBufferPointer {
            bf_character_parts(who, pose, snap.time, local, expr, $0.baseAddress, 64)
        })
        if snap.phase == BF_PHASE_INTRO, snap.introWho != 0 {
            /* Écran d'introduction : chute libre chaotique (voir placeFallingCharacter). */
            placeFallingCharacter(who: who, parts: Array(parts[0..<n]), snap: snap, mood: mood)
            return
        }
        for i in 0..<n {
            let p = parts[i]
            push(&opaque, trs(rootX + p.x * sc, rootY + p.y * sc, rootZ + p.z * sc, 0, spin, 0, p.sx * sc, p.sy * sc, p.sz * sc), SIMD3(p.r, p.g, p.b), 0.45, 0.02, 0, 1, 0)
        }
        for bit in FaceArt.bits(who: Int(who), mood: mood) {
            push(&opaque, trs(rootX + bit.x * sc, rootY + bit.y * sc, rootZ + bit.z * sc, 0, spin, 0, bit.sx * sc, bit.sy * sc, bit.sz * sc), bit.color, 0.35, 0.02, 0, 1, 0.05)
        }
        _ = pal
        _ = game
    }

    /// Bruit déterministe 0..1 à partir d'un entier.
    private func aptHash(_ n: Int) -> Float {
        var x = UInt32(bitPattern: Int32(truncatingIfNeeded: n &* 1_103_515_245 &+ 12345))
        x ^= x >> 16
        x = x &* 0x7feb352d
        x ^= x >> 15
        return Float(x) * (1.0 / 4294967295.0)
    }

    /// Choisit une combinaison toiture / étages / balcons / fenêtres / palette
    /// forcément différente (couleur ET structure) de la précédente.
    private struct AptCombo: Equatable {
        var floors: Int
        var roof: Int
        var balcony: Int
        var windows: Int
        var palette: Int
    }

    private func aptMakeCombo(_ seed: Int) -> AptCombo {
        AptCombo(
            floors: 4 + Int(aptHash(seed &+ 23) * 5.0),
            roof: Int(aptHash(seed &+ 41) * 4.0) % 4,
            balcony: Int(aptHash(seed &+ 43) * 3.0) % 3,
            windows: Int(aptHash(seed &+ 47) * 3.0) % 3,
            palette: Int(aptHash(seed &+ 53) * 8.0) % 8
        )
    }

    private func aptCombosDiffer(_ a: AptCombo, _ b: AptCombo) -> Bool {
        a.palette != b.palette && (a.floors != b.floors || a.roof != b.roof || a.balcony != b.balcony || a.windows != b.windows)
    }

    private func aptPickSeed(_ base: Int, prev: AptCombo?) -> (Int, AptCombo) {
        var s = base
        for _ in 0..<32 {
            let c = aptMakeCombo(s)
            if let prev {
                if aptCombosDiffer(c, prev) { return (s, c) }
            } else {
                return (s, c)
            }
            s = s &+ 19
        }
        var c = aptMakeCombo(s)
        if let prev {
            c.palette = (prev.palette + 1 + abs(s % 5)) % 8
            let nf = 4 + ((prev.floors - 2) % 5)
            c.floors = (nf == prev.floors) ? (prev.floors >= 7 ? 4 : prev.floors + 1) : nf
            c.roof = (prev.roof + 1) % 4
            c.balcony = (prev.balcony + 1) % 3
            c.windows = (prev.windows + 1) % 3
        }
        return (s, c)
    }

    private func aptPalette(_ id: Int, fade: Float, dim: Float, brick: Bool = false) -> (wall: SIMD3<Float>, mid: SIMD3<Float>, edge: SIMD3<Float>, roof: SIMD3<Float>) {
        if brick {
            /* Huit rouges brique distincts (wall, mid, edge, roof) : brique classique,
               terre cuite, brique foncée, rouille, brune, rosée, rouge profond, patinée. */
            let bricks: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
                (SIMD3(0.52, 0.18, 0.12), SIMD3(0.62, 0.22, 0.15), SIMD3(0.30, 0.10, 0.07), SIMD3(0.26, 0.14, 0.11)),
                (SIMD3(0.58, 0.25, 0.16), SIMD3(0.70, 0.30, 0.20), SIMD3(0.34, 0.14, 0.09), SIMD3(0.30, 0.16, 0.10)),
                (SIMD3(0.40, 0.12, 0.09), SIMD3(0.48, 0.15, 0.11), SIMD3(0.22, 0.07, 0.06), SIMD3(0.20, 0.12, 0.10)),
                (SIMD3(0.54, 0.21, 0.10), SIMD3(0.66, 0.26, 0.13), SIMD3(0.32, 0.12, 0.06), SIMD3(0.30, 0.15, 0.08)),
                (SIMD3(0.46, 0.20, 0.14), SIMD3(0.55, 0.24, 0.18), SIMD3(0.26, 0.11, 0.08), SIMD3(0.24, 0.14, 0.10)),
                (SIMD3(0.56, 0.25, 0.21), SIMD3(0.68, 0.30, 0.26), SIMD3(0.32, 0.14, 0.12), SIMD3(0.28, 0.16, 0.14)),
                (SIMD3(0.48, 0.10, 0.08), SIMD3(0.58, 0.12, 0.10), SIMD3(0.26, 0.06, 0.05), SIMD3(0.22, 0.10, 0.09)),
                (SIMD3(0.42, 0.17, 0.12), SIMD3(0.50, 0.20, 0.15), SIMD3(0.22, 0.09, 0.07), SIMD3(0.20, 0.11, 0.09))
            ]
            let b = bricks[max(0, min(bricks.count - 1, id))]
            let kb = fade * dim
            return (b.0 * kb, b.1 * kb, b.2 * kb, b.3 * kb)
        }
        let packs: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(0.40, 0.38, 0.35), SIMD3(0.48, 0.45, 0.40), SIMD3(0.22, 0.21, 0.20), SIMD3(0.28, 0.22, 0.18)),
            (SIMD3(0.52, 0.28, 0.20), SIMD3(0.62, 0.34, 0.24), SIMD3(0.28, 0.14, 0.10), SIMD3(0.38, 0.16, 0.12)),
            (SIMD3(0.30, 0.32, 0.36), SIMD3(0.38, 0.40, 0.44), SIMD3(0.16, 0.17, 0.20), SIMD3(0.20, 0.20, 0.24)),
            (SIMD3(0.50, 0.42, 0.30), SIMD3(0.62, 0.50, 0.32), SIMD3(0.28, 0.22, 0.14), SIMD3(0.40, 0.26, 0.12)),
            (SIMD3(0.48, 0.36, 0.36), SIMD3(0.58, 0.42, 0.42), SIMD3(0.26, 0.16, 0.16), SIMD3(0.36, 0.18, 0.18)),
            (SIMD3(0.34, 0.30, 0.26), SIMD3(0.44, 0.38, 0.32), SIMD3(0.16, 0.14, 0.12), SIMD3(0.22, 0.16, 0.12)),
            (SIMD3(0.42, 0.40, 0.36), SIMD3(0.72, 0.70, 0.64), SIMD3(0.24, 0.22, 0.18), SIMD3(0.30, 0.26, 0.18)),
            (SIMD3(0.28, 0.26, 0.24), SIMD3(0.36, 0.34, 0.32), SIMD3(0.12, 0.12, 0.12), SIMD3(0.18, 0.16, 0.14))
        ]
        let p = packs[max(0, min(packs.count - 1, id))]
        let k = fade * dim
        return (p.0 * k, p.1 * k, p.2 * k, p.3 * k)
    }

    private var aptRangeCache: [Int: (top: Float, bot: Float, sig: Float)] = [:]

    /// Bornes verticales de chute, déduites de la caméra courante : un immeuble naît
    /// entièrement au-dessus du bord haut de l'écran et n'est recyclé qu'une fois toute
    /// sa boîte (hauteur maximale + marge de rotation/dérive, perspective incluse) passée
    /// sous le bord bas. Calculé une fois par phase/caméra pour garder gen/frac stables.
    private func aptRange(near: Bool) -> (top: Float, bot: Float) {
        let m = pendingUni.viewProj
        let sig = m.columns.0.x + m.columns.1.y * 7
        let key = Int(scenePhase) * 2 + (near ? 1 : 0)
        if let c = aptRangeCache[key], abs(c.sig - sig) < 0.002 { return (c.top, c.bot) }
        func solveY(_ x: Float, _ z: Float, _ k: Float) -> Float? {
            let a = m.columns.1.y - k * m.columns.1.w
            let b = m.columns.0.y * x + m.columns.2.y * z + m.columns.3.y
                - k * (m.columns.0.w * x + m.columns.2.w * z + m.columns.3.w)
            if abs(a) < 1e-6 { return nil }
            return -b / a
        }
        let xs: [Float] = near ? [-14.6, -11.2, 11.2, 14.6] : [-30, -16, 16, 30]
        let zs: [Float] = near ? [-7.5, -13.0] : [-22, -38]
        let hMax: Float = near ? 15.5 : 20.0
        let margin: Float = 2.0
        var bot: Float = 1e9
        var top: Float = -1e9
        for x in xs {
            for z in zs {
                if let yb = solveY(x, z, -1) { bot = min(bot, yb) }
                if let yt = solveY(x, z, 1) { top = max(top, yt) }
            }
        }
        var r = (top: top + 1.0, bot: bot - hMax - margin)
        if !(r.top.isFinite && r.bot.isFinite) || r.top - r.bot < 12 {
            r = near ? (top: 20.0, bot: -9.0 - hMax) : (top: 24.0, bot: -13.0 - hMax)
        }
        /* Correctif saccades (30 nov) : la caméra bouge sans arrêt (balancement du menu,
           tremblement à chaque effondrement/ligne). Avant, chaque petit mouvement recalculait
           les bornes, donc la course, donc gen/frac : comme la position dépend de
           temps ÷ période, une variation de 1 % de la course × plusieurs minutes de jeu
           faisait sauter, reculer ou geler les immeubles. On garde maintenant les bornes
           (avec 1,5 de marge pour le balancement) tant que la caméra ne change pas
           vraiment (> 15 % de la course : redimensionnement, changement de phase). */
        r = (top: r.top + 1.5, bot: r.bot - 1.5)
        if let c = aptRangeCache[key] {
            let tr = max(8, c.top - c.bot)
            if abs(r.top - c.top) < 0.15 * tr && abs(r.bot - c.bot) < 0.15 * tr {
                aptRangeCache[key] = (c.top, c.bot, sig)
                return (c.top, c.bot)
            }
        }
        aptRangeCache[key] = (r.top, r.bot, sig)
        return r
    }

    /// Immeubles qui tombent en continu (vitesse liée au temps du jeu, donc au
    /// delta-time). Quand un bloc est complètement sorti par le bas, un nouveau
    /// recommence en haut, avec une autre couleur ET une autre structure.
    private func placeFallingApartments(time: Float, count: Int, near: Bool, dim: Float) {
        let rng = aptRange(near: near)
        let topY: Float = rng.top
        let botY: Float = rng.bot
        let travel = max(8, topY - botY)
        for i in 0..<count {
            /* Vitesse propre à chaque voie (0,75× à 1,25×) : timings erratiques, jamais synchrones.
               Tout dérive de snap.time : fluide et indépendant du framerate. */
            /* Vitesse propre à chaque descente (recalculée à chaque génération), fluide, basée sur le temps. */
            func fallPeriod(_ g: Int) -> Float {
                let k = 0.68 + 0.72 * self.aptHash((i &+ 5) &* 977 &+ g &* 131 &+ (near ? 31 : 7))
                return travel / max(0.4, (near ? 2.1 : 2.0) * k)
            }
            var acc: Float = 0
            var gen = 0
            let avgP = travel / 2.05
            var guess = max(0, Int(time / avgP) - 2)
            if guess > 0 {
                var t0: Float = 0
                for g in 0..<guess { t0 += fallPeriod(g) }
                if t0 > time {
                    while guess > 0 && t0 > time {
                        guess -= 1
                        t0 -= fallPeriod(guess)
                    }
                }
                acc = t0
                gen = guess
            }
            while acc + fallPeriod(gen) <= time && gen < 100000 {
                acc += fallPeriod(gen)
                gen += 1
            }
            let period = fallPeriod(gen)
            var frac = period > 0.001 ? (time - acc) / period : 0
            if frac < 0 { frac = 0 }
            if frac > 1 { frac = 1 }
            /* frac est déjà linéaire en temps (vitesse constante pendant une descente). */
            let base = (i &+ 1) &* 97 &+ gen &* 131 &+ (near ? 401 : 11)
            let prevBase = (i &+ 1) &* 97 &+ (gen - 1) &* 131 &+ (near ? 401 : 11)
            let prevCombo: AptCombo? = (gen > 0) ? aptMakeCombo(aptPickSeed(prevBase, prev: nil).0) : nil
            let picked = aptPickSeed(base, prev: prevCombo)
            let seed = picked.0
            let combo = picked.1
            let side: Float = (i % 2 == 0) ? -1 : 1
            let hx = aptHash(seed &+ 3)
            let hz = aptHash(seed &+ 7)
            let pz: Float = near ? (-7.5 - hz * 5.5) : (-22.0 - hz * 16.0)
            var px: Float = near ? side * (11.2 + hx * 3.4) : side * (16.0 + hx * 14.0)
            if !near {
                /* Menu : tours dans les bandes visibles à gauche/droite de la carte
                   (|x écran| de 0,58 à 0,95), donc toutes visibles et toutes en chute. */
                let m = pendingUni.viewProj
                let k: Float = side * (0.58 + 0.37 * hx)
                let a = m.columns.0.x - k * m.columns.0.w
                let b = m.columns.2.x * pz + m.columns.3.x - k * (m.columns.2.w * pz + m.columns.3.w)
                if abs(a) > 1e-6 {
                    let cand = -b / a
                    if cand.isFinite && abs(cand) < 80 { px = cand }
                }
            }
            let sway = sin(time * 0.55 + Float(i) * 1.3) * (near ? 0.18 : 0.35)
            let py = topY + (botY - topY) * frac
            let scale = (near ? 0.85 : 0.90) + aptHash(seed &+ 21) * (near ? 0.30 : 0.45)
            let floors = combo.floors
            let yaw0 = (aptHash(seed &+ 29) - 0.5) * (near ? 0.35 : 0.5)
            /* Proportions d'immeuble : façade large (≈1,6× la profondeur), étages ~3 m. */
            let foot: Float = (near ? 2.0 : (2.3 + aptHash(seed &+ 31) * 0.9)) * scale
            let fw = foot * 1.6
            let fd = foot * 0.85
            let floorH: Float = (near ? 1.05 : 1.10) * scale
            let plinthH: Float = 0.55 * scale
            let htot = plinthH + Float(floors) * floorH + 0.5 * scale
            let cyC = htot * 0.5
            /* Mouvement chaotique d'ensemble : roulis/tangage qui grandissent, rotation lente. */
            let lean = (aptHash(seed &+ 61) - 0.5) * 2
            let late = max(0, min(1, (frac - 0.30) / 0.55))
            let tiltZ = sin(time * 0.5 + Float(i) * 2.1) * 0.06 + lean * 0.55 * late * late
            let tiltX = sin(time * 0.7 + Float(i)) * 0.05 + (aptHash(seed &+ 63) - 0.5) * 0.8 * late * late
            let yaw = yaw0 + (aptHash(seed &+ 65) - 0.5) * 1.2 * late
            let parent = trs(px + sway, py + cyC, pz, tiltX, yaw, tiltZ, 1, 1, 1)
            let pal = aptPalette(combo.palette, fade: 1, dim: dim, brick: !near)
            let concrete = SIMD3<Float>(0.50, 0.48, 0.45) * dim
            let concreteDk = SIMD3<Float>(0.30, 0.29, 0.28) * dim
            let metal = SIMD3<Float>(0.16, 0.16, 0.18) * dim
            let roofC = pal.roof

            /* Détachement : chaque morceau lâche à son propre instant (aléatoire), puis tombe
               plus vite que l'immeuble, dérive et tournoie. Aucun morceau ne reste en place. */
            struct Off { var x: Float; var y: Float; var z: Float; var rx: Float; var ry: Float; var rz: Float }
            func off(_ k: Int, _ td: Float) -> Off {
                let d = max(0, frac - td)
                if d <= 0 { return Off(x: 0, y: 0, z: 0, rx: 0, ry: 0, rz: 0) }
                let r = { (n: Int) -> Float in self.aptHash(seed &+ k &* 7 &+ n) - 0.5 }
                return Off(x: r(1) * 2 * 9 * d, y: -22 * d * d + r(2) * 6 * d, z: r(3) * 2 * 6 * d,
                           rx: r(4) * 2 * 6 * d, ry: r(5) * 2 * 6 * d, rz: r(6) * 2 * 5 * d)
            }
            func put(_ lx: Float, _ ly: Float, _ lz: Float, _ o: Off, _ sx: Float, _ sy: Float, _ sz: Float, _ c: SIMD3<Float>, kind: Float = 0, emis: Float = 0) {
                let m = parent * trs(lx + o.x, ly - cyC + o.y, lz + o.z, o.rx, o.ry, o.rz, sx, sy, sz)
                push(&opaque, m, c, 0.9, 0, kind, -1, emis)
            }
            func worldPos(_ lx: Float, _ ly: Float, _ lz: Float, _ o: Off) -> SIMD3<Float> {
                let v = parent * SIMD4<Float>(lx + o.x, ly - cyC + o.y, lz + o.z, 1)
                return SIMD3(v.x, v.y, v.z)
            }
            let none0 = Off(x: 0, y: 0, z: 0, rx: 0, ry: 0, rz: 0)
            _ = none0

            /* Socle béton + porte. */
            let oBase = off(8, 0.30 + 0.35 * aptHash(seed &+ 70))
            put(0, plinthH * 0.5, 0, oBase, fw + 0.30 * scale, plinthH, fd + 0.30 * scale, concreteDk)
            put(0, plinthH + floorH * 0.28, fd * 0.5 + 0.02, oBase, 0.42 * scale, floorH * 0.56, 0.06 * scale, metal)
            put(0, plinthH + floorH * 0.60, fd * 0.5 + 0.18 * scale, oBase, 0.70 * scale, 0.06 * scale, 0.40 * scale, concrete)

            let nWin = 3 + combo.windows            /* 3, 4 ou 5 fenêtres de façade */
            let winW: Float = (combo.windows == 2 ? 0.30 : 0.38) * scale
            let winH: Float = (combo.windows == 1 ? 0.62 : 0.50) * scale
            for f in 0..<floors {
                let fy = plinthH + Float(f) * floorH
                let fv: Float = near ? 1.0 : (0.86 + 0.28 * aptHash(seed &+ 300 &+ f))
                let td = 0.04 + 0.42 * aptHash(seed &+ 600 &+ f) /* se brisent pendant la chute, avant le bas */
                let o = off(20 + f, td)
                let wall = pal.mid * fv
                let wallSide = pal.edge * fv * 1.35
                /* Corps de l'étage : un bloc brique/béton plein. */
                put(0, fy + floorH * 0.5, 0, o, fw, floorH - 0.02 * scale, fd, wall)
                /* Face latérale (vers le centre) un peu plus sombre. */
                let sxn: Float = (px < 0) ? 1 : -1
                put(sxn * (fw * 0.5 + 0.005), fy + floorH * 0.5, 0, o, 0.02 * scale, floorH - 0.05 * scale, fd - 0.04 * scale, wallSide)
                /* Dalle béton en saillie entre les étages. */
                put(0, fy + floorH, 0, o, fw + 0.12 * scale, 0.08 * scale, fd + 0.12 * scale, concrete)
                if f > 0 {
                    /* Rangée de fenêtres (façade), appuis béton, vitrages allumés ou sombres. */
                    for w in 0..<nWin {
                        let wx = (Float(w) - Float(nWin - 1) * 0.5) * (fw * 0.86 / Float(nWin))
                        let lit = aptHash(seed &+ 200 &+ f * 7 &+ w) > 0.42
                        let pane = lit ? SIMD3<Float>(0.62, 0.48, 0.24) * dim : SIMD3<Float>(0.09, 0.11, 0.15) * dim
                        let ow = off(100 + f * 8 + w, td + 0.04 * aptHash(seed &+ 700 &+ f * 8 + w))
                        put(wx, fy + floorH * 0.55, fd * 0.5 + 0.015 * scale, ow, winW, winH, 0.05 * scale, pane, kind: lit ? 0 : 5, emis: lit ? 0.30 : 0)
                        put(wx, fy + floorH * 0.55 - winH * 0.5 - 0.03 * scale, fd * 0.5 + 0.04 * scale, ow, winW + 0.08 * scale, 0.04 * scale, 0.09 * scale, concrete)
                    }
                    /* Fenêtres de la face latérale visible. */
                    for w in 0..<2 {
                        let wz = (Float(w) - 0.5) * (fd * 0.5)
                        let lit = aptHash(seed &+ 260 &+ f * 3 &+ w) > 0.5
                        let pane = lit ? SIMD3<Float>(0.60, 0.46, 0.22) * dim : SIMD3<Float>(0.09, 0.11, 0.15) * dim
                        put(sxn * (fw * 0.5 + 0.02 * scale), fy + floorH * 0.55, wz, o, 0.05 * scale, winH, winW * 0.9, pane, kind: lit ? 0 : 5, emis: lit ? 0.28 : 0)
                    }
                    /* Balcons : dalle + garde-corps métal ; chacun se détache à son heure. */
                    let wantBalcony = (combo.balcony == 2) || (combo.balcony == 1 && (f % 2 == 0))
                    if wantBalcony {
                        let ob = off(180 + f, td * 0.5 + 0.15 * aptHash(seed &+ 710 &+ f))
                        let bw = fw * 0.46
                        put(0, fy + 0.04 * scale, fd * 0.5 + 0.17 * scale, ob, bw, 0.07 * scale, 0.34 * scale, concrete)
                        put(0, fy + 0.20 * scale, fd * 0.5 + 0.33 * scale, ob, bw, 0.22 * scale, 0.03 * scale, metal)
                        put(-bw * 0.5, fy + 0.20 * scale, fd * 0.5 + 0.17 * scale, ob, 0.03 * scale, 0.22 * scale, 0.34 * scale, metal)
                        put(bw * 0.5, fy + 0.20 * scale, fd * 0.5 + 0.17 * scale, ob, 0.03 * scale, 0.22 * scale, 0.34 * scale, metal)
                    }
                    /* Locataire à la fenêtre centrale : s'enfuit quand son étage lâche. */
                    if aptHash(seed &+ 240 &+ f) > 0.40 {
                        let wp = worldPos(0, fy + floorH * 0.45, fd * 0.5 + 0.05 * scale, o)
                        addTenant(px: wp.x, py: wp.y, pz: wp.z, yaw: yaw, scale: scale, seed: seed &+ f &* 13,
                                  cycleT: frac, collStart: td, fade: 1, fleeing: frac >= td)
                    }
                }
            }
            /* Toit plat avec acrotère, puis équipement distinct : 0 climatiseurs, 1 cage d'escalier + antenne,
               2 château d'eau, 3 panneaux solaires. */
            let topY0 = plinthH + Float(floors) * floorH
            let oRoof = off(120, 0.04 + 0.45 * aptHash(seed &+ 72))
            put(0, topY0 + 0.07 * scale, 0, oRoof, fw + 0.16 * scale, 0.14 * scale, fd + 0.16 * scale, roofC)
            put(0, topY0 + 0.20 * scale, fd * 0.5 + 0.08 * scale, oRoof, fw + 0.16 * scale, 0.14 * scale, 0.05 * scale, concrete)
            put(0, topY0 + 0.20 * scale, -fd * 0.5 - 0.08 * scale, oRoof, fw + 0.16 * scale, 0.14 * scale, 0.05 * scale, concrete)
            put(-fw * 0.5 - 0.08 * scale, topY0 + 0.20 * scale, 0, oRoof, 0.05 * scale, 0.14 * scale, fd + 0.16 * scale, concrete)
            put(fw * 0.5 + 0.08 * scale, topY0 + 0.20 * scale, 0, oRoof, 0.05 * scale, 0.14 * scale, fd + 0.16 * scale, concrete)
            let oTop = off(130, 0.04 + 0.45 * aptHash(seed &+ 74))
            switch combo.roof {
            case 1:
                put(-fw * 0.22, topY0 + 0.40 * scale, 0, oTop, fw * 0.24, 0.50 * scale, fd * 0.45, concreteDk)
                put(fw * 0.25, topY0 + 0.80 * scale, 0, oTop, 0.04 * scale, 1.2 * scale, 0.04 * scale, metal)
            case 2:
                for lx in [-0.5, 0.5] as [Float] { put(fw * 0.22 + lx * 0.16 * scale, topY0 + 0.30 * scale, 0, oTop, 0.04 * scale, 0.35 * scale, 0.04 * scale, metal) }
                put(fw * 0.22, topY0 + 0.62 * scale, 0, oTop, 0.55 * scale, 0.45 * scale, 0.55 * scale, SIMD3<Float>(0.34, 0.20, 0.14) * dim)
            case 3:
                for k in 0..<3 {
                    put((Float(k) - 1) * fw * 0.28, topY0 + 0.30 * scale, 0, oTop, fw * 0.22, 0.04 * scale, fd * 0.55, SIMD3<Float>(0.10, 0.14, 0.22) * dim)
                }
            default:
                for k in 0..<3 {
                    put((Float(k) - 1) * fw * 0.26, topY0 + 0.30 * scale, (k % 2 == 0 ? 1 : -1) * fd * 0.15, oTop, 0.38 * scale, 0.24 * scale, 0.38 * scale, SIMD3<Float>(0.58, 0.58, 0.60) * dim)
                }
            }
        }
    }

    private func addCollapsingApartments(_ time: Float, _ pal: CyclePalette) {
        _ = pal
        if !MetalRenderer.xflags.contains("apt") { placeFallingApartments(time: time, count: 7, near: false, dim: 1.0) }
    }

    private func addDecor(_ time: Float, _ pal: CyclePalette) {
        let far = sin(time * 0.17) * 1.6
        let near = sin(time * 0.73) * 1.3
        /* Piliers lointains et briques volantes : gris/beige neutres, sans accent vert. */
        let shaft = SIMD3<Float>(0.18, 0.18, 0.19)
        let cap = SIMD3<Float>(0.34, 0.32, 0.29)
        let slab = SIMD3<Float>(0.30, 0.28, 0.25)
        let flyA = SIMD3<Float>(0.62, 0.22, 0.15) /* brique rouge */
        let flyB = SIMD3<Float>(0.46, 0.16, 0.11) /* brique foncée */
        let flyC = SIMD3<Float>(0.70, 0.30, 0.20) /* terre cuite */
        /* Colonnes et dalle retirées (demande Julien) : seuls restent les sept
           blocs 3D en apesanteur qui s'effondrent, plus les briques volantes. */
        _ = (shaft, cap, slab, far)
        /* Immeubles 3D qui tombent en continu (temps / delta-time).
           Sortis par le bas, ils reprennent en haut avec une autre couleur et structure. */
        addCollapsingApartments(time, pal)
        if scenePhase == BF_PHASE_PLAY || scenePhase == BF_PHASE_PAUSE {
            addSideApartments(time, pal)
        }
        for i in 0..<12 {
            let a = time * 0.35 + Float(i) * 0.7
            let x = sin(a) * 13 + near
            let y = 3.5 + Float(i % 6) * 2.8 + cos(a * 0.8) * 0.5
            let c = (i % 3 == 0) ? flyA : ((i % 3 == 1) ? flyB : flyC)
            push(&opaque, trs(x, y, -9, a, a * 0.4, 0, 0.42, 0.42, 0.42), c, 0.95, 0, 5, -1, 0)
        }
    }

    private var frameSpring: [SIMD4<Float>] = []   /* ox, oy, vx, vy */
    private var frameSpringT: Float = -1

    /// Répulsion des briques 3D du cadre du plateau (menu) : même loi que les cadres 2D,
    /// en unités monde (rayon 3,4, poussée max 1,7), ressort amorti pour le retour.
    private func frameRepelOffsets(time: Float) -> [SIMD2<Float>] {
        if frameSpring.count != frameModels.count { frameSpring = [SIMD4<Float>](repeating: .zero, count: frameModels.count); frameSpringT = -1 }
        var dt: Float = 0
        if frameSpringT >= 0 { dt = max(0, min(0.05, time - frameSpringT)) }
        frameSpringT = time
        /* Curseur -> point du plan z = 0 */
        var cursor: SIMD2<Float>? = nil
        if let v = uiView, v.drawableSize.width > 1 {
            let p = uiPointer()
            if p.x > -9000 {
                let nx = p.x / Float(v.drawableSize.width) * 2 - 1
                let ny = 1 - p.y / Float(v.drawableSize.height) * 2
                let m = pendingUni.viewProj
                let a1 = m.columns.0.x - nx * m.columns.0.w, b1 = m.columns.1.x - nx * m.columns.1.w, c1 = -(m.columns.3.x - nx * m.columns.3.w)
                let a2 = m.columns.0.y - ny * m.columns.0.w, b2 = m.columns.1.y - ny * m.columns.1.w, c2 = -(m.columns.3.y - ny * m.columns.3.w)
                let det = a1 * b2 - a2 * b1
                if abs(det) > 1e-8 { cursor = SIMD2((c1 * b2 - c2 * b1) / det, (a1 * c2 - a2 * c1) / det) }
            }
        }
        let radius: Float = 3.4, maxPush: Float = 1.7, k: Float = 20, damp: Float = 6.5
        var out = [SIMD2<Float>](repeating: .zero, count: frameModels.count)
        for i in 0..<frameModels.count {
            let hx = frameModels[i].columns.3.x
            let hy = frameModels[i].columns.3.y
            var tx: Float = 0, ty: Float = 0
            if let c = cursor {
                let dx = hx - c.x, dy = hy - c.y
                let d = max(0.05, (dx * dx + dy * dy).squareRoot())
                if d < radius {
                    let w = (radius - d) / radius
                    let s = w * w * (3 - 2 * w)
                    tx = dx / d * s * maxPush
                    ty = dy / d * s * maxPush
                }
            }
            var st = frameSpring[i]
            st.z += ((tx - st.x) * k - st.z * damp) * dt
            st.w += ((ty - st.y) * k - st.w * damp) * dt
            st.x += st.z * dt
            st.y += st.w * dt
            frameSpring[i] = st
            out[i] = SIMD2(st.x, st.y)
        }
        return out
    }

    private func ensureFrame() {
        if !frameModels.isEmpty { return }
        let cell: Float = 1.05
        let x0 = (0 - 4.5) * cell
        let x1 = (9 - 4.5) * cell
        let y1 = Float(BF_VISIBLE - 1) * cell
        let left = x0 - 0.95
        let right = x1 + 0.95
        let bottom: Float = -0.7
        let top = y1 + 0.95
        var y = bottom
        var row = 0
        while y <= top {
            let shift: Float = (row & 1) == 0 ? 0 : 0.16
            frameModels.append(trs(left, y, shift, 0, 0, 0, 0.52, 0.30, 0.58))
            frameModels.append(trs(left - 0.48, y, -0.12, 0, 0, 0, 0.42, 0.30, 0.5))
            frameModels.append(trs(right, y, shift, 0, 0, 0, 0.52, 0.30, 0.58))
            frameModels.append(trs(right + 0.48, y, -0.12, 0, 0, 0, 0.42, 0.30, 0.5))
            y += 0.40
            row += 1
        }
        var x = left
        var col = 0
        while x <= right {
            let shift: Float = (col & 1) == 0 ? 0 : 0.22
            frameModels.append(trs(x + shift, top, 0, 0, 0, 0, 0.55, 0.32, 0.62))
            frameModels.append(trs(x + shift, bottom, 0, 0, 0, 0, 0.55, 0.32, 0.62))
            x += 0.72
            col += 1
        }
    }

    private func push(_ list: inout [GPUInstance], _ model: float4x4, _ rgb: SIMD3<Float>, _ rough: Float, _ metal: Float, _ kind: Float, _ ao: Float, _ emis: Float) {
        if list.count >= maxInst / 2 { return }
        list.append(GPUInstance(model: model, color: SIMD4(rgb, emis), mat: SIMD4(rough, metal, kind, ao)))
    }

    private func paintUI(_ ui: InterfaceModel, _ w: Float, _ h: Float) {
        for mark in ui.marks {
            switch mark {
            case let .fill(r, c, a):
                quad(r.x, r.y, r.w, r.h, PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1), SIMD4(c, a))
            case let .bricks(r, thick, face, light, mortar):
                strokeBricks(r, thick, face, light, mortar, still: false)
            case let .stillBricks(r, thick, face, light, mortar):
                strokeBricks(r, thick, face, light, mortar, still: true)
            case let .text(x, y, scale, string, color, maxW, center):
                if uiRepelText {
                    let ptr = uiPointer()
                    let side = min(w, h)
                    let radius = max(70, side * 0.09)
                    let push = max(8, side * 0.011)
                    PixelFont.draw(string, x: x, y: y, scale: scale, color: color, maxWidth: maxW, center: center, atlas: atlas) { qx, qy, qw, qh, uv, col in
                        /* Centre du caractère (même centre pour la lettre et son accent). */
                        let cx = qx + qw * 0.5
                        let cy = qy + qh * 0.5
                        let d = textRepel(cx, cy, ptr, radius, push)
                        quad(qx + d.x, qy + d.y, qw, qh, uv, col)
                    }
                } else {
                    PixelFont.draw(string, x: x, y: y, scale: scale, color: color, maxWidth: maxW, center: center, atlas: atlas) { qx, qy, qw, qh, uv, col in
                        quad(qx, qy, qw, qh, uv, col)
                    }
                }
            case let .brickFill(r, thick, c, a):
                paintBrickFill(r, thick, c, a)
            case let .mini(r, piece, color):
                mini(r, piece, color)
            case let .titleArt(r, time):
                /* Le logo 3D (blocs extrudés, rotation axe X seulement) remplace l'aplat 2D. */
                if iceIntro?.active == true { break }
                _ = (r, time)
            case let .fall(time, spawnY):
                let n = artQuads.withUnsafeMutableBufferPointer { bf_menu_fall(time, w, h, 1, spawnY, $0.baseAddress, Int32($0.count)) }
                paintArtQuads(Int(n))
            case let .decor(time):
                let n = artQuads.withUnsafeMutableBufferPointer { bf_menu_decor(time, w, h, 1, $0.baseAddress, Int32($0.count)) }
                paintArtQuads(Int(n))
            case let .heads(r, time, hoverWho, focusWho, selectedWho):
                let n = artQuads.withUnsafeMutableBufferPointer { bf_menu_heads(time, r.x, r.y, r.w, r.h, hoverWho, focusWho, selectedWho, $0.baseAddress, Int32($0.count)) }
                paintArtQuads(Int(n))
            case let .speaker(r, mood):
                paintSpeaker(r, mood)
            case let .glow(r, edge):
                paintGlow(r, edge)
            case let .portrait(r, who, mood):
                let spans = FaceArt.spans(who: who, mood: mood)
                let maxX = spans.map { $0.x + $0.w }.max() ?? 1
                let maxY = spans.map { $0.y + $0.h }.max() ?? 1
                let s = min(r.w / Float(maxX), r.h / Float(maxY))
                for sp in spans {
                    quad(r.x + Float(sp.x) * s, r.y + Float(sp.y) * s, Float(sp.w) * s, Float(sp.h) * s, PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1), SIMD4(sp.color, 1))
                }
            case let .slider(r, value, track, fill, knob):
                quad(r.x, r.y + r.h * 0.35, r.w, r.h * 0.3, PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1), SIMD4(track, 1))
                quad(r.x, r.y + r.h * 0.35, r.w * value, r.h * 0.3, PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1), SIMD4(fill, 1))
                let kx = r.x + r.w * value - r.h * 0.35
                quad(kx, r.y, r.h * 0.7, r.h, PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1), SIMD4(knob, 1))
            }
        }
        _ = h
    }

    static let uiMax = 300000 // sommets d'interface : titre + figurines en voxels
    /// Sommets d'interface refusés faute de place (cumul depuis resetUiSommetsPerdus).
    static var uiSommetsPerdus = 0
    static func resetUiSommetsPerdus() { uiSommetsPerdus = 0 }
    static func noterSommetsPerdus(_ n: Int) {
        if uiSommetsPerdus > Int.max - n { uiSommetsPerdus = Int.max }
        else { uiSommetsPerdus += n }
    }
    private var artQuads = [BfArtQuad](repeating: BfArtQuad(), count: Int(BF_VOXEL_QUADS_MAX))
    private var uiTime: Float = 0
    private var uiRepelText = false

    /// Bulle de répulsion des caractères : poussée radiale lisse (nulle au bord de la bulle et au centre exact).
    private func textRepel(_ cx: Float, _ cy: Float, _ ptr: SIMD2<Float>, _ radius: Float, _ push: Float) -> SIMD2<Float> {
        let dx = cx - ptr.x
        let dy = cy - ptr.y
        let d2 = dx * dx + dy * dy
        if d2 >= radius * radius || d2 < 0.25 { return .zero }
        let d = d2.squareRoot()
        let f = 1 - d / radius
        let k = push * f * f * (3 - 2 * f) * min(1, d / (radius * 0.12))
        return SIMD2(dx / d * k, dy / d * k)
    }

    /// Fond calé dans le contour INTÉRIEUR du cadre de briques, découpé en cellules qui suivent
    /// les briques repoussées (même état de ressort que paintSandBrick) : le fond s'étire avec
    /// la bordure et ne dépasse jamais le contour, même quand une brique rentre vers l'intérieur.
    private func paintBrickFill(_ r: UIRect, _ thick: Float, _ c: SIMD3<Float>, _ a: Float) {
        let solid = PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1)
        let t = max(thick, 7)
        let br: Float = max(12, t * 1.55)
        let th: Float = min(max(7, t), min(r.w, r.h) * 0.42)
        let ptr = uiPointer()
        let seam: Float = 0.8 // glisse sous la brique : pas de liseré entre fond et bordure
        func off(_ hx: Float, _ hy: Float) -> SIMD2<Float> {
            var ox = hx
            var oy = hy
            bf_ui_brick_offset(hx, hy, ptr.x, ptr.y, uiTime, &ox, &oy)
            return SIMD2(ox - hx, oy - hy)
        }
        var cols: [(x0: Float, x1: Float, top: Float, bot: Float)] = []
        var x = r.x
        while x < r.x + r.w - 0.5 {
            let bw = min(br - 1.4, r.x + r.w - x)
            if bw < 3 { break }
            let hx = x + bw * 0.5
            let dt = off(hx, r.y + th * 0.5)
            let db = off(hx, r.y + r.h - th * 0.5)
            cols.append((x, x + br, r.y + th + dt.y - seam, r.y + r.h - th + db.y + seam))
            x += br
        }
        var rows: [(y0: Float, y1: Float, left: Float, right: Float)] = []
        var y = r.y + th
        while y < r.y + r.h - th - 0.5 {
            let bh = min(br - 1.4, r.y + r.h - th - y)
            if bh < 3 { break }
            let hy = y + bh * 0.5
            let dl = off(r.x + th * 0.5, hy)
            let dr = off(r.x + r.w - th * 0.5, hy)
            rows.append((y, y + br, r.x + th + dl.x - seam, r.x + r.w - th + dr.x + seam))
            y += br
        }
        if cols.isEmpty {
            quad(r.x + th, r.y + th, r.w - th * 2, r.h - th * 2, solid, SIMD4(c, a))
            return
        }
        if rows.isEmpty {
            rows.append((r.y + th, r.y + r.h - th, r.x + th - seam, r.x + r.w - th + seam))
        }
        cols[0].x0 = -.greatestFiniteMagnitude
        cols[cols.count - 1].x1 = .greatestFiniteMagnitude
        rows[0].y0 = -.greatestFiniteMagnitude
        rows[rows.count - 1].y1 = .greatestFiniteMagnitude
        for col in cols {
            for row in rows {
                let x0 = max(col.x0, row.left)
                let x1 = min(col.x1, row.right)
                let y0 = max(row.y0, col.top)
                let y1 = min(row.y1, col.bot)
                if x1 > x0 + 0.01, y1 > y0 + 0.01 {
                    quad(x0, y0, x1 - x0, y1 - y0, solid, SIMD4(c, a))
                }
            }
        }
    }
    private var speakerWho = 0
    private var speakerOn: Float = -100
    private var speakerOff: Float = -1
    private var speakerMood = BfFaceMood()

    /// Quads projetés par le cœur : deux triangles (0,1,2) et (0,2,3), texture pleine.
    private func paintArtQuads(_ n: Int) {
        for i in 0..<min(n, artQuads.count) {
            if texts.count + 6 > MetalRenderer.uiMax - 6 {
                MetalRenderer.noterSommetsPerdus(6)
                continue
            }
            let q = artQuads[i]
            let c = SIMD4<Float>(q.r, q.g, q.b, q.a)
            let uv = SIMD2<Float>(-1, -1)
            let p0 = SIMD2(q.x.0, q.y.0), p1 = SIMD2(q.x.1, q.y.1), p2 = SIMD2(q.x.2, q.y.2), p3 = SIMD2(q.x.3, q.y.3)
            texts.append(UIVertex(xy: p0, uv: uv, color: c))
            texts.append(UIVertex(xy: p1, uv: uv, color: c))
            texts.append(UIVertex(xy: p2, uv: uv, color: c))
            texts.append(UIVertex(xy: p0, uv: uv, color: c))
            texts.append(UIVertex(xy: p2, uv: uv, color: c))
            texts.append(UIVertex(xy: p3, uv: uv, color: c))
        }
    }

    /// Brillance jaune qui pulse : halo autour du bouton, puis contour (le libellé est peint après).
    private func paintGlow(_ r: UIRect, _ edge: Bool) {
        let p = bf_ui_glow(uiTime)
        let solid = PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1)
        if !edge {
            for i in stride(from: 3, through: 1, by: -1) {
                let e = Float(i) * (2 + 2 * p) * max(1, r.h / 36)
                quad(r.x - e, r.y - e, r.w + 2 * e, r.h + 2 * e, solid, SIMD4(1, 0.86, 0.18, (0.07 + 0.08 * p) * Float(4 - i) / 3))
            }
        } else {
            let k = max(3, r.h / 12)
            let c = SIMD4<Float>(1, 0.9, 0.25, 0.55 + 0.45 * p)
            quad(r.x - 1, r.y - 1, r.w + 2, k, solid, c)
            quad(r.x - 1, r.y + r.h - k + 1, r.w + 2, k, solid, c)
            quad(r.x - 1, r.y - 1, k, r.h + 2, solid, c)
            quad(r.x + r.w - k + 1, r.y - 1, k, r.h + 2, solid, c)
        }
    }

    /// Grosse tête de l'orateur : entre en glissant avec un rebond, parle, cligne, sort à la fin de la bulle.
    private func paintSpeaker(_ r: UIRect, _ mood: FaceMood) {
        let now = uiTime
        let who = mood.visible ? mood.who : 0
        if who != 0 && who != speakerWho {
            speakerWho = who
            speakerOn = now
            speakerOff = -1
        } else if who == 0 && speakerWho != 0 && speakerOff < 0 {
            speakerOff = now
        }
        if speakerWho == 0 { return }
        if who != 0 {
            speakerMood = FaceArt.coreMood(mood)
        } else {
            speakerMood.time = now
        }
        let off: Float = speakerOff < 0 ? -1 : now - speakerOff
        var m = speakerMood
        let n = artQuads.withUnsafeMutableBufferPointer { bf_speaker_head(&m, now - speakerOn, off, r.x, r.y, r.w, r.h, $0.baseAddress, Int32($0.count)) }
        if n == 0 && off >= 0 { speakerWho = 0 }
        paintArtQuads(Int(n))
    }

    /// Grand titre graphique : rectangles produits par le cœur (bf_title_art), mis à l'échelle dans r.
    private func paintTitleArt(_ r: UIRect, _ time: Float, _ accent: SIMD3<Float>) {
        var aw: Float = 0
        var ah: Float = 0
        bf_title_art_size(&aw, &ah)
        if aw <= 0 || ah <= 0 || r.w <= 0 || r.h <= 0 { return }
        let cap = Int(BF_TITLE_ART_MAX)
        var buf = [BfArtRect](repeating: BfArtRect(), count: cap)
        let n = Int(buf.withUnsafeMutableBufferPointer { bf_title_art(time, $0.baseAddress, Int32(cap)) })
        var k = r.w / aw
        if ah * k > r.h { k = r.h / ah }
        let ox = r.x + (r.w - aw * k) * 0.5
        let oy = r.y + (r.h - ah * k) * 0.5
        let solid = PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1)
        for i in 0..<n {
            let q = buf[i]
            let rgb = q.tint == Int32(BF_ART_TINT_ACCENT) ? accent : SIMD3<Float>(q.r, q.g, q.b)
            quad(ox + q.x * k, oy + q.y * k, q.w * k, q.h * k, solid, SIMD4(rgb, q.a))
        }
    }

    private func uiPointer() -> SIMD2<Float> {
        /* Vérification en capture hors écran : BF_TEST_POINTER="0.5,0.4" (fractions de l'écran). */
        if let f = MetalRenderer.testPointer, let v = uiView {
            if f.count == 2 { return SIMD2(f[0] * Float(v.drawableSize.width), f[1] * Float(v.drawableSize.height)) }
        }
        guard let v = uiView, let win = v.window else { return SIMD2(-99999, -99999) }
        let p = v.convert(win.mouseLocationOutsideOfEventStream, from: nil)
        let bw = v.bounds.width
        let bh = v.bounds.height
        guard bw > 1, bh > 1, v.drawableSize.width > 1, v.drawableSize.height > 1 else { return SIMD2(-99999, -99999) }
        let sx = v.drawableSize.width / bw
        let sy = v.drawableSize.height / bh
        return SIMD2(Float(p.x * sx), Float(v.drawableSize.height - p.y * sy))
    }

    private func paintSandBrick(_ hx: Float, _ hy: Float, _ bw: Float, _ bh: Float, _ face: SIMD3<Float>, _ light: SIMD3<Float>, alt: Bool, still: Bool) {
        var ox: Float = hx
        var oy: Float = hy
        if !still {
            let ptr = uiPointer()
            bf_ui_brick_offset(hx, hy, ptr.x, ptr.y, uiTime, &ox, &oy)
        }
        let x = ox - bw * 0.5
        let y = oy - bh * 0.5
        /* Tremblement visuel d'origine (brillance), conservé avec le décalage.
           Cadre figé : brillance constante, sinon les briques d'une rangée
           de style scintillent hors phase. */
        let shim: Float = still ? 1 : Float(0.90 + 0.10 * sin(Double(uiTime) * 2.15 + Double(hx) * 0.04 + Double(hy) * 0.03))
        /* Brique plus rouge, d'un rouge plus vif ; la déformation (répulsion) est inchangée. */
        let sand = SIMD3<Float>(0.84, 0.22, 0.14)
        let c = (sand * 0.70 + face * 0.30) * shim * (alt ? 1 : 0.86)
        let hi = (sand * 0.40 + light * 0.60) * shim
        let lo = c * 0.50
        let bev = max(1.4, min(bw, bh) * 0.22)
        let solid = PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1)
        quad(x + 1.2, y + 1.6, bw, bh, solid, SIMD4(c * 0.35, 0.55))
        quad(x, y, bw, bh, solid, SIMD4(c * 0.62, 1))
        quad(x, y, bw - bev, bev, solid, SIMD4(min(hi * 1.15, SIMD3(1, 1, 1)), 1))
        quad(x, y + bev, bev, bh - 2 * bev, solid, SIMD4(c * 1.08, 1))
        quad(x + bev, y + bev, bw - 2 * bev, bh - 2 * bev, solid, SIMD4(c, 1))
        quad(x + bw - bev, y + bev, bev, bh - bev, solid, SIMD4(lo, 1))
        quad(x + bev, y + bh - bev, bw - bev, bev, solid, SIMD4(lo * 0.9, 1))
        _ = hi
    }

    private func strokeBricks(_ r: UIRect, _ thick: Float, _ face: SIMD3<Float>, _ light: SIMD3<Float>, _ mortar: SIMD3<Float>, still: Bool) {
        let t = max(thick, 7)
        let br: Float = max(12, t * 1.55)
        let th: Float = min(max(7, t), min(r.w, r.h) * 0.42)
        _ = mortar
        var alt = false
        var x = r.x
        while x < r.x + r.w - 0.5 {
            let bw = min(br - 1.4, r.x + r.w - x)
            if bw < 3 { break }
            paintSandBrick(x + bw * 0.5, r.y + th * 0.5, bw, th, face, light, alt: alt, still: still)
            paintSandBrick(x + bw * 0.5, r.y + r.h - th * 0.5, bw, th, face, light, alt: !alt, still: still)
            x += br
            alt.toggle()
        }
        alt = true
        var y = r.y + th
        while y < r.y + r.h - th - 0.5 {
            let bh = min(br - 1.4, r.y + r.h - th - y)
            if bh < 3 { break }
            paintSandBrick(r.x + th * 0.5, y + bh * 0.5, th, bh, face, light, alt: alt, still: still)
            paintSandBrick(r.x + r.w - th * 0.5, y + bh * 0.5, th, bh, face, light, alt: !alt, still: still)
            y += br
            alt.toggle()
        }
    }

    private func mini(_ r: UIRect, _ piece: Int32, _ color: SIMD3<Float>) {
        var xs = [Int32](repeating: 0, count: 4)
        var ys = [Int32](repeating: 0, count: 4)
        let n = Int(xs.withUnsafeMutableBufferPointer { xp in
            ys.withUnsafeMutableBufferPointer { yp in bf_piece_cells(piece, 0, xp.baseAddress, yp.baseAddress) }
        })
        if n == 0 { return }
        var minX = Int(xs[0]), maxX = Int(xs[0]), minY = Int(ys[0]), maxY = Int(ys[0])
        for i in 0..<n {
            minX = min(minX, Int(xs[i])); maxX = max(maxX, Int(xs[i]))
            minY = min(minY, Int(ys[i])); maxY = max(maxY, Int(ys[i]))
        }
        let cols = Float(maxX - minX + 1)
        let rows = Float(maxY - minY + 1)
        let pad = min(r.w / cols, r.h / rows)
        let ox = r.x + (r.w - pad * cols) * 0.5
        let oy = r.y + (r.h - pad * rows) * 0.5
        let solid = PixelFont.UV(u0: -1, v0: -1, u1: -1, v1: -1)
        for i in 0..<n {
            let c = Float(Int(xs[i]) - minX)
            let row = Float(maxY - Int(ys[i]))
            quad(ox + c * pad, oy + row * pad, pad * 0.82, pad * 0.82, solid, SIMD4(color, 1))
        }
    }

    private func quad(_ x: Float, _ y: Float, _ w: Float, _ h: Float, _ uv: PixelFont.UV, _ c: SIMD4<Float>) {
        if w <= 0 || h <= 0 { return }
        if texts.count + 6 > MetalRenderer.uiMax - 6 {
            MetalRenderer.noterSommetsPerdus(6)
            return
        }
        texts.append(UIVertex(xy: SIMD2(x, y), uv: SIMD2(uv.u0, uv.v0), color: c))
        texts.append(UIVertex(xy: SIMD2(x + w, y), uv: SIMD2(uv.u1, uv.v0), color: c))
        texts.append(UIVertex(xy: SIMD2(x + w, y + h), uv: SIMD2(uv.u1, uv.v1), color: c))
        texts.append(UIVertex(xy: SIMD2(x, y), uv: SIMD2(uv.u0, uv.v0), color: c))
        texts.append(UIVertex(xy: SIMD2(x + w, y + h), uv: SIMD2(uv.u1, uv.v1), color: c))
        texts.append(UIVertex(xy: SIMD2(x, y + h), uv: SIMD2(uv.u0, uv.v1), color: c))
    }

    private func ensureTargets(_ w: Int, _ h: Int) -> Bool {
        if texW == w, texH == h, hdr != nil { return true }
        texW = w
        texH = h
        msaaColor = target(w, h, .rgba16Float, msaaCount, [.renderTarget], msaaCount > 1)
        msaaNorm = target(w, h, .rgba16Float, msaaCount, [.renderTarget], msaaCount > 1)
        msaaDepth = target(w, h, .depth32Float, msaaCount, [.renderTarget], msaaCount > 1)
        hdr = target(w, h, .rgba16Float, 1, [.renderTarget, .shaderRead], false)
        norm = target(w, h, .rgba16Float, 1, [.renderTarget, .shaderRead], false)
        let hw = max(2, w / 2)
        let hh = max(2, h / 2)
        ssao = target(hw, hh, .rgba16Float, 1, [.renderTarget, .shaderRead], false)
        ssaoBlur = target(hw, hh, .rgba16Float, 1, [.renderTarget, .shaderRead], false)
        previewDepth = target(w, h, .depth32Float, 1, [.renderTarget], false)
        bloomA = target(hw, hh, .rgba16Float, 1, [.renderTarget, .shaderRead], false)
        bloomB = target(hw, hh, .rgba16Float, 1, [.renderTarget, .shaderRead], false)
        return hdr != nil && norm != nil && ssao != nil && bloomA != nil && previewDepth != nil
    }

    private func target(_ w: Int, _ h: Int, _ format: MTLPixelFormat, _ samples: Int, _ usage: MTLTextureUsage, _ multi: Bool) -> MTLTexture? {
        let d = MTLTextureDescriptor()
        d.pixelFormat = format
        d.width = w
        d.height = h
        d.textureType = multi ? .type2DMultisample : .type2D
        d.sampleCount = samples
        d.usage = usage
        d.storageMode = .private
        return device.makeTexture(descriptor: d)
    }

    private func shadowPass(_ map: MTLTexture) -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor()
        p.depthAttachment.texture = map
        p.depthAttachment.loadAction = .clear
        p.depthAttachment.storeAction = .store
        p.depthAttachment.clearDepth = 1
        return p
    }

    private func scenePass(_ color: MTLTexture, _ normMS: MTLTexture, _ depth: MTLTexture, _ colorR: MTLTexture, _ normR: MTLTexture, _ pal: CyclePalette, resolve: Bool) -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor()
        let multi = msaaCount > 1
        p.colorAttachments[0].texture = multi ? color : colorR
        p.colorAttachments[0].resolveTexture = (multi && resolve) ? colorR : nil
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].storeAction = (multi && resolve) ? .multisampleResolve : .store
        p.colorAttachments[0].clearColor = MTLClearColor(red: Double(pal.bg.x), green: Double(pal.bg.y), blue: Double(pal.bg.z), alpha: 0)
        p.colorAttachments[1].texture = multi ? normMS : normR
        p.colorAttachments[1].resolveTexture = (multi && resolve) ? normR : nil
        p.colorAttachments[1].loadAction = .clear
        p.colorAttachments[1].storeAction = (multi && resolve) ? .multisampleResolve : .store
        p.colorAttachments[1].clearColor = MTLClearColor(red: 0.5, green: 0.5, blue: 1, alpha: 90)
        p.depthAttachment.texture = depth
        p.depthAttachment.loadAction = .clear
        p.depthAttachment.storeAction = .dontCare
        p.depthAttachment.clearDepth = 1
        return p
    }

    private func previewPass(_ color: MTLTexture, _ normMS: MTLTexture, _ depth: MTLTexture, _ colorR: MTLTexture, _ normR: MTLTexture, resolve: Bool) -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor()
        let multi = msaaCount > 1
        p.colorAttachments[0].texture = multi ? color : colorR
        p.colorAttachments[0].resolveTexture = (multi && resolve) ? colorR : nil
        p.colorAttachments[0].loadAction = .load
        p.colorAttachments[0].storeAction = (multi && resolve) ? .multisampleResolve : .store
        p.colorAttachments[1].texture = multi ? normMS : normR
        p.colorAttachments[1].resolveTexture = (multi && resolve) ? normR : nil
        p.colorAttachments[1].loadAction = .load
        p.colorAttachments[1].storeAction = (multi && resolve) ? .multisampleResolve : .store
        p.depthAttachment.texture = depth
        p.depthAttachment.loadAction = .clear
        p.depthAttachment.storeAction = .dontCare
        p.depthAttachment.clearDepth = 1
        return p
    }

    private func uiPass(_ drawable: MTLTexture) -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = drawable
        p.colorAttachments[0].loadAction = .load
        p.colorAttachments[0].storeAction = .store
        return p
    }

    private func addIceIntroScene(_ ice: IceIntroController) {
        let thrust = ice.cometThrust()
        let t = ice.elapsed
        /* Dalle sombre pour poser une ombre douce sous le titre. */
        push(&opaque, trs(0, -3.35, 0, 0, 0, 0, 48, 0.22, 48), SIMD3<Float>(0.035, 0.04, 0.05), 0.95, 0, 5, -1, 0)
        let shards = ice.shards()
        var drops = 0
        for (i, s) in shards.enumerated() {
            push(&trans, trs(s.x, s.y, s.z, s.rx, s.ry, s.rz, s.sx, s.sy, s.sz), s.rgb, 0.07, thrust, 3, -1, s.emis)
            if drops < 160, thrust > 0.2, i % 17 == 0 {
                let back = 0.35 + Float(i % 5) * 0.18
                let jx = (aptHash(i &* 3 + 1) - 0.5) * 0.55
                let jz = (aptHash(i &* 5 + 2) - 0.5) * 0.40
                let drop = max(s.sx, s.sy) * (0.28 + aptHash(i &* 9) * 0.4)
                push(&trans, trs(s.x + jx, s.y + back + thrust * 0.75, s.z + jz, 0, 0, 0, drop, drop * (1.15 + thrust * 0.8), drop), s.rgb, 0.06, 0, 9, -1, s.emis)
                drops += 1
            }
        }
        if thrust > 0.15 {
            for i in 0..<28 {
                let h = aptHash(i &* 17 + 90)
                let x = (h - 0.5) * 26
                let y = (aptHash(i &* 13 + 4) - 0.5) * 16 + sin(t * 6 + h * 8) * 1.2
                let z = -1.5 - aptHash(i &* 11) * 6
                let len = 0.8 + thrust * 3.4
                push(&trans, trs(x, y, z, 0, 0, 0.15, 0.03 + h * 0.02, len, 0.03), SIMD3<Float>(0.90, 0.96, 1.0), 0.4, 0, 1, -1, 0.2)
            }
            for i in 0..<12 {
                let h = aptHash(i &* 19 + 40)
                let x = (h - 0.5) * 10
                let y = 2.4 + Float(i) * 0.32 * max(thrust, 0.35)
                let z = (aptHash(i &* 23) - 0.5) * 3
                let s = 0.55 + h * 0.85
                push(&trans, trs(x, y, z, 0, 0, 0, s * 1.35, s * 1.7, 0.2), SIMD3<Float>(1, 1, 1), 0.9, 0, 11, -1, 0.55)
            }
        }
        if thrust > 0.22 {
            for i in 0..<48 {
                let h = aptHash(i &* 31 + 11)
                let x = (h - 0.5) * 24
                let y = (aptHash(i &* 7 + 3) - 0.5) * 14
                let z = -2.2 - aptHash(i &* 13) * 5
                let s: Float = 0.05 + h * 0.08
                push(&trans, trs(x, y + sin(t * 5 + h * 9) * 0.35, z, 0, 0, 0, s, s, s), SIMD3<Float>(0.82, 0.92, 1.0), 0.2, 0, 1, -1, 0.55 + thrust * 0.4)
            }
        }
        if thrust > 0.45 {
            for i in 0..<8 {
                let h = aptHash(i &* 29 + 7)
                let x = (h - 0.5) * 3.2
                let y = -1.8 - Float(i) * 0.26
                let z = 0.3 + h * 0.8
                let s = 0.32 + h * 0.5
                push(&bits, trs(x, y, z, 0, 0, 0, s, s * 1.55, 0.2), SIMD3<Float>(1.0, 0.42, 0.05), 0.4, 0, 12, -1, 0.8)
            }
        }
    }

    /// Logo menu en 3D : mêmes glyphes que bf_title_art, extrudés, éclairage PBR,
    /// animation de flottement, et rotation CONTINUE uniquement autour de l'axe X
    /// horizontal (gauche-droite). Aucune rotation d'axe Y sur le titre.
    private func buildTitleLogo3D(time: Float) {
        logo.removeAll(keepingCapacity: true)
        var aw: Float = 0
        var ah: Float = 0
        bf_title_art_size(&aw, &ah)
        if aw <= 0 || ah <= 0 { return }
        let cap = Int(BF_TITLE_ART_MAX)
        var buf = [BfArtRect](repeating: BfArtRect(), count: cap)
        let n = Int(buf.withUnsafeMutableBufferPointer { bf_title_art(time, $0.baseAddress, Int32(cap)) })
        /* Largeur monde 19,5 : le titre remplit ~87 % du cadre. La broche rotative est nettement
           agrandie (point 5) parce que le cadre du titre a gagné la hauteur du slogan compacté. */
        let sx = 19.5 / max(aw, 1)
        let sy = sx
        /* Axe X seulement. */
        /* Inclinaison de repos ~35° pour voir l'épaisseur, puis rotation continue sur X. */
        let rotateX = 0.62 + time * 0.45
        let c = cos(rotateX)
        let s = sin(rotateX)
        let floatY = sin(time * 0.9) * 0.12
        let shine = 0.30 + 0.40 * (0.5 + 0.5 * sin(time * 2.2))
        for i in 0..<n {
            let q = buf[i]
            var x = (q.x + q.w * 0.5 - aw * 0.5) * sx
            var y = (ah * 0.5 - (q.y + q.h * 0.5)) * sy + floatY
            /* Ordre de peinture de l'art 2D -> profondeur : chaque calque passe devant le précédent
               (le cœur jaune de l'explosion devant son contour de boucane, les lettres de BLOC devant
               leur contour vert pomme). Sans ça, les grands rectangles plus épais cachaient le jaune. */
            var z: Float = (Float(i) / Float(max(n, 1)) - 0.5) * 0.9
            let yr = y * c - z * s
            let zr = y * s + z * c
            y = yr
            z = zr
            let bw = max(q.w * sx, 0.045)
            let bh = max(q.h * sy, 0.045)
            /* Épaisseur bien visible : glace extrudée. */
            let bd: Float = 0.62
            /* Albedo saturé : les couleurs du « 3D » et de l'explosion (jaune / rouge / palette)
               ne sont plus délavées vers le blanc. La fumée et « BLOC » restent clairs. */
            var rgb = SIMD3<Float>(max(q.r, 0), max(q.g, 0), max(q.b, 0))
            /* « BLOC » : les lettres blanches (opaques, x < 140 dans l'art) deviennent des briques
               pétantes, une couleur par lettre (point 1). La boucane (translucide), le joint et
               le jaune de l'explosion ne changent pas (points 2 et 3). */
            let cxArt = q.x + q.w * 0.5
            var brickLetter = false
            if q.a >= 0.95, cxArt < 140, rgb.x > 0.97, rgb.y > 0.97, rgb.z > 0.97 {
                let li = max(0, min(3, Int((cxArt - 8) / 33.6)))
                let pop: [SIMD3<Float>] = [
                    SIMD3(1.00, 0.16, 0.10),  // B rouge brique
                    SIMD3(1.00, 0.52, 0.04),  // L orange
                    SIMD3(0.12, 0.46, 1.00),  // O bleu
                    SIMD3(0.92, 0.18, 0.86)   // C magenta
                ]
                rgb = pop[li]
                brickLetter = true
            } else if abs(rgb.x - 0.96) < 0.006, abs(rgb.y - 0.96) < 0.006, abs(rgb.z - 0.98) < 0.006, q.a > 0.6, q.a < 0.8 {
                /* Contour de boucane de l'explosion : réchauffé, pour que le jaune explosion domine (point 3). */
                rgb = SIMD3(1.0, 0.86, 0.36)
            }
            let chroma = max(rgb.x, max(rgb.y, rgb.z)) - min(rgb.x, min(rgb.y, rgb.z))
            if chroma >= 0.18 {
                let luma = rgb.x * 0.30 + rgb.y * 0.59 + rgb.z * 0.11
                rgb = simd_clamp(SIMD3(repeating: luma) + (rgb - SIMD3(repeating: luma)) * 1.28, SIMD3(repeating: 0), SIMD3(repeating: 1))
            }
            /* Glace seulement sur les glyphes gris/blancs (BLOC, fumée). Les blocs colorés restent opaques. */
            /* Glace seulement sur les clairs (boucane, joint) ; les contours noirs et les extrusions
               sombres du « 3D » restent opaques (avant : rendus en glace blanche, ils voilaient le 3D et le jaune). */
            let lumaQ = rgb.x * 0.30 + rgb.y * 0.59 + rgb.z * 0.11
            let kind: Float = (chroma < 0.18 && lumaQ > 0.55) ? 2 : 0
            let colorShine = chroma >= 0.18 ? shine * 0.72 : shine
            if brickLetter {
                /* Style 3D en briques (point 4) : la suite de pixels est coupée en briques ~2:1,
                   joints creux et teinte alternée, tournant avec la broche. */
                let seg = max(bh * 2.0, 0.06)
                let nb = max(1, Int((bw / seg).rounded()))
                let lw = bw / Float(nb)
                let rowOdd = (Int((q.y / 5.6).rounded()) & 1) == 1
                for k in 0..<nb {
                    let lx = x - bw * 0.5 + lw * (Float(k) + 0.5)
                    let alt = ((k & 1) == 1) != rowOdd
                    let tint = rgb * (alt ? 0.82 : 1.0)
                    push(&logo, trs(lx, y, z, rotateX, 0, 0, lw * 0.90, bh * 0.86, bd), tint, 0.18, 0.02, 0, -1, shine * 0.55)
                    let dzb = bd * 0.52
                    push(&logo, trs(lx, y - dzb * s, z + dzb * c, rotateX, 0, 0, lw * 0.70, bh * 0.62, bd * 0.16),
                         min(tint * 1.18, SIMD3(1, 1, 1)), 0.10, 0.02, 0, -1, shine * 0.75)
                }
                continue
            }
            push(&logo, trs(x, y, z, rotateX, 0, 0, bw, bh, bd), rgb, 0.07, 0.04, kind, -1, colorShine * max(q.a, 0.2))
            /* Biseau avant : moins de blanchiment sur les couleurs saturées. */
            let dz = bd * 0.52
            let bevel = chroma >= 0.18
                ? min(rgb * 1.08, SIMD3(1, 1, 1))
                : min(rgb * 1.16 + SIMD3(0.04, 0.04, 0.04), SIMD3(1, 1, 1))
            push(&logo, trs(x, y - dz * s, z + dz * c, rotateX, 0, 0, bw * 0.78, bh * 0.78, bd * 0.18),
                 bevel, 0.05, 0.03, kind, -1, colorShine * 1.25)
            /* Arrête supérieure lumineuse. */
            let hy = bh * 0.46
            let ridge = chroma >= 0.18
                ? min(rgb * 1.12, SIMD3(1, 1, 1))
                : min(rgb * 1.22 + SIMD3(0.05, 0.05, 0.05), SIMD3(1, 1, 1))
            push(&logo, trs(x, y + hy * c, z + hy * s, rotateX, 0, 0, bw * 0.90, bh * 0.11, bd * 0.70),
                 ridge, 0.05, 0.06, kind, -1, colorShine * 1.45)
        }
    }

    private func storeLogoUniforms(aspect: Float, time: Float) -> Int {
        var uni = pendingUni
        let eye: [Float] = [0, 0.28, 10.2]
        let target: [Float] = [0, 0, 0]
        let up: [Float] = [0, 1, 0]
        /* FOV plus ouvert et caméra plus près : le volume de la glace se lit vraiment. */
        uni.viewProj = mat4(mulMat(perspective(40, aspect, 0.08, 80), look(eye, target, up)))
        uni.camera = SIMD4(eye[0], eye[1], eye[2], 1)
        uni.lightDir = SIMD4(simd_normalize(SIMD3<Float>(0.45, 0.78, 0.48)), 0)
        uni.lightColor = SIMD4(2.10, 2.00, 1.85, 0)
        uni.fillDir = SIMD4(simd_normalize(SIMD3<Float>(-0.5, 0.25, 0.55)), 0)
        uni.fillColor = SIMD4(0.16, 0.18, 0.22, 0)
        uni.rimColor = SIMD4(0.45, 0.55, 0.75, 0)
        uni.params = SIMD4(time, 0, 0, 0)
        let off = (frame % frames) * uniStride * 2 + 1 * uniStride
        withUnsafeBytes(of: &uni) { raw in
            memcpy(uniforms.contents().advanced(by: off), raw.baseAddress!, MemoryLayout<GPUUniforms>.stride)
        }
        return off
    }

    /// Figurines cocasses (locataires) : tête, torse, membres. Ils s'enfuient
    /// ou tombent comiquement à l'effondrement, sans gore.
    private func addTenant(px: Float, py: Float, pz: Float, yaw: Float, scale: Float, seed: Int, cycleT: Float, collStart: Float, fade: Float, fleeing: Bool) {
        let skin = SIMD3<Float>(0.92, 0.72, 0.58) * fade
        let shirts: [SIMD3<Float>] = [
            SIMD3(0.75, 0.18, 0.16),
            SIMD3(0.18, 0.38, 0.72),
            SIMD3(0.82, 0.62, 0.12),
            SIMD3(0.88, 0.45, 0.12),
            SIMD3(0.55, 0.22, 0.55)
        ]
        let pants: [SIMD3<Float>] = [
            SIMD3(0.20, 0.22, 0.35),
            SIMD3(0.28, 0.22, 0.18),
            SIMD3(0.15, 0.15, 0.16)
        ]
        let shirt = shirts[abs(seed) % shirts.count] * fade
        let pant = pants[abs(seed / 3) % pants.count] * fade
        let u = fleeing ? min(1, max(0, (cycleT - collStart) * 2.4)) : 0
        let e = u * u * (3 - 2 * u)
        let side: Float = (aptHash(seed &+ 1) < 0.5) ? -1 : 1
        let jumpX = side * e * 1.8 * scale
        let jumpY = (sin(e * Float.pi) * 2.1 - e * 2.8) * scale
        let jumpZ = e * 1.4 * scale
        let flap = sin((cycleT + Float(seed)) * 10) * e * 0.9
        let cx = px + jumpX
        let cy = py + jumpY
        let cz = pz + 0.22 * scale + jumpZ
        let s = 0.22 * scale
        /* yaw du corps = orientation de l'immeuble, pas une rotation du titre. */
        push(&opaque, trs(cx, cy + 0.72 * s, cz, 0, yaw, flap * 0.15, s * 0.55, s * 0.55, s * 0.55), skin, 0.7, 0, 0, -1, 0)
        push(&opaque, trs(cx, cy + 0.18 * s, cz, 0, yaw, 0, s * 0.70, s * 0.85, s * 0.40), shirt, 0.8, 0, 0, -1, 0)
        push(&opaque, trs(cx - 0.48 * s, cy + 0.22 * s, cz, 0.2, yaw, 1.1 * flap, s * 0.22, s * 0.70, s * 0.22), skin, 0.7, 0, 0, -1, 0)
        push(&opaque, trs(cx + 0.48 * s, cy + 0.22 * s, cz, -0.2, yaw, -1.1 * flap, s * 0.22, s * 0.70, s * 0.22), skin, 0.7, 0, 0, -1, 0)
        push(&opaque, trs(cx - 0.22 * s, cy - 0.70 * s, cz, 0.4 * e, yaw, 0, s * 0.22, s * 0.80, s * 0.22), pant, 0.85, 0, 0, -1, 0)
        push(&opaque, trs(cx + 0.22 * s, cy - 0.70 * s, cz, -0.3 * e, yaw, 0, s * 0.22, s * 0.80, s * 0.22), pant, 0.85, 0, 0, -1, 0)
    }

    /// Immeubles plus proches, à gauche et à droite du puits, pendant la partie.
    /// Couleurs assombries pour garder le plateau lisible.
    private func addSideApartments(_ time: Float, _ pal: CyclePalette) {
        _ = pal
        if !MetalRenderer.xflags.contains("apt") { placeFallingApartments(time: time, count: 6, near: true, dim: 0.50) }
    }

}

/// Le sémaphore traverse le fil GPU. Il ne protège que le triple tampon.
final class GPUGate: @unchecked Sendable {
    private let sem = DispatchSemaphore(value: 3)
    func wait() { sem.wait() }
    func signal() { sem.signal() }
}
