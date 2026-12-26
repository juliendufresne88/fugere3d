/* Rendu Direct3D 11 : puits 3D, pièces, fantôme, aperçu, HUD, effets. */
#include "platform.h"
#include "hud.h"
#include "creatif_win.h"
#include "intro_win.h"

#define COBJMACROS
#define CINTERFACE
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <dxgi.h>

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define SAFE_RELEASE(p) do { if (p) { IUnknown_Release((IUnknown *)(p)); (p) = NULL; } } while (0)

#define MAX_FLIES 96
#define MAX_PARTS 384
#define HUD_VERT_CAP 180000

typedef struct FrameCB {
    float viewProj[16];
    float lightDir[4];
    float fillDir[4];
    float cameraPos[4];
    float ambient[4];
    float lightColor[4];
} FrameCB;

typedef struct ObjectCB {
    float world[16];
    float color[4];
    float params[4];
} ObjectCB;

typedef struct UiCB {
    float screen[4];
} UiCB;

struct BfWinRenderer {
    HWND hwnd;
    int width, height;
    int fullscreen;
    ID3D11Device *dev;
    ID3D11DeviceContext *ctx;
    IDXGISwapChain *swap;
    ID3D11RenderTargetView *rtv;
    ID3D11Texture2D *depth;
    ID3D11DepthStencilView *dsv;
    ID3D11VertexShader *vs3d, *vsui;
    ID3D11PixelShader *ps3d, *psui;
    ID3D11InputLayout *lay3d, *layui;
    ID3D11Buffer *vb_cube, *cb_frame, *cb_obj, *cb_ui, *vb_ui;
    ID3D11RasterizerState *rs_solid, *rs_ui;
    ID3D11DepthStencilState *dss_on, *dss_off, *dss_read;
    ID3D11BlendState *blend_off, *blend_on;
    ID3D11Texture2D *font_tex;
    ID3D11ShaderResourceView *font_srv;
    ID3D11SamplerState *font_samp;
    int cube_count;
    BfFly flies[MAX_FLIES];
    int fly_n;
    BfParticle parts[MAX_PARTS];
    BfHudVert *hud;
    int last_phase;
};

static const char kShader3D[] =
    "cbuffer FrameCB : register(b0) {\n"
    "  column_major float4x4 viewProj;\n"
    "  float4 lightDir; float4 fillDir; float4 cameraPos;\n"
    "  float4 ambient; float4 lightColor;\n"
    "};\n"
    "cbuffer ObjectCB : register(b1) {\n"
    "  column_major float4x4 world;\n"
    "  float4 color; float4 params;\n"
    "};\n"
    "struct VSIn { float3 pos : POSITION; float3 nrm : NORMAL; };\n"
    "struct VSOut { float4 pos : SV_POSITION; float3 nrm : NORMAL; };\n"
    "VSOut vs_main(VSIn i) {\n"
    "  VSOut o; float4 wp = mul(world, float4(i.pos, 1));\n"
    "  o.pos = mul(viewProj, wp);\n"
    "  o.nrm = mul((float3x3)world, i.nrm);\n"
    "  return o;\n"
    "}\n"
    "float4 ps_main(VSOut i) : SV_TARGET {\n"
    "  float3 n = normalize(i.nrm);\n"
    "  float ndl = saturate(dot(n, normalize(-lightDir.xyz)));\n"
    "  float ndf = saturate(dot(n, normalize(-fillDir.xyz)));\n"
    "  float3 lit = color.rgb * (ambient.rgb + lightColor.rgb * ndl + float3(0.16,0.15,0.13) * ndf);\n"
    "  if (params.x > 0.5) lit = color.rgb;\n"
    "  float a = color.a; if (params.y > 0.5) a *= 0.42;\n"
    "  lit += ambient.w * 0.35;\n"
    "  return float4(lit, a);\n"
    "}\n";

static const char kShaderUI[] =
    "cbuffer UiCB : register(b0) { float4 screen; };\n"
    "struct VSIn { float2 pos : POSITION; float2 uv : TEXCOORD0; float4 col : COLOR; };\n"
    "struct VSOut { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float4 col : COLOR; };\n"
    "VSOut vs_main(VSIn i) {\n"
    "  VSOut o;\n"
    "  o.pos.x = i.pos.x / screen.x * 2.0 - 1.0;\n"
    "  o.pos.y = 1.0 - i.pos.y / screen.y * 2.0;\n"
    "  o.pos.z = 0.0; o.pos.w = 1.0;\n"
    "  o.uv = i.uv; o.col = i.col; return o;\n"
    "}\n"
    "Texture2D fontTex : register(t0);\n"
    "SamplerState fontSamp : register(s0);\n"
    "float4 ps_main(VSOut i) : SV_TARGET {\n"
    "  float4 c = i.col;\n"
    "  if (i.uv.x >= 0.0) c.a *= fontTex.Sample(fontSamp, i.uv).a;\n"
    "  return c;\n"
    "}\n";

static int compile_shader(const char *src, const char *entry, const char *target, ID3DBlob **blob) {
    ID3DBlob *err = NULL;
    HRESULT hr = D3DCompile(src, strlen(src), NULL, NULL, NULL, entry, target,
                            D3DCOMPILE_OPTIMIZATION_LEVEL1, 0, blob, &err);
    if (FAILED(hr)) {
        if (err) {
            OutputDebugStringA((const char *)ID3D10Blob_GetBufferPointer(err));
            ID3D10Blob_Release(err);
        }
        return 0;
    }
    if (err) ID3D10Blob_Release(err);
    return 1;
}

static int create_targets(BfWinRenderer *r) {
    ID3D11Texture2D *back = NULL;
    D3D11_TEXTURE2D_DESC dd;
    HRESULT hr;
    SAFE_RELEASE(r->rtv);
    SAFE_RELEASE(r->dsv);
    SAFE_RELEASE(r->depth);
    hr = IDXGISwapChain_GetBuffer(r->swap, 0, &IID_ID3D11Texture2D, (void **)&back);
    if (FAILED(hr) || !back) return 0;
    hr = ID3D11Device_CreateRenderTargetView(r->dev, (ID3D11Resource *)back, NULL, &r->rtv);
    ID3D11Texture2D_Release(back);
    if (FAILED(hr)) return 0;
    memset(&dd, 0, sizeof(dd));
    dd.Width = (UINT)r->width;
    dd.Height = (UINT)r->height;
    dd.MipLevels = 1;
    dd.ArraySize = 1;
    dd.Format = DXGI_FORMAT_D24_UNORM_S8_UINT;
    dd.SampleDesc.Count = 1;
    dd.Usage = D3D11_USAGE_DEFAULT;
    dd.BindFlags = D3D11_BIND_DEPTH_STENCIL;
    hr = ID3D11Device_CreateTexture2D(r->dev, &dd, NULL, &r->depth);
    if (FAILED(hr)) return 0;
    hr = ID3D11Device_CreateDepthStencilView(r->dev, (ID3D11Resource *)r->depth, NULL, &r->dsv);
    return SUCCEEDED(hr);
}

