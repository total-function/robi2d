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
    float brightness = params0.x;
    float saturation = params0.y;
    vec3 rgb = color.rgb + brightness;
    float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
    rgb = mix(vec3(luma), rgb, saturation);
    final_color = vec4(clamp(rgb, 0.0, 1.0), color.a) * frag_color;
}
