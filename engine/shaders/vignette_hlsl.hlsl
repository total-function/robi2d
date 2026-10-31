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
    float2 centered = i.texcoord * 2.0f - 1.0f;
    float distance_from_center = length(centered);
    float shade = 1.0f - smoothstep(0.35f, 1.0f, distance_from_center);
    float amount = clamp(params0.x, 0.0f, 1.0f);
    float3 rgb = lerp(color.rgb, color.rgb * shade, amount);
    return float4(rgb, color.a) * i.color;
}