static ID3D11Buffer *make_cb(ID3D11Device *dev, UINT bytes) {
    D3D11_BUFFER_DESC bd;
    ID3D11Buffer *b = NULL;
    memset(&bd, 0, sizeof(bd));
    bd.ByteWidth = (bytes + 15u) & ~15u;
    bd.Usage = D3D11_USAGE_DYNAMIC;
    bd.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
    bd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
    if (FAILED(ID3D11Device_CreateBuffer(dev, &bd, NULL, &b))) return NULL;
    return b;
}

static void upload_cb(ID3D11DeviceContext *ctx, ID3D11Buffer *buf, const void *data, UINT bytes) {
    D3D11_MAPPED_SUBRESOURCE map;
    if (FAILED(ID3D11DeviceContext_Map(ctx, (ID3D11Resource *)buf, 0, D3D11_MAP_WRITE_DISCARD, 0, &map)))
        return;
    memcpy(map.pData, data, bytes);
    ID3D11DeviceContext_Unmap(ctx, (ID3D11Resource *)buf, 0);
}

int bf_win_renderer_create(HWND hwnd, BfWinRenderer **out) {
    BfWinRenderer *r;
    DXGI_SWAP_CHAIN_DESC sd;
    D3D_FEATURE_LEVEL fl_in[2] = {D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_0};
    D3D_FEATURE_LEVEL fl_out;
    RECT rc;
    HRESULT hr;
    ID3DBlob *vsb = NULL, *psb = NULL, *vsu = NULL, *psu = NULL;
    D3D11_INPUT_ELEMENT_DESC lay3d[2];
    D3D11_INPUT_ELEMENT_DESC layui[3];
    BfVert *mesh = NULL;
    int need;
    D3D11_BUFFER_DESC bd;
    D3D11_SUBRESOURCE_DATA init;
    D3D11_RASTERIZER_DESC rd;
    D3D11_DEPTH_STENCIL_DESC ds;
    D3D11_BLEND_DESC bl;
    UINT flags = 0;

    if (!hwnd || !out) return 0;
    *out = NULL;
    r = (BfWinRenderer *)calloc(1, sizeof(*r));
    if (!r) return 0;
    r->hwnd = hwnd;
    GetClientRect(hwnd, &rc);
    r->width = rc.right - rc.left;
    r->height = rc.bottom - rc.top;
    if (r->width < 2) r->width = 2;
    if (r->height < 2) r->height = 2;

    memset(&sd, 0, sizeof(sd));
    sd.BufferCount = 1;
    sd.BufferDesc.Width = (UINT)r->width;
    sd.BufferDesc.Height = (UINT)r->height;
    sd.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    sd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    sd.OutputWindow = hwnd;
    sd.SampleDesc.Count = 1;
    sd.Windowed = TRUE;
    sd.SwapEffect = DXGI_SWAP_EFFECT_DISCARD;
#ifdef _DEBUG
    flags |= D3D11_CREATE_DEVICE_DEBUG;
#endif
    hr = D3D11CreateDeviceAndSwapChain(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, flags,
                                       fl_in, 2, D3D11_SDK_VERSION, &sd,
                                       &r->swap, &r->dev, &fl_out, &r->ctx);
    if (FAILED(hr)) {
        hr = D3D11CreateDeviceAndSwapChain(NULL, D3D_DRIVER_TYPE_WARP, NULL, 0,
                                           fl_in, 2, D3D11_SDK_VERSION, &sd,
                                           &r->swap, &r->dev, &fl_out, &r->ctx);
    }
    if (FAILED(hr) || !create_targets(r)) {
        bf_win_renderer_destroy(r);
        return 0;
    }

    if (!compile_shader(kShader3D, "vs_main", "vs_4_0", &vsb) ||
        !compile_shader(kShader3D, "ps_main", "ps_4_0", &psb) ||
        !compile_shader(kShaderUI, "vs_main", "vs_4_0", &vsu) ||
        !compile_shader(kShaderUI, "ps_main", "ps_4_0", &psu)) {
        if (vsb) ID3D10Blob_Release(vsb);
        if (psb) ID3D10Blob_Release(psb);
        if (vsu) ID3D10Blob_Release(vsu);
        if (psu) ID3D10Blob_Release(psu);
        bf_win_renderer_destroy(r);
        return 0;
    }
    ID3D11Device_CreateVertexShader(r->dev, ID3D10Blob_GetBufferPointer(vsb),
                                    ID3D10Blob_GetBufferSize(vsb), NULL, &r->vs3d);
    ID3D11Device_CreatePixelShader(r->dev, ID3D10Blob_GetBufferPointer(psb),
                                   ID3D10Blob_GetBufferSize(psb), NULL, &r->ps3d);
    ID3D11Device_CreateVertexShader(r->dev, ID3D10Blob_GetBufferPointer(vsu),
                                    ID3D10Blob_GetBufferSize(vsu), NULL, &r->vsui);
    ID3D11Device_CreatePixelShader(r->dev, ID3D10Blob_GetBufferPointer(psu),
                                   ID3D10Blob_GetBufferSize(psu), NULL, &r->psui);

    memset(lay3d, 0, sizeof(lay3d));
    lay3d[0].SemanticName = "POSITION";
    lay3d[0].Format = DXGI_FORMAT_R32G32B32_FLOAT;
    lay3d[0].InputSlotClass = D3D11_INPUT_PER_VERTEX_DATA;
    lay3d[1].SemanticName = "NORMAL";
    lay3d[1].Format = DXGI_FORMAT_R32G32B32_FLOAT;
    lay3d[1].AlignedByteOffset = 12;
    lay3d[1].InputSlotClass = D3D11_INPUT_PER_VERTEX_DATA;
    ID3D11Device_CreateInputLayout(r->dev, lay3d, 2, ID3D10Blob_GetBufferPointer(vsb),
                                   ID3D10Blob_GetBufferSize(vsb), &r->lay3d);

    memset(layui, 0, sizeof(layui));
    layui[0].SemanticName = "POSITION";
    layui[0].Format = DXGI_FORMAT_R32G32_FLOAT;
    layui[0].InputSlotClass = D3D11_INPUT_PER_VERTEX_DATA;
    layui[1].SemanticName = "TEXCOORD";
    layui[1].Format = DXGI_FORMAT_R32G32_FLOAT;
    layui[1].AlignedByteOffset = 8;
    layui[1].InputSlotClass = D3D11_INPUT_PER_VERTEX_DATA;
    layui[2].SemanticName = "COLOR";
    layui[2].Format = DXGI_FORMAT_R32G32B32A32_FLOAT;
    layui[2].AlignedByteOffset = 16;
    layui[2].InputSlotClass = D3D11_INPUT_PER_VERTEX_DATA;
    ID3D11Device_CreateInputLayout(r->dev, layui, 3, ID3D10Blob_GetBufferPointer(vsu),
                                   ID3D10Blob_GetBufferSize(vsu), &r->layui);
    ID3D10Blob_Release(vsb);
    ID3D10Blob_Release(psb);
    ID3D10Blob_Release(vsu);
    ID3D10Blob_Release(psu);

    need = bf_mesh_rounded_cube(NULL, 0);
    if (need < 3) need = 3;
    mesh = (BfVert *)malloc((size_t)need * sizeof(BfVert));
    if (!mesh) {
        bf_win_renderer_destroy(r);
        return 0;
    }
    r->cube_count = bf_mesh_rounded_cube(mesh, need);
    memset(&bd, 0, sizeof(bd));
    bd.ByteWidth = (UINT)(r->cube_count * (int)sizeof(BfVert));
    bd.Usage = D3D11_USAGE_IMMUTABLE;
    bd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
    memset(&init, 0, sizeof(init));
    init.pSysMem = mesh;
    hr = ID3D11Device_CreateBuffer(r->dev, &bd, &init, &r->vb_cube);
    free(mesh);
    if (FAILED(hr)) {
        bf_win_renderer_destroy(r);
        return 0;
    }

    r->cb_frame = make_cb(r->dev, (UINT)sizeof(FrameCB));
    r->cb_obj = make_cb(r->dev, (UINT)sizeof(ObjectCB));
    r->cb_ui = make_cb(r->dev, (UINT)sizeof(UiCB));
    memset(&bd, 0, sizeof(bd));
    bd.ByteWidth = (UINT)(HUD_VERT_CAP * (int)sizeof(BfHudVert));
    bd.Usage = D3D11_USAGE_DYNAMIC;
    bd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
    bd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
    ID3D11Device_CreateBuffer(r->dev, &bd, NULL, &r->vb_ui);
    r->hud = (BfHudVert *)malloc(sizeof(BfHudVert) * HUD_VERT_CAP);

    memset(&rd, 0, sizeof(rd));
    rd.FillMode = D3D11_FILL_SOLID;
    rd.CullMode = D3D11_CULL_BACK;
    rd.FrontCounterClockwise = TRUE;
    rd.DepthClipEnable = TRUE;
    ID3D11Device_CreateRasterizerState(r->dev, &rd, &r->rs_solid);
    rd.CullMode = D3D11_CULL_NONE;
    rd.FrontCounterClockwise = FALSE;
    ID3D11Device_CreateRasterizerState(r->dev, &rd, &r->rs_ui);

    memset(&ds, 0, sizeof(ds));
    ds.DepthEnable = TRUE;
    ds.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
    ds.DepthFunc = D3D11_COMPARISON_LESS;
    ID3D11Device_CreateDepthStencilState(r->dev, &ds, &r->dss_on);
    ds.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ZERO;
    ID3D11Device_CreateDepthStencilState(r->dev, &ds, &r->dss_read);
    ds.DepthEnable = FALSE;
    ds.DepthFunc = D3D11_COMPARISON_ALWAYS;
    ID3D11Device_CreateDepthStencilState(r->dev, &ds, &r->dss_off);

    memset(&bl, 0, sizeof(bl));
    bl.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
    ID3D11Device_CreateBlendState(r->dev, &bl, &r->blend_off);
    bl.RenderTarget[0].BlendEnable = TRUE;
    bl.RenderTarget[0].SrcBlend = D3D11_BLEND_SRC_ALPHA;
    bl.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
    bl.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
    bl.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
    bl.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
    bl.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
    ID3D11Device_CreateBlendState(r->dev, &bl, &r->blend_on);

    if (!r->vs3d || !r->ps3d || !r->vsui || !r->psui || !r->lay3d || !r->layui ||
        !r->cb_frame || !r->cb_obj || !r->cb_ui || !r->vb_ui || !r->hud) {
        bf_win_renderer_destroy(r);
        return 0;
    }
    *out = r;
    return 1;
}

