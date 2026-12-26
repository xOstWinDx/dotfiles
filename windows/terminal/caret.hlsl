// Windows Terminal supplies the blinking bar. Match only its isolated vertical
// stroke in Mocha's cursor colour, leaving block cursors and text alone.
Texture2D<float4> frame : register(t0);
cbuffer PixelShaderSettings { float Time; float Scale; float2 Resolution; float4 Background; };

bool isCaret(float4 pixel)
{
    return all(abs(pixel * 255.0 - float4(156, 173, 206, 255)) < 0.5);
}

float4 main(float4 pos : SV_POSITION, float2 uv : TEXCOORD) : SV_TARGET
{
    int3 p = int3(pos.xy, 0);
    const int3 dx = int3(1, 0, 0);
    float4 here = frame.Load(p);
    float4 left = frame.Load(p - dx);
    bool bar = isCaret(here);
    [branch] if (!bar && !isCaret(left)) return here;

    int3 stroke = bar ? p : p - dx;
    float4 next = frame.Load(stroke + dx);
    if (isCaret(next) || isCaret(frame.Load(stroke - dx))) return here;

    int3 dy = int3(0, max(1, (int)round(3.0 * Scale)), 0);
    bool above = isCaret(frame.Load(stroke - dy));
    bool below = isCaret(frame.Load(stroke + dy));
    if (above && below) return bar ? here : left;
    if (bar && (above || below) && isCaret(frame.Load(stroke + (above ? -3 : 3) * dy))) return next;
    return here;
}
