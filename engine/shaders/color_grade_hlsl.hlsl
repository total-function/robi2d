cbuffer constants : register(b0) {
    float4 params0;
}

Texture2D    tex : register(t0);
SamplerState smp : register(s0);

struct vs_out {
    float4 position : SV_POSITION;
    float2 texcoord : texcoord;
    float4 color    : color;
};

float4 ps_main(vs_out i) : SV_TARGET {
    float4 color = tex.Sample(smp, i.texcoord);
    float brightness = params0.x;
    float saturation = params0.y;
    float3 rgb = color.rgb + brightness;
    float luma = dot(rgb, float3(0.299f, 0.587f, 0.114f));
    rgb = lerp(float3(luma, luma, luma), rgb, saturation);
    return float4(clamp(rgb, 0.0f, 1.0f), color.a) * i.color;
}