void bf_win_renderer_destroy(BfWinRenderer *r) {
    if (!r) return;
    if (r->ctx) {
        ID3D11DeviceContext_ClearState(r->ctx);
        ID3D11DeviceContext_Flush(r->ctx);
    }
    if (r->swap && r->fullscreen)
        IDXGISwapChain_SetFullscreenState(r->swap, FALSE, NULL);
    SAFE_RELEASE(r->font_samp);
    SAFE_RELEASE(r->font_srv);
    SAFE_RELEASE(r->font_tex);
    SAFE_RELEASE(r->blend_on);
    SAFE_RELEASE(r->blend_off);
    SAFE_RELEASE(r->dss_off);
    SAFE_RELEASE(r->dss_read);
    SAFE_RELEASE(r->dss_on);
    SAFE_RELEASE(r->rs_ui);
    SAFE_RELEASE(r->rs_solid);
    SAFE_RELEASE(r->vb_ui);
    SAFE_RELEASE(r->vb_cube);
    SAFE_RELEASE(r->cb_ui);
    SAFE_RELEASE(r->cb_obj);
    SAFE_RELEASE(r->cb_frame);
    SAFE_RELEASE(r->layui);
    SAFE_RELEASE(r->lay3d);
    SAFE_RELEASE(r->psui);
    SAFE_RELEASE(r->vsui);
    SAFE_RELEASE(r->ps3d);
    SAFE_RELEASE(r->vs3d);
    SAFE_RELEASE(r->dsv);
    SAFE_RELEASE(r->depth);
    SAFE_RELEASE(r->rtv);
    SAFE_RELEASE(r->swap);
    SAFE_RELEASE(r->ctx);
    SAFE_RELEASE(r->dev);
    free(r->hud);
    free(r);
}

int bf_win_renderer_resize(BfWinRenderer *r, int width, int height) {
    HRESULT hr;
    if (!r || !r->swap) return 0;
    if (width < 2) width = 2;
    if (height < 2) height = 2;
    if (width == r->width && height == r->height && r->rtv) return 1;
    ID3D11DeviceContext_OMSetRenderTargets(r->ctx, 0, NULL, NULL);
    SAFE_RELEASE(r->rtv);
    SAFE_RELEASE(r->dsv);
    SAFE_RELEASE(r->depth);
    hr = IDXGISwapChain_ResizeBuffers(r->swap, 0, (UINT)width, (UINT)height, DXGI_FORMAT_UNKNOWN, 0);
    if (FAILED(hr)) return 0;
    r->width = width;
    r->height = height;
    return create_targets(r);
}

int bf_win_renderer_width(const BfWinRenderer *r) { return r ? r->width : 0; }
int bf_win_renderer_height(const BfWinRenderer *r) { return r ? r->height : 0; }

