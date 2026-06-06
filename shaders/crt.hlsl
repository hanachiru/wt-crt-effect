// ============================================================================
//  crt.hlsl  —  CRT (cathode-ray tube) effect for Windows Terminal
//
//  A pixel shader that Windows Terminal invokes every frame.
//  It takes the terminal's rendered output (shaderTexture) as input and
//  processes it to look like a CRT monitor.
//
//  Screen curvature is reproduced with a radial fisheye mapping; raising
//  FISHEYE_STRENGTH makes the center bulge out more like a sphere.
//
//  Usage:
//    Add the following to a profile in settings.json:
//      "experimental.pixelShaderPath": "C:\\path\\to\\crt.hlsl"
//    See README.md for details.
//
//  License: MIT
// ============================================================================

// Constant buffer that Windows Terminal fills in every frame.
// This layout and these names are fixed (cannot be changed).
cbuffer PixelShaderSettings : register(b0)
{
    float  Time;        // Seconds since the shader was loaded
    float  Scale;       // Display scale
    float2 Resolution;  // Rendered pixel size of the terminal (width, height)
    float4 Background;   // Background color (RGBA)
};

Texture2D    shaderTexture : register(t0);
SamplerState samplerState  : register(s0);

// ----------------------------------------------------------------------------
//  Tunable parameters — edit these to taste
// ----------------------------------------------------------------------------
static const float  FISHEYE_STRENGTH  = 0.06;   // Fisheye bulge. 0 = flat, ~0.5 = strong sphere
static const float  ZOOM              = 1.00;   // Shrink to compensate for edge clipping (0.85-1.0). Higher = narrower bezel
static const float  SCANLINE_STRENGTH = 0.80;   // Scanline intensity 0..1 (higher = more pronounced)
static const float  SCANLINE_DENSITY  = 1.0;    // Scanline density (smaller = thicker, more visible)
static const float  SCANLINE_DRIFT    = 0.02;   // Time-varying scanline frequency; makes the moire rings drift/breathe. 0 = static
static const float  SCANLINE_DRIFT_SPEED = 0.04;// Speed of the breathing wobble. Lower = slower
static const float  SATURATION        = 1.65;   // Saturation. 1 = unchanged, >1 = more vivid
static const float  MASK_STRENGTH     = 0.28;   // Aperture-grille (RGB stripe) strength 0..1
static const float  CHROMA_OFFSET     = 0.0018; // Chromatic aberration (RGB shift)
static const float  BLUR_AMOUNT       = 0.50;   // Soft focus. 0 = sharp, 1 = fully blurred
static const float  BLUR_RADIUS       = 1.1;    // Blur kernel radius, in pixels
static const float  VIGNETTE_POWER    = 0.22;   // Vignette strength
static const float  VIGNETTE_MIN      = 0.70;   // Floor brightness at the edges (higher = brighter)
static const float  FLICKER_AMOUNT    = 0.03;   // Brightness flicker
static const float  GRAIN_AMOUNT      = 0.06;   // Film noise amount
static const float  BLOOM_AMOUNT      = 0.45;   // Phosphor glow (bleed)
static const float  BRIGHTNESS        = 1.32;   // Overall brightness compensation (offsets the losses above)
static const float  SCREEN_GRAY       = 0.05;   // Screen black level. 0 = pure black background, higher = grayer

static const float  PI = 3.14159265;

// ----------------------------------------------------------------------------
//  Utilities
// ----------------------------------------------------------------------------

// Radial fisheye distortion: reproduces the curved glass of a CRT.
// The center (r=0) is 1:1; the edges bulge more, so the surface appears
// to push toward the viewer.
float2 curveUV(float2 uv)
{
    float2 c = (uv * 2.0 - 1.0) / ZOOM;   // 0..1 -> -1..1 (slightly pulled back)
    float r2 = dot(c, c);                 // Squared distance from center
    c *= 1.0 + FISHEYE_STRENGTH * r2;     // Push outward more the farther out we are
    return c * 0.5 + 0.5;                 // -1..1 -> 0..1
}

// Pseudo-random number (for noise and flicker).
float rand(float2 co)
{
    return frac(sin(dot(co, float2(12.9898, 78.233))) * 43758.5453);
}

