#version 300 es
precision highp float;

in vec2 frag_texcoord;
in vec4 frag_color;
out vec4 final_color;

uniform sampler2D tex;
uniform vec4 params0;

void main()
{
    vec4 color = texture(tex, frag_texcoord);
    vec2 centered = frag_texcoord * 2.0 - 1.0;
    float distance_from_center = length(centered);
    float shade = 1.0 - smoothstep(0.35, 1.0, distance_from_center);
    float amount = clamp(params0.x, 0.0, 1.0);
    vec3 rgb = mix(color.rgb, color.rgb * shade, amount);
    final_color = vec4(rgb, color.a) * frag_color;
}