int bf_win_renderer_set_fullscreen(BfWinRenderer *r, int on) {
    BOOL cur = FALSE;
    if (!r || !r->swap) return 0;
    IDXGISwapChain_GetFullscreenState(r->swap, &cur, NULL);
    if ((on ? TRUE : FALSE) == cur && r->fullscreen == (on ? 1 : 0)) {
        r->fullscreen = on ? 1 : 0;
        return 1;
    }
    if (SUCCEEDED(IDXGISwapChain_SetFullscreenState(r->swap, on ? TRUE : FALSE, NULL))) {
        r->fullscreen = on ? 1 : 0;
        return 1;
    }
    /* Repli fenêtré sans bordure si le plein écran exclusif DXGI échoue. */
    if (r->hwnd) {
        if (on) {
            MONITORINFO mi;
            HMONITOR mon = MonitorFromWindow(r->hwnd, MONITOR_DEFAULTTONEAREST);
            memset(&mi, 0, sizeof(mi));
            mi.cbSize = sizeof(mi);
            SetWindowLongW(r->hwnd, GWL_STYLE, WS_POPUP | WS_VISIBLE);
            if (GetMonitorInfoW(mon, &mi)) {
                SetWindowPos(r->hwnd, HWND_TOP, mi.rcMonitor.left, mi.rcMonitor.top,
                             mi.rcMonitor.right - mi.rcMonitor.left,
                             mi.rcMonitor.bottom - mi.rcMonitor.top,
                             SWP_FRAMECHANGED | SWP_SHOWWINDOW);
            }
        } else {
            RECT rc = {0, 0, 1280, 800};
            SetWindowLongW(r->hwnd, GWL_STYLE, WS_OVERLAPPEDWINDOW | WS_VISIBLE);
            AdjustWindowRect(&rc, WS_OVERLAPPEDWINDOW, FALSE);
            SetWindowPos(r->hwnd, NULL, 80, 60, rc.right - rc.left, rc.bottom - rc.top,
                         SWP_FRAMECHANGED | SWP_NOZORDER | SWP_SHOWWINDOW);
        }
        r->fullscreen = on ? 1 : 0;
        return 1;
    }
    return 0;
}

static void draw_cube(BfWinRenderer *r, const float world[16],
                      float cr, float cg, float cb, float a, int unlit, int ghost) {
    ObjectCB ob;
    UINT stride = (UINT)sizeof(BfVert), offset = 0;
    memset(&ob, 0, sizeof(ob));
    memcpy(ob.world, world, sizeof(ob.world));
    ob.color[0] = cr;
    ob.color[1] = cg;
    ob.color[2] = cb;
    ob.color[3] = a;
    ob.params[0] = unlit ? 1.0f : 0.0f;
    ob.params[1] = ghost ? 1.0f : 0.0f;
    upload_cb(r->ctx, r->cb_obj, &ob, (UINT)sizeof(ob));
    ID3D11DeviceContext_IASetVertexBuffers(r->ctx, 0, 1, &r->vb_cube, &stride, &offset);
    ID3D11DeviceContext_Draw(r->ctx, (UINT)r->cube_count, 0);
}

static void spawn_clear(BfWinRenderer *r, BfGame *g) {
    int n = bf_event_cell_count(g);
    int i;
    for (i = 0; i < n; i++) {
        int col = 0, row = 0, piece = 1;
        float rgb[3];
        bf_event_cell(g, i, &col, &row, &piece);
        if (r->fly_n < MAX_FLIES) {
            bf_fly_init(&r->flies[r->fly_n], col, row, piece, col * 17 + row * 9 + i);
            r->fly_n++;
        }
        bf_palette(0, piece > 0 ? piece : 1, rgb);
        {
            float x, y, z;
            int added;
            bf_cell_origin(col, row, &x, &y, &z);
            added = bf_particle_burst(r->parts, MAX_PARTS, x, y, z, rgb[0], rgb[1], rgb[2],
                                      col + row * 10, 12);
            (void)added;
        }
    }
}

void bf_win_renderer_event(BfWinRenderer *r, BfGame *g) {
    if (!r || !g) return;
    if (bf_event_type(g) == BF_EVT_CLEAR) spawn_clear(r, g);
}

static void step_fx(BfWinRenderer *r, BfGame *g, float dt) {
    int i, w = 0;
    (void)g;
    for (i = 0; i < r->fly_n; i++) {
        if (!bf_fly_step(&r->flies[i], dt)) r->flies[w++] = r->flies[i];
    }
    r->fly_n = w;
    bf_particle_integrate(r->parts, MAX_PARTS, dt);
}

static void fill_camera(BfWinRenderer *r, BfGame *g, const BfView *view, FrameCB *fc) {
    float eye[3], target[3], up[3], fov = 42.0f;
    float viewM[16], proj[16], vp[16];
    BfRect field, next;
    int playing = view->phase == BF_PHASE_PLAY || view->phase == BF_PHASE_PAUSE || view->phase == BF_PHASE_OVER;
    bf_hud_holes(view, (float)r->width, (float)r->height, &field, &next);
    (void)next;
    if (playing && field.w > 8.0f) {
        bf_camera_playfield(g, (float)r->width, (float)r->height, &field,
                            eye, target, up, &fov, proj);
    } else {
        bf_camera_look(g, eye, target, up, &fov);
        bf_mat4_perspective(proj, fov, (float)r->width / (float)r->height, 0.12f, 160.0f);
    }
    bf_mat4_look_at(viewM, eye, target, up);
    bf_mat4_mul(vp, proj, viewM);
    memset(fc, 0, sizeof(*fc));
    memcpy(fc->viewProj, vp, sizeof(vp));
    fc->lightDir[0] = -0.35f;
    fc->lightDir[1] = -0.82f;
    fc->lightDir[2] = -0.45f;
    fc->fillDir[0] = 0.55f;
    fc->fillDir[1] = -0.25f;
    fc->fillDir[2] = -0.40f;
    fc->cameraPos[0] = eye[0];
    fc->cameraPos[1] = eye[1];
    fc->cameraPos[2] = eye[2];
    fc->ambient[0] = 0.28f;
    fc->ambient[1] = 0.27f;
    fc->ambient[2] = 0.26f;
    fc->ambient[3] = view->flash;
    fc->lightColor[0] = 0.92f;
    fc->lightColor[1] = 0.88f;
    fc->lightColor[2] = 0.80f;
}