// Saturation adjustment. Scales the difference from luma (gray) by s.
// s > 1 makes colors more vivid.
float3 applySaturation(float3 c, float s)
{
    float luma = dot(c, float3(0.299, 0.587, 0.114));
    return lerp(float3(luma, luma, luma), c, s);
}

// ----------------------------------------------------------------------------
//  Main
// ----------------------------------------------------------------------------
float4 main(float4 pos : SV_POSITION, float2 tex : TEXCOORD) : SV_TARGET
{
    // 1. Apply screen curvature (fisheye)
    float2 uv = curveUV(tex);

    // Regions pushed off-screen by the curvature become a black bezel
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0)
        return float4(0.0, 0.0, 0.0, 1.0);

    // 2. Chromatic aberration — sample R/G/B with slight offsets
    float2 ca = (uv - 0.5) * CHROMA_OFFSET;
    float3 color;
    color.r = shaderTexture.Sample(samplerState, uv + ca).r;
    color.g = shaderTexture.Sample(samplerState, uv).g;
    color.b = shaderTexture.Sample(samplerState, uv - ca).b;

    float2 px = 1.0 / Resolution;

    // 3. Soft focus — blend the sharp color with a 3x3 box blur so the text
    //    edges look slightly out of focus, like a real CRT
    float2 b = px * BLUR_RADIUS;
    float3 blur = 0.0;
    [unroll] for (int by = -1; by <= 1; by++)
        [unroll] for (int bx = -1; bx <= 1; bx++)
            blur += shaderTexture.Sample(samplerState, uv + float2(bx, by) * b).rgb;
    blur /= 9.0;
    color = lerp(color, blur, BLUR_AMOUNT);

    // 4. Phosphor glow (cheap bloom) — average 4 neighbors and add
    float3 glow = 0.0;
    glow += shaderTexture.Sample(samplerState, uv + float2( px.x, 0.0)).rgb;
    glow += shaderTexture.Sample(samplerState, uv + float2(-px.x, 0.0)).rgb;
    glow += shaderTexture.Sample(samplerState, uv + float2(0.0,  px.y)).rgb;
    glow += shaderTexture.Sample(samplerState, uv + float2(0.0, -px.y)).rgb;
    color += (glow * 0.25) * BLOOM_AMOUNT;

    // 5. Boost saturation (lift it before scanlines/mask dull the colors)
    color = applySaturation(color, SATURATION);

    // 5b. Lift the black level so the screen background is gray, not pure
    //     black (0 -> SCREEN_GRAY, 1 -> 1). Done before scanlines/mask so the
    //     gray background still picks up their texture.
    color = SCREEN_GRAY + color * (1.0 - SCREEN_GRAY);

    // 6. Scanlines (horizontal light/dark bands) — pow tightens the dark
    //    bands so the lines stand out more. SCANLINE_DRIFT wobbles the
    //    frequency back and forth (sin), so the concentric moire rings (from
    //    the curved uv beating against the pixel grid) slowly drift and
    //    breathe over time.
    float density = SCANLINE_DENSITY * (1.0 + SCANLINE_DRIFT * sin(Time * SCANLINE_DRIFT_SPEED));
    float scan = sin(uv.y * Resolution.y * density * PI) * 0.5 + 0.5;
    scan = pow(scan, 2.2);
    color *= lerp(1.0, scan, SCANLINE_STRENGTH);

    // 7. Aperture grille — vertical RGB triad mask
    float m = fmod(floor(pos.x), 3.0);
    float3 mask = float3(1.0 - MASK_STRENGTH, 1.0 - MASK_STRENGTH, 1.0 - MASK_STRENGTH);
    if (m < 1.0)       mask.r = 1.0;
    else if (m < 2.0)  mask.g = 1.0;
    else               mask.b = 1.0;
    color *= mask;

    // 8. Vignette — keep a brightness floor so edge text stays readable
    float2 vig = uv * (1.0 - uv.yx);
    float v = pow(saturate(vig.x * vig.y * 15.0), VIGNETTE_POWER);
    v = lerp(VIGNETTE_MIN, 1.0, v);
    color *= v;

    // 9. Brightness flicker (mimics power fluctuation)
    color *= 1.0 - FLICKER_AMOUNT * rand(float2(Time, Time));

    // 10. Film noise
    color += (rand(uv + frac(Time)) - 0.5) * GRAIN_AMOUNT;

    // 11. Brightness compensation
    color *= BRIGHTNESS;

    return float4(saturate(color), 1.0);
}
