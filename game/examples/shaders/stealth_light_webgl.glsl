#version 300 es
precision highp float;

in vec2 frag_texcoord;
in vec4 frag_color;
out vec4 final_color;

uniform sampler2D tex;
uniform vec4 params0;
uniform vec4 params1;
uniform vec4 params2;
uniform vec4 params3;

float light_at(vec2 uv, vec3 light)
{
    if (light.z <= 0.0)
    {
        return 0.0;
    }
    vec2 delta = uv - light.xy;
    delta.y *= params3.y;
    float distance_to_light = length(delta);
    return 1.0 - smoothstep(light.z * 0.72, light.z, distance_to_light);
}

void main()
{
    vec4 color = texture(tex, frag_texcoord);
    vec2 uv = frag_texcoord;
    float light = max(max(light_at(uv, params0.xyz), light_at(uv, params1.xyz)), light_at(uv, params2.xyz));
    float darkness = clamp(params3.x, 0.0, 1.0);
    float visibility = 1.0 - darkness * (1.0 - light);
    vec3 shadow_tint = vec3(0.62, 0.68, 0.88);
    vec3 rgb = mix(color.rgb * shadow_tint, color.rgb, light) * visibility;
    final_color = vec4(rgb, color.a) * frag_color;
}