static void draw_well(BfWinRenderer *r) {
    float m[16];
    float cell = BF_CELL;
    float x0 = (0.0f - 4.5f) * cell;
    float x1 = (9.0f - 4.5f) * cell;
    float yMid = 10.2f, yH = 22.5f, zMid = -0.15f, zD = 1.40f;
    float wallX = 0.55f;
    float leftInner = x0 - 0.70f;
    float rightInner = x1 + 0.70f;
    float xW = (rightInner - leftInner) + wallX;
    /* Fond et parois du puits, non éclairés. */
    bf_mat4_trs(m, 0, yMid, -0.85f, 0, 0, 0, 12.2f, yH, 0.40f);
    draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, leftInner, yMid, zMid, 0, 0, 0, wallX, yH, zD);
    draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, rightInner, yMid, zMid, 0, 0, 0, wallX, yH, zD);
    draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, 0, yMid + yH * 0.5f, zMid, 0, 0, 0, xW, 0.55f, zD);
    draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, 0, yMid - yH * 0.5f, zMid, 0, 0, 0, xW, 0.55f, zD);
    draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    /* Table sous le puits. */
    bf_mat4_trs(m, 0, -1.08f, 0.55f, 0, 0, 0, 14.4f, 0.42f, 7.6f);
    draw_cube(r, m, 0.40f, 0.08f, 0.06f, 1, 0, 0);
}

static void draw_block_at(BfWinRenderer *r, int col, int row, int piece, int level, int ghost) {
    float ox, oy, oz, m[16], rgb[3];
    bf_cell_origin(col, row, &ox, &oy, &oz);
    bf_palette(level, piece > 0 ? piece : 1, rgb);
    if (ghost) {
        bf_mat4_trs(m, ox, oy, oz, 0, 0, 0, 0.92f, 0.92f, 0.92f);
        draw_cube(r, m, 0.88f, 0.90f, 0.94f, 0.55f, 1, 1);
    } else {
        bf_mat4_trs(m, ox, oy, oz, 0, 0, 0, 1.0f, 1.0f, 1.0f);
        draw_cube(r, m, rgb[0], rgb[1], rgb[2], 1, 0, 0);
    }
}

static void draw_board(BfWinRenderer *r, BfGame *g, const BfView *view) {
    int x, y, i, n, gn;
    int xs[4], ys[4], gxs[4], gys[4];
    int playing = view->phase == BF_PHASE_PLAY || view->phase == BF_PHASE_PAUSE || view->phase == BF_PHASE_OVER;
    if (!playing) return;
    ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_off, NULL, 0xffffffff);
    ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_on, 0);
    for (y = 0; y < BF_VISIBLE; y++) {
        for (x = 0; x < BF_COLS; x++) {
            int piece = bf_board(g, x, y);
            if (piece) draw_block_at(r, x, y, piece, view->level, 0);
        }
    }
    if (view->active_on) {
        n = bf_active_cells(g, xs, ys);
        gn = bf_ghost_cells(g, gxs, gys);
        ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_on, NULL, 0xffffffff);
        ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_read, 0);
        for (i = 0; i < gn; i++) {
            int k, overlap = 0;
            for (k = 0; k < n; k++)
                if (gxs[i] == xs[k] && gys[i] == ys[k]) overlap = 1;
            if (!overlap) draw_block_at(r, gxs[i], gys[i], view->active_piece, view->level, 1);
        }
        ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_on, 0);
        ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_off, NULL, 0xffffffff);
        for (i = 0; i < n; i++)
            draw_block_at(r, xs[i], ys[i], view->active_piece, view->level, 0);
    }
}

static void draw_fx(BfWinRenderer *r, const BfView *view) {
    int i;
    float m[16], rgb[3];
    ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_on, NULL, 0xffffffff);
    ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_read, 0);
    for (i = 0; i < r->fly_n; i++) {
        BfFly *f = &r->flies[i];
        bf_palette(view->level, f->piece > 0 ? f->piece : 1, rgb);
        bf_mat4_trs(m, f->x, f->y, f->z, f->age * f->spin, 0, f->age * 1.4f, 0.92f, 0.92f, 0.92f);
        draw_cube(r, m, rgb[0], rgb[1], rgb[2], 0.85f, 0, 0);
    }
    for (i = 0; i < MAX_PARTS; i++) {
        BfParticle *p = &r->parts[i];
        float s;
        if (p->life <= 0.0f) continue;
        s = p->size > 0.05f ? p->size : 0.18f;
        bf_mat4_trs(m, p->x, p->y, p->z, 0, 0, 0, s, s, s);
        draw_cube(r, m, p->r, p->g, p->b, p->life / (p->maxlife > 0.01f ? p->maxlife : 1.0f), 1, 0);
    }
}

static void draw_next(BfWinRenderer *r, const BfView *view) {
    BfRect field, next;
    float proj[16], viewM[16], vp[16];
    float eye[3] = {0, 0, 8.5f}, target[3] = {0, 0, 0}, up[3] = {0, 1, 0};
    FrameCB fc;
    int xs[4], ys[4], i, n;
    float minx = 9, maxx = -9, miny = 9, maxy = -9, cx, cy;
    D3D11_VIEWPORT vp3d;
    if (view->next0 < 1) return;
    bf_hud_holes(view, (float)r->width, (float)r->height, &field, &next);
    if (next.w < 8.0f || next.h < 8.0f) return;
    n = bf_piece_cells(view->next0, 0, xs, ys);
    for (i = 0; i < n; i++) {
        if ((float)xs[i] < minx) minx = (float)xs[i];
        if ((float)xs[i] > maxx) maxx = (float)xs[i];
        if ((float)ys[i] < miny) miny = (float)ys[i];
        if ((float)ys[i] > maxy) maxy = (float)ys[i];
    }
    cx = (minx + maxx) * 0.5f;
    cy = (miny + maxy) * 0.5f;
    bf_mat4_perspective_rect(proj, 35.0f, 0.12f, 40.0f,
                             (float)r->width, (float)r->height,
                             next.x, next.y, next.w, next.h);
    bf_mat4_look_at(viewM, eye, target, up);
    bf_mat4_mul(vp, proj, viewM);
    memset(&fc, 0, sizeof(fc));
    memcpy(fc.viewProj, vp, sizeof(vp));
    fc.lightDir[0] = -0.3f;
    fc.lightDir[1] = -0.8f;
    fc.lightDir[2] = -0.4f;
    fc.fillDir[0] = 0.5f;
    fc.fillDir[1] = -0.2f;
    fc.fillDir[2] = -0.3f;
    fc.ambient[0] = 0.32f;
    fc.ambient[1] = 0.32f;
    fc.ambient[2] = 0.30f;
    fc.lightColor[0] = 0.9f;
    fc.lightColor[1] = 0.88f;
    fc.lightColor[2] = 0.82f;
    upload_cb(r->ctx, r->cb_frame, &fc, (UINT)sizeof(fc));
    vp3d.TopLeftX = 0;
    vp3d.TopLeftY = 0;
    vp3d.Width = (float)r->width;
    vp3d.Height = (float)r->height;
    vp3d.MinDepth = 0;
    vp3d.MaxDepth = 1;
    ID3D11DeviceContext_RSSetViewports(r->ctx, 1, &vp3d);
    for (i = 0; i < n; i++) {
        float m[16], rgb[3];
        bf_palette(view->level, view->next0, rgb);
        bf_mat4_trs(m, ((float)xs[i] - cx) * 0.95f, ((float)ys[i] - cy) * 0.95f, 0,
                    0.35f, view->time_sec * 0.6f, 0, 0.9f, 0.9f, 0.9f);
        draw_cube(r, m, rgb[0], rgb[1], rgb[2], 1, 0, 0);
    }
}

