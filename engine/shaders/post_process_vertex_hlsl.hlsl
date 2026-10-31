cbuffer constants : register(b0) {
    float4x4 view_projection;
}

struct vs_in {
    float3 position : position;
    float2 texcoord : texcoord;
    float4 color    : color;
};

struct vs_out {
    float4 position : SV_POSITION;
    float2 texcoord : texcoord;
    float4 color    : color;
};

vs_out vs_main(vs_in i) {
    vs_out o;
    o.position = mul(view_projection, float4(i.position, 1.0f));
    o.texcoord = i.texcoord;
    o.color = i.color;
    return o;
}
