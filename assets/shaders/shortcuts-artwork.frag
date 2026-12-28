#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float cornerRadius;
    vec2 cropScale;
    vec4 underlay;
} ubuf;
layout(binding = 1) uniform sampler2D source;

// Draw the exact original photo, tint and gradient in one pass. No full-size
// ShaderEffectSource or rounded-mask render targets are needed.
vec4 premul(vec4 color) { return vec4(color.rgb * color.a, color.a); }
void main() {
    vec2 uv = qt_TexCoord0;
    vec2 sampleUv = (uv - vec2(0.5)) * ubuf.cropScale + vec2(0.5);
    vec3 artwork = mix(ubuf.underlay.rgb, texture(source, sampleUv).rgb, 0.55);
    vec4 stop0 = premul(vec4(6.0, 9.0, 16.0, 53.0) / 255.0);
    vec4 stop1 = premul(vec4(6.0, 9.0, 16.0, 114.0) / 255.0);
    vec4 stop2 = premul(vec4(6.0, 9.0, 16.0, 36.0) / 255.0);
    vec4 stop3 = premul(vec4(8.0, 12.0, 19.0, 197.0) / 255.0);
    vec4 tint = uv.y < 0.22 ? mix(stop0, stop1, uv.y / 0.22)
        : uv.y < 0.65 ? mix(stop1, stop2, (uv.y - 0.22) / 0.43)
        : mix(stop2, stop3, (uv.y - 0.65) / 0.35);
    vec3 rgb = tint.rgb + artwork * (1.0 - tint.a);
    vec2 halfSize = ubuf.itemSize * 0.5;
    float radius = min(ubuf.cornerRadius, min(halfSize.x, halfSize.y));
    vec2 q = abs((uv - vec2(0.5)) * ubuf.itemSize) - (halfSize - vec2(radius));
    float dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
    float aa = max(fwidth(dist), 0.001);
    float coverage = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, dist);
    fragColor = vec4(rgb, 1.0) * coverage * ubuf.qt_Opacity;
}