static void set_camera(BfWinRenderer *r, const float eye[3], const float target[3],
                       float fov, float aspect) {
    float viewM[16], proj[16], vp[16], up[3] = {0, 1, 0};
    FrameCB fc;
    bf_mat4_perspective(proj, fov, aspect, 0.12f, 80.0f);
    bf_mat4_look_at(viewM, eye, target, up);
    bf_mat4_mul(vp, proj, viewM);
    memset(&fc, 0, sizeof(fc));
    memcpy(fc.viewProj, vp, sizeof(vp));
    fc.lightDir[0] = -0.35f;
    fc.lightDir[1] = -0.82f;
    fc.lightDir[2] = -0.45f;
    fc.fillDir[0] = 0.55f;
    fc.fillDir[1] = -0.25f;
    fc.fillDir[2] = -0.40f;
    fc.cameraPos[0] = eye[0];
    fc.cameraPos[1] = eye[1];
    fc.cameraPos[2] = eye[2];
    fc.ambient[0] = 0.34f;
    fc.ambient[1] = 0.32f;
    fc.ambient[2] = 0.30f;
    fc.lightColor[0] = 1.05f;
    fc.lightColor[1] = 0.98f;
    fc.lightColor[2] = 0.88f;
    upload_cb(r->ctx, r->cb_frame, &fc, (UINT)sizeof(fc));
}

static void draw_launch_intro(BfWinRenderer *r) {
    float eye[3] = {0, 0.4f, 16.0f}, target[3] = {0, 0, 0};
    float t = bf_win_intro_time();
    int i, n = bf_win_intro_shard_count();
    D3D11_VIEWPORT vp;
    vp.TopLeftX = 0;
    vp.TopLeftY = 0;
    vp.Width = (float)r->width;
    vp.Height = (float)r->height;
    vp.MinDepth = 0;
    vp.MaxDepth = 1;
    ID3D11DeviceContext_RSSetViewports(r->ctx, 1, &vp);
    set_camera(r, eye, target, 38.0f, (float)r->width / (float)r->height);
    ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_on, NULL, 0xffffffff);
    ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_read, 0);
    /* Fumée gardée : bouffées grises derrière le carton et le titre. */
    for (i = 0; i < 16; i++) {
        float m[16];
        float u = t * (0.35f + 0.03f * (float)i) + (float)i * 0.41f;
        float x = sinf(u) * (3.4f + 0.12f * (float)i);
        float y = -1.6f + fmodf(u * 0.55f, 5.2f);
        float z = -2.4f - 0.08f * (float)(i % 5);
        float s = 0.55f + 0.08f * (float)(i % 4);
        bf_mat4_trs(m, x, y, z, 0, 0, 0, s * 1.6f, s, s * 0.7f);
        draw_cube(r, m, 0.78f, 0.80f, 0.84f, 0.28f, 1, 0);
    }
    /* Explosion jaune gardée, au moment où le titre s'assemble. */
    if (t > 6.6f && t < 9.2f) {
        float burst = (t - 6.6f) / 2.6f;
        float rad = 0.4f + burst * 3.4f;
        float fade = 1.0f - burst;
        for (i = 0; i < 18; i++) {
            float m[16];
            float ang = (float)i * 0.349f + t;
            float x = cosf(ang) * rad;
            float y = sinf(ang * 1.3f) * rad * 0.55f;
            bf_mat4_trs(m, x, y, 0.4f, ang, 0, 0, 0.28f + fade * 0.2f, 0.22f, 0.18f);
            draw_cube(r, m, 1.0f, 0.86f, 0.12f, 0.35f + 0.5f * fade, 1, 0);
        }
        {
            float m[16];
            bf_mat4_trs(m, 0, 0, 0.2f, 0, 0, t, 1.1f + burst, 0.7f + burst * 0.4f, 0.25f);
            draw_cube(r, m, 1.0f, 0.78f, 0.08f, 0.55f * fade, 1, 0);
        }
    }
    for (i = 0; i < n; i++) {
        float x, y, z, rx, ry, rz, sx, sy, sz, cr, cg, cb, a, m[16];
        if (!bf_win_intro_shard(i, &x, &y, &z, &rx, &ry, &rz, &sx, &sy, &sz, &cr, &cg, &cb, &a))
            continue;
        bf_mat4_trs(m, x, y, z, rx, ry, rz, sx, sy, sz);
        draw_cube(r, m, cr, cg, cb, a, 1, 0);
    }
}

static void draw_title_logo(BfWinRenderer *r, const BfView *view) {
    BfTitleChrome tc;
    static BfArtRect art[BF_TITLE_ART_MAX];
    float aw = 0, ah = 0, sx, rotateX, c, s, floatY, aspect, visH, visW;
    float eye[3] = {0.0f, 0.15f, 11.4f}, target[3] = {0, 0, 0};
    int n, i;
    D3D11_VIEWPORT vp, full;
    if (!view || view->phase != BF_PHASE_TITLE) return;
    bf_title_chrome((float)r->width, (float)r->height, &tc);
    if (tc.title.w < 8.0f || tc.title.h < 8.0f) return;
    bf_title_art_size(&aw, &ah);
    if (aw < 1) aw = BF_TITLE_ART_W;
    if (ah < 1) ah = BF_TITLE_ART_H;
    n = bf_title_art(view->time_sec, art, BF_TITLE_ART_MAX);
    /* Espacement BLOC / Fugeur : celui de l'art du cœur, comme sur main. */
    aspect = tc.title.w / tc.title.h;
    visH = 2.0f * 11.4f * tanf(16.0f * 3.14159265f / 180.0f);
    visW = visH * aspect;
    sx = (visW * 0.90f) / aw;
    if (ah * sx > visH * 0.72f) sx = (visH * 0.72f) / ah;
    /* Axe X seulement, rotation continue comme le logo de main. */
    rotateX = 0.62f + view->time_sec * 0.45f;
    c = cosf(rotateX);
    s = sinf(rotateX);
    floatY = sinf(view->time_sec * 0.9f) * 0.12f;
    vp.TopLeftX = tc.title.x;
    vp.TopLeftY = tc.title.y;
    vp.Width = tc.title.w;
    vp.Height = tc.title.h;
    vp.MinDepth = 0;
    vp.MaxDepth = 1;
    ID3D11DeviceContext_RSSetViewports(r->ctx, 1, &vp);
    ID3D11DeviceContext_ClearDepthStencilView(r->ctx, r->dsv, D3D11_CLEAR_DEPTH, 1.0f, 0);
    set_camera(r, eye, target, 32.0f, aspect);
    ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_on, NULL, 0xffffffff);
    ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_on, 0);
    for (i = 0; i < n; i++) {
        const BfArtRect *q = &art[i];
        float x, y, z, yr, zr, bw, bh, bd, rgb[3], cxArt, chroma, luma, m[16];
        int brick = 0;
        x = (q->x + q->w * 0.5f - aw * 0.5f) * sx;
        y = (ah * 0.5f - (q->y + q->h * 0.5f)) * sx + floatY;
        z = ((float)i / (float)(n > 0 ? n : 1) - 0.5f) * 0.9f;
        yr = y * c - z * s;
        zr = y * s + z * c;
        y = yr;
        z = zr;
        bw = q->w * sx;
        bh = q->h * sx;
        if (bw < 0.045f) bw = 0.045f;
        if (bh < 0.045f) bh = 0.045f;
        bd = 0.62f;
        rgb[0] = q->r;
        rgb[1] = q->g;
        rgb[2] = q->b;
        cxArt = q->x + q->w * 0.5f;
        if (q->a >= 0.95f && cxArt < 140.0f && rgb[0] > 0.97f && rgb[1] > 0.97f && rgb[2] > 0.97f) {
            int li = (int)((cxArt - 8.0f) / 33.6f);
            static const float pop[4][3] = {
                {1.00f, 0.16f, 0.10f}, {1.00f, 0.52f, 0.04f},
                {0.12f, 0.46f, 1.00f}, {0.92f, 0.18f, 0.86f}
            };
            if (li < 0) li = 0;
            if (li > 3) li = 3;
            rgb[0] = pop[li][0];
            rgb[1] = pop[li][1];
            rgb[2] = pop[li][2];
            brick = 1;
        } else if (fabsf(rgb[0] - 0.96f) < 0.006f && fabsf(rgb[1] - 0.96f) < 0.006f &&
                   fabsf(rgb[2] - 0.98f) < 0.006f && q->a > 0.6f && q->a < 0.8f) {
            /* Contour de boucane : le jaune de l'explosion reste dominant. */
            rgb[0] = 1.0f;
            rgb[1] = 0.86f;
            rgb[2] = 0.36f;
        }
        chroma = rgb[0] > rgb[1] ? rgb[0] : rgb[1];
        if (rgb[2] > chroma) chroma = rgb[2];
        luma = rgb[0] < rgb[1] ? rgb[0] : rgb[1];
        if (rgb[2] < luma) luma = rgb[2];
        chroma -= luma;
        if (chroma >= 0.18f) {
            float mid = rgb[0] * 0.30f + rgb[1] * 0.59f + rgb[2] * 0.11f;
            int k;
            for (k = 0; k < 3; k++) {
                rgb[k] = mid + (rgb[k] - mid) * 1.28f;
                if (rgb[k] < 0.0f) rgb[k] = 0.0f;
                if (rgb[k] > 1.0f) rgb[k] = 1.0f;
            }
        }
        if (brick) {
            float seg = bh * 2.0f;
            int nb, k, rowOdd;
            if (seg < 0.06f) seg = 0.06f;
            nb = (int)(bw / seg + 0.5f);
            if (nb < 1) nb = 1;
            rowOdd = ((int)(q->y / 5.6f + 0.5f) & 1) == 1;
            for (k = 0; k < nb; k++) {
                float lw = bw / (float)nb;
                float lx = x - bw * 0.5f + lw * ((float)k + 0.5f);
                int alt = ((k & 1) == 1) != rowOdd;
                float tint = alt ? 0.82f : 1.0f;
                bf_mat4_trs(m, lx, y, z, rotateX, 0, 0, lw * 0.90f, bh * 0.86f, bd);
                draw_cube(r, m, rgb[0] * tint, rgb[1] * tint, rgb[2] * tint, 1, 1, 0);
            }
            continue;
        }
        /* Fumée et explosion : les rectangles de bf_title_art restent, en volume. */
        bf_mat4_trs(m, x, y, z, rotateX, 0, 0, bw, bh, bd);
        draw_cube(r, m, rgb[0], rgb[1], rgb[2], q->a, 1, 0);
    }
    full.TopLeftX = 0;
    full.TopLeftY = 0;
    full.Width = (float)r->width;
    full.Height = (float)r->height;
    full.MinDepth = 0;
    full.MaxDepth = 1;
    ID3D11DeviceContext_RSSetViewports(r->ctx, 1, &full);
}

static void draw_intro_actor(BfWinRenderer *r, const BfView *view) {
    BfPart parts[96];
    int n, i, who;
    float m[16];
    if (view->phase != BF_PHASE_INTRO && view->phase != BF_PHASE_TITLE) return;
    who = view->phase == BF_PHASE_INTRO ? view->intro_character : view->selected_character;
    if (who <= 0) return;
    n = bf_character_parts(who, view->pose, view->time_sec, view->pose_t, view->speech_face, parts, 96);
    for (i = 0; i < n; i++) {
        bf_mat4_trs(m, parts[i].x, parts[i].y + (view->phase == BF_PHASE_TITLE ? 2.0f : 8.0f),
                    parts[i].z, 0, view->intro_spin, 0,
                    parts[i].sx, parts[i].sy, parts[i].sz);
        draw_cube(r, m, parts[i].r, parts[i].g, parts[i].b, 1, 0, 0);
    }
}

static void draw_hud(BfWinRenderer *r, BfGame *g, const BfView *view) {
    int nv;
    UINT stride = (UINT)sizeof(BfHudVert), offset = 0;
    D3D11_MAPPED_SUBRESOURCE map;
    UiCB ui;
    D3D11_VIEWPORT vp;
    if (!r->hud) return;
    nv = bf_hud_build(g, view, (float)r->width, (float)r->height, r->hud, HUD_VERT_CAP);
    nv = bf_win_creatif_draw(view, (float)r->width, (float)r->height, r->hud, HUD_VERT_CAP, nv);
    if (nv < 3) return;
    if (FAILED(ID3D11DeviceContext_Map(r->ctx, (ID3D11Resource *)r->vb_ui, 0,
                                       D3D11_MAP_WRITE_DISCARD, 0, &map)))
        return;
    memcpy(map.pData, r->hud, (size_t)nv * sizeof(BfHudVert));
    ID3D11DeviceContext_Unmap(r->ctx, (ID3D11Resource *)r->vb_ui, 0);

    ui.screen[0] = (float)r->width;
    ui.screen[1] = (float)r->height;
    ui.screen[2] = 0;
    ui.screen[3] = 0;
    upload_cb(r->ctx, r->cb_ui, &ui, (UINT)sizeof(ui));

    vp.TopLeftX = 0;
    vp.TopLeftY = 0;
    vp.Width = (float)r->width;
    vp.Height = (float)r->height;
    vp.MinDepth = 0;
    vp.MaxDepth = 1;
    ID3D11DeviceContext_RSSetViewports(r->ctx, 1, &vp);
    ID3D11DeviceContext_RSSetState(r->ctx, r->rs_ui);
    ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_off, 0);
    ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_on, NULL, 0xffffffff);
    ID3D11DeviceContext_IASetInputLayout(r->ctx, r->layui);
    ID3D11DeviceContext_IASetPrimitiveTopology(r->ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_IASetVertexBuffers(r->ctx, 0, 1, &r->vb_ui, &stride, &offset);
    ID3D11DeviceContext_VSSetShader(r->ctx, r->vsui, NULL, 0);
    ID3D11DeviceContext_PSSetShader(r->ctx, r->psui, NULL, 0);
    ID3D11DeviceContext_VSSetConstantBuffers(r->ctx, 0, 1, &r->cb_ui);
    if (r->font_srv && r->font_samp) {
        ID3D11DeviceContext_PSSetShaderResources(r->ctx, 0, 1, &r->font_srv);
        ID3D11DeviceContext_PSSetSamplers(r->ctx, 0, 1, &r->font_samp);
    }
    ID3D11DeviceContext_Draw(r->ctx, (UINT)nv, 0);
}

int bf_win_renderer_set_font(BfWinRenderer *r, const unsigned char *rgba, int w, int h) {
    D3D11_TEXTURE2D_DESC td;
    D3D11_SUBRESOURCE_DATA init;
    D3D11_SAMPLER_DESC sd;
    HRESULT hr;
    if (!r || !r->dev || !rgba || w < 2 || h < 2) return 0;
    SAFE_RELEASE(r->font_samp);
    SAFE_RELEASE(r->font_srv);
    SAFE_RELEASE(r->font_tex);
    memset(&td, 0, sizeof(td));
    td.Width = (UINT)w;
    td.Height = (UINT)h;
    td.MipLevels = 1;
    td.ArraySize = 1;
    td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    td.SampleDesc.Count = 1;
    td.Usage = D3D11_USAGE_IMMUTABLE;
    td.BindFlags = D3D11_BIND_SHADER_RESOURCE;
    memset(&init, 0, sizeof(init));
    init.pSysMem = rgba;
    init.SysMemPitch = (UINT)(w * 4);
    hr = ID3D11Device_CreateTexture2D(r->dev, &td, &init, &r->font_tex);
    if (FAILED(hr)) return 0;
    hr = ID3D11Device_CreateShaderResourceView(r->dev, (ID3D11Resource *)r->font_tex, NULL, &r->font_srv);
    if (FAILED(hr)) return 0;
    memset(&sd, 0, sizeof(sd));
    sd.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR;
    sd.AddressU = D3D11_TEXTURE_ADDRESS_CLAMP;
    sd.AddressV = D3D11_TEXTURE_ADDRESS_CLAMP;
    sd.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
    sd.MaxLOD = D3D11_FLOAT32_MAX;
    hr = ID3D11Device_CreateSamplerState(r->dev, &sd, &r->font_samp);
    return SUCCEEDED(hr) ? 1 : 0;
}

void bf_win_renderer_frame(BfWinRenderer *r, BfGame *g, const BfView *view, float dt_sec) {
    float clear[4];
    float rgb[3];
    FrameCB fc;
    D3D11_VIEWPORT vp;
    UINT stride, offset;
    ID3D11Buffer *cbs[2];
    if (!r || !g || !view || !r->rtv) return;
    if (dt_sec < 0) dt_sec = 0;
    if (dt_sec > 0.05f) dt_sec = 0.05f;
    if (view->phase != r->last_phase && view->phase == BF_PHASE_TITLE) {
        r->fly_n = 0;
        memset(r->parts, 0, sizeof(r->parts));
    }
    r->last_phase = view->phase;
    step_fx(r, g, dt_sec);

    bf_palette(view->phase == BF_PHASE_TITLE ? 0 : view->level, 3, rgb);
    clear[0] = 0.04f + rgb[0] * 0.05f;
    clear[1] = 0.045f + rgb[1] * 0.05f;
    clear[2] = 0.07f + rgb[2] * 0.06f;
    clear[3] = 1.0f;
    ID3D11DeviceContext_OMSetRenderTargets(r->ctx, 1, &r->rtv, r->dsv);
    ID3D11DeviceContext_ClearRenderTargetView(r->ctx, r->rtv, clear);
    ID3D11DeviceContext_ClearDepthStencilView(r->ctx, r->dsv, D3D11_CLEAR_DEPTH | D3D11_CLEAR_STENCIL, 1.0f, 0);

    fill_camera(r, g, view, &fc);
    upload_cb(r->ctx, r->cb_frame, &fc, (UINT)sizeof(fc));
    vp.TopLeftX = 0;
    vp.TopLeftY = 0;
    vp.Width = (float)r->width;
    vp.Height = (float)r->height;
    vp.MinDepth = 0;
    vp.MaxDepth = 1;
    ID3D11DeviceContext_RSSetViewports(r->ctx, 1, &vp);
    ID3D11DeviceContext_RSSetState(r->ctx, r->rs_solid);
    ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_on, 0);
    ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_off, NULL, 0xffffffff);
    ID3D11DeviceContext_IASetInputLayout(r->ctx, r->lay3d);
    ID3D11DeviceContext_IASetPrimitiveTopology(r->ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    stride = (UINT)sizeof(BfVert);
    offset = 0;
    ID3D11DeviceContext_IASetVertexBuffers(r->ctx, 0, 1, &r->vb_cube, &stride, &offset);
    ID3D11DeviceContext_VSSetShader(r->ctx, r->vs3d, NULL, 0);
    ID3D11DeviceContext_PSSetShader(r->ctx, r->ps3d, NULL, 0);
    cbs[0] = r->cb_frame;
    cbs[1] = r->cb_obj;
    ID3D11DeviceContext_VSSetConstantBuffers(r->ctx, 0, 2, cbs);
    ID3D11DeviceContext_PSSetConstantBuffers(r->ctx, 0, 2, cbs);

    if (bf_win_intro_active()) {
        float clear_intro[4] = {0.02f, 0.03f, 0.06f, 1.0f};
        ID3D11DeviceContext_ClearRenderTargetView(r->ctx, r->rtv, clear_intro);
        draw_launch_intro(r);
    } else {
        draw_well(r);
        draw_intro_actor(r, view);
        draw_board(r, g, view);
        draw_fx(r, view);
        draw_title_logo(r, view);
    }
    ID3D11DeviceContext_OMSetBlendState(r->ctx, r->blend_off, NULL, 0xffffffff);
    ID3D11DeviceContext_OMSetDepthStencilState(r->ctx, r->dss_on, 0);
    draw_next(r, view);
    draw_hud(r, g, view);

    IDXGISwapChain_Present(r->swap, 1, 0);
}
